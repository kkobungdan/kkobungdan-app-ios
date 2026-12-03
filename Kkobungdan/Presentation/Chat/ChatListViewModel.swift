//
//  ChatListViewModel.swift
//  Kkobungdan
//
//  채팅 탭 루트 VM. 탭바 채팅 뱃지(안읽음 수)도 이 VM 이 제공한다.
//

import Foundation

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

  private let fetchChatRoomsUseCase: FetchChatRoomsUseCase
  private let markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase

  init(
    fetchChatRoomsUseCase: FetchChatRoomsUseCase,
    markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase
  ) {
    self.fetchChatRoomsUseCase = fetchChatRoomsUseCase
    self.markAllChatRoomsReadUseCase = markAllChatRoomsReadUseCase
  }

  var filteredRooms: [ChatRoom] {
    switch filter {
    case .all: return rooms
    case .unread: return rooms.filter { $0.unreadCount > 0 }
    // 진행중 = 채팅을 보낼 수 있는 대화방 (decisions/0001-chat-display-state.md)
    case .inProgress: return rooms.filter { $0.status == .active }
    }
  }

  /// 전체 안읽음 메시지 수. 헤더 개수·탭바 뱃지에 쓴다.
  var unreadCount: Int {
    rooms.reduce(0) { $0 + $1.unreadCount }
  }

  @MainActor
  func load() async {
    await withLoading(fallback: "채팅 목록을 불러오지 못했어요.") {
      rooms = try await fetchChatRoomsUseCase.execute()
    }
  }

  @MainActor
  func markAllAsRead() async {
    do {
      try await markAllChatRoomsReadUseCase.execute()
      rooms = try await fetchChatRoomsUseCase.execute()
    } catch {
      guard !error.isCancellation else {
        return
      }
      errorMessage = error.userMessage(fallback: "읽음 처리하지 못했어요.")
    }
  }
}

// MARK: - Preview

/// SwiftUI `#Preview` 전용 — 더미 데이터로 채운 VM 을 만든다. 운영 코드에서 호출하지 않는다.
extension ChatListViewModel {
  static func preview() -> ChatListViewModel {
    let viewModel = ChatListViewModel(
      fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: DIContainer.chatRepository),
      markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: DIContainer.chatRepository)
    )
    viewModel.rooms = [
      ChatRoom(
        id: 520, proposalID: 3, offerID: 20, proposalTitle: "약국에서 약 수령", myRole: .orderer,
        partnerName: "성실한치타", lastMessage: "안녕하세요! 요청하신 시간에 도착할 수 있어요.", lastMessageAt: Date(),
        unreadCount: 1, status: .active, proposalStatus: .offered, offerStatus: .waiting
      ),
      ChatRoom(
        id: 530, proposalID: 4, offerID: 30, proposalTitle: "택배 맡기기", myRole: .runner,
        partnerName: "이웃주민1", lastMessage: "내일 오전 10시에 편의점 앞에서 만나요.",
        lastMessageAt: Date().addingTimeInterval(-3600),
        unreadCount: 0, status: .active, proposalStatus: .matched, offerStatus: .accepted
      ),
      ChatRoom(
        id: 582, proposalID: 12, offerID: 82, proposalTitle: "세탁소 픽업", myRole: .runner,
        partnerName: "이웃주민4", lastMessage: "환불이 완료됐어요.", lastMessageAt: Date().addingTimeInterval(-86400),
        unreadCount: 0, status: .closed, proposalStatus: .refunded, offerStatus: .cancelled
      )
    ]
    return viewModel
  }
}
