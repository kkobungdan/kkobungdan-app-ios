//
//  ChatListViewModel.swift
//  Kkobungdan
//
//  채팅 탭 루트 VM. 탭바 채팅 뱃지(안읽음 수)도 이 VM 이 제공한다.
//  목록은 서버 순서 그대로 첫 페이지부터, 마지막 방이 보이면 nextCursor 로 다음 페이지를 붙인다.
//  앱 전체의 채팅 실시간 연결(WebSocket)도 이 VM 이 열고 닫는다 — 메인 화면이 살아 있는 동안 구독한다.
//

import Foundation
import OSLog

private let chatListLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Chat")

enum ChatListFilter: CaseIterable {
  case all
  case unread
  case inProgress

  var title: String {
    switch self {
    case .all: return "전체"
    case .unread: return "안 읽음"
    case .inProgress: return "진행중"
    }
  }
}

@Observable
final class ChatListViewModel: LoadableViewModel {
  var rooms: [ChatRoom] = []
  var filter: ChatListFilter = .all
  var isLoading: Bool = false
  var errorMessage: String?

  /// 전체 안읽음 메시지 수 (서버 unread-count). 헤더 개수 · 탭바 뱃지에 쓴다. 목록 합산이 아니다
  /// (불러오지 않은 페이지 · 종료된 방도 포함).
  var unreadCount: Int = 0
  /// 서버에서 한 번 이상 받은 안읽음 수. 아직 못 받았으면 nil — 앱 아이콘 배지는 이 값으로만 맞춘다.
  private(set) var loadedUnreadCount: Int?

  /// 다음 페이지 커서. nil 이면 마지막 페이지까지 불러왔다.
  private var nextCursor: String?
  private var isLoadingMore = false
  /// 새로고침마다 바뀐다. 새로고침 전에 나간 다음 페이지 응답을 버리는 데 쓴다.
  private var loadGeneration = 0

  private let fetchChatRoomsUseCase: FetchChatRoomsUseCase
  private let fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase
  private let markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase
  private let observeChatEventsUseCase: ObserveChatEventsUseCase
  private let startChatRealtimeUseCase: StartChatRealtimeUseCase
  private let stopChatRealtimeUseCase: StopChatRealtimeUseCase

  init(
    fetchChatRoomsUseCase: FetchChatRoomsUseCase,
    fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase,
    markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase,
    observeChatEventsUseCase: ObserveChatEventsUseCase,
    startChatRealtimeUseCase: StartChatRealtimeUseCase,
    stopChatRealtimeUseCase: StopChatRealtimeUseCase
  ) {
    self.fetchChatRoomsUseCase = fetchChatRoomsUseCase
    self.fetchChatUnreadCountUseCase = fetchChatUnreadCountUseCase
    self.markAllChatRoomsReadUseCase = markAllChatRoomsReadUseCase
    self.observeChatEventsUseCase = observeChatEventsUseCase
    self.startChatRealtimeUseCase = startChatRealtimeUseCase
    self.stopChatRealtimeUseCase = stopChatRealtimeUseCase
  }

  var filteredRooms: [ChatRoom] {
    switch filter {
    case .all: return rooms
    case .unread: return rooms.filter { $0.unreadCount > 0 }
    // 진행중 = 채팅을 보낼 수 있는 대화방 (decisions/0001-chat-display-state.md)
    case .inProgress: return rooms.filter { $0.status == .active }
    }
  }

  @MainActor
  func load() async {
    await withLoading(fallback: "채팅 목록을 불러오지 못했어요.") {
      try await reloadFirstPage()
    }
    await refreshUnreadCount()
  }

  /// 목록의 방이 화면에 보일 때 부른다. 마지막 방이고 다음 페이지가 있으면 이어 붙인다 (이미 있는 방은 한 번만).
  @MainActor
  func loadMoreIfNeeded(currentRoomID: Int64) async {
    guard currentRoomID == rooms.last?.id, let cursor = nextCursor, !isLoadingMore else {
      return
    }
    isLoadingMore = true
    let generation = loadGeneration
    do {
      let page = try await fetchChatRoomsUseCase.execute(cursor: cursor)
      guard generation == loadGeneration else {
        return
      }
      let known = Set(rooms.map(\.id))
      rooms += page.rooms.filter { !known.contains($0.id) }
      nextCursor = page.nextCursor
    } catch {
      if generation == loadGeneration, !error.isCancellation {
        errorMessage = error.userMessage(fallback: "채팅 목록을 더 불러오지 못했어요.")
      }
    }
    if generation == loadGeneration {
      isLoadingMore = false
    }
  }

  /// 탭 배지 · 헤더의 안읽음 합계. 실패해도 목록은 그대로 두고 이전 값을 유지한다.
  @MainActor
  func refreshUnreadCount() async {
    do {
      unreadCount = try await fetchChatUnreadCountUseCase.execute()
      loadedUnreadCount = unreadCount
    } catch {
      if !error.isCancellation {
        chatListLogger.warning("채팅 안읽음 수 조회 실패: \(error)")
      }
    }
  }

  /// 전체 읽음 — 응답의 남은 합계로 배지를 바꾸고 목록을 첫 페이지부터 다시 받는다.
  @MainActor
  func markAllAsRead() async {
    do {
      unreadCount = try await markAllChatRoomsReadUseCase.execute()
      loadedUnreadCount = unreadCount
      try await reloadFirstPage()
    } catch {
      guard !error.isCancellation else {
        return
      }
      errorMessage = error.userMessage(fallback: "읽음 처리하지 못했어요.")
    }
  }

  // MARK: - 실시간

  /// 채팅 실시간 연결을 연다 (포그라운드 · 로그인된 메인 화면).
  @MainActor
  func startRealtime() async {
    await startChatRealtimeUseCase.execute()
  }

  /// 채팅 실시간 연결을 닫는다 (백그라운드 · 메인 화면을 떠남).
  @MainActor
  func stopRealtime() async {
    await stopChatRealtimeUseCase.execute()
  }

  /// 실시간 사건을 받아 목록 · 안읽음에 반영한다. 구독한 Task 가 취소되거나 연결 객체가 끝낼 때까지 돈다.
  @MainActor
  func observeEvents() async {
    for await event in await observeChatEventsUseCase.execute() {
      await handle(event)
    }
  }

  @MainActor
  func handle(_ event: ChatEvent) async {
    switch event {
    case .connected:
      // 끊긴 동안의 사건은 다시 오지 않는다 — 목록 · 안읽음을 서버에서 다시 받는다.
      await load()
    case let .messageCreated(roomID, message):
      guard let index = rooms.firstIndex(where: { $0.id == roomID }) else {
        // 처음 보는 방(새 지원 등) — 서버 목록을 다시 받는다.
        await load()
        return
      }
      // 서버 정렬(고정한 방 먼저, 각각 마지막 채팅 최신순)과 같게 올린다:
      // 고정한 방은 맨 위, 고정 안 한 방은 고정한 방들 바로 아래. 안읽음은 unreadUpdated 가 바꾼다.
      var room = rooms.remove(at: index)
      room.lastMessage = message.text
      room.lastMessageAt = message.sentAt
      let insertIndex = room.isPinned ? 0 : (rooms.firstIndex { !$0.isPinned } ?? rooms.count)
      rooms.insert(room, at: insertIndex)
    case let .roomUpdated(update):
      guard let index = rooms.firstIndex(where: { $0.id == update.roomID }) else {
        return
      }
      rooms[index].status = update.status
      rooms[index].proposalStatus = update.proposalStatus
      rooms[index].offerStatus = update.offerStatus
    case let .unreadUpdated(roomID, roomUnreadCount, totalUnreadCount):
      if let index = rooms.firstIndex(where: { $0.id == roomID }) {
        rooms[index].unreadCount = roomUnreadCount
      }
      unreadCount = totalUnreadCount
      loadedUnreadCount = totalUnreadCount
    case .readUpdated:
      // 상대 읽음 위치는 채팅방 화면만 쓴다.
      break
    }
  }

  @MainActor
  private func reloadFirstPage() async throws {
    loadGeneration += 1
    isLoadingMore = false
    let page = try await fetchChatRoomsUseCase.execute(cursor: nil)
    rooms = page.rooms
    nextCursor = page.nextCursor
  }
}

// MARK: - Preview

/// SwiftUI `#Preview` 전용 — 더미 데이터로 채운 VM 을 만든다. 운영 코드에서 호출하지 않는다.
extension ChatListViewModel {
  static func preview() -> ChatListViewModel {
    let viewModel = ChatListViewModel(
      fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: DIContainer.chatRepository),
      fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase(repository: DIContainer.chatRepository),
      markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: DIContainer.chatRepository),
      observeChatEventsUseCase: ObserveChatEventsUseCase(repository: DIContainer.chatRealtimeRepository),
      startChatRealtimeUseCase: StartChatRealtimeUseCase(repository: DIContainer.chatRealtimeRepository),
      stopChatRealtimeUseCase: StopChatRealtimeUseCase(repository: DIContainer.chatRealtimeRepository)
    )
    viewModel.rooms = [
      ChatRoom(
        id: 520, proposalID: 3, offerID: 20, proposalTitle: "약국에서 약 수령", myRole: .orderer,
        partnerName: "성실한치타", lastMessage: "안녕하세요! 요청하신 시간에 도착할 수 있어요.", lastMessageAt: Date(),
        unreadCount: 1, status: .active, proposalStatus: .offered, offerStatus: .waiting,
        isPinned: true, isMuted: false
      ),
      ChatRoom(
        id: 530, proposalID: 4, offerID: 30, proposalTitle: "택배 맡기기", myRole: .runner,
        partnerName: "이웃주민1", lastMessage: "내일 오전 10시에 편의점 앞에서 만나요.",
        lastMessageAt: Date().addingTimeInterval(-3600),
        unreadCount: 0, status: .active, proposalStatus: .matched, offerStatus: .accepted,
        isPinned: false, isMuted: true
      ),
      ChatRoom(
        id: 582, proposalID: 12, offerID: 82, proposalTitle: "세탁소 픽업", myRole: .runner,
        partnerName: "이웃주민4", lastMessage: "환불이 완료됐어요.", lastMessageAt: Date().addingTimeInterval(-86400),
        unreadCount: 0, status: .closed, proposalStatus: .refunded, offerStatus: .cancelled,
        isPinned: false, isMuted: false
      )
    ]
    return viewModel
  }
}
