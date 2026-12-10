//
//  ChatRoomViewModel.swift
//  Kkobungdan
//
//  채팅 상세 VM. 하단 액션 바는 서버가 준 요청 · 지원 상태와 내 입장(행님/꼬붕)으로,
//  입력 가능 여부는 대화방 상태(ACTIVE)로 정한다 (decisions/0001-chat-display-state.md).
//  지원 취소 · 매칭 · 임무 수행 완료는 상세 화면과 같은 유스케이스를 쓰고(대화방의 지원 ID 로 호출),
//  안내 문구는 서버 시스템 메시지로 받는다.
//  실시간(WebSocket) 사건으로 새 메시지 · 방 상태 · 상대 읽음 위치를 반영한다 (docs/API/chat-websocket.md).
//

import Foundation
import OSLog

private let chatRoomLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Chat")

/// 채팅 상세 하단 액션 바(입력창 위 보라색 바).
enum ChatRoomBottomAction: Equatable {
  /// 꼬붕 · 대기중
  case cancelOffer
  /// 행님 · 대기중
  case acceptOffer
  /// 진행중 · 내가 아직 임무 수행 완료를 누르지 않음
  case completeMission
  /// 완료
  case viewMission

  var message: String {
    switch self {
    case .cancelOffer: return "행님의 매칭 확정을 기다리고 있어요"
    case .acceptOffer: return "채팅으로 조건을 확인하셨나요?"
    case .completeMission: return "임무 수행을 완료하겠습니까?"
    case .viewMission: return "완료 · 상태와 처리 내역"
    }
  }

  var buttonTitle: String {
    switch self {
    case .cancelOffer: return "지원 취소"
    case .acceptOffer: return "이 꼬붕과 매칭"
    case .completeMission: return "임무 수행 완료"
    case .viewMission: return "임무 보기"
    }
  }
}

/// 아직 서버에 저장되지 않은 내 메시지. 전송 ID 를 고정해 두고, 실패하면 같은 ID 로 다시 보낸다 (서버 멱등).
struct PendingChatMessage: Equatable, Identifiable {
  enum State: Equatable {
    case sending
    case failed
  }

  var clientMessageID: String
  let text: String
  var state: State

  var id: String {
    clientMessageID
  }
}

/// 메시지 목록의 한 줄 — 날짜 구분선 · 메시지 · 아직 저장되지 않은 내 메시지.
enum ChatRoomItem: Identifiable, Equatable {
  case date(Date)
  case message(ChatMessage)
  case pending(PendingChatMessage)

  var id: String {
    switch self {
    case let .date(date): return "date-\(date.timeIntervalSince1970)"
    case let .message(message): return "message-\(message.id)"
    case let .pending(pending): return "pending-\(pending.id)"
    }
  }
}

@Observable
final class ChatRoomViewModel: LoadableViewModel {
  let roomID: Int64

  var room: ChatRoomDetail?
  /// 서버에 저장된 메시지 (seq 순)
  var messages: [ChatMessage] = []
  /// 보내는 중 · 실패한 내 메시지. 목록 맨 아래에 보인다.
  var pendingMessages: [PendingChatMessage] = []
  /// 더 앞선 메시지가 있는지 (위로 스크롤하면 불러온다)
  var hasPrevious: Bool = false
  /// 이 seq 까지는 읽음 요청을 보냈다 (서버 기록 포함). 같거나 앞선 seq 로는 다시 보내지 않는다.
  private var lastReadRequestedSeq: Int64 = 0
  private var isLoadingPrevious = false
  /// 진행 중인 새 메시지 재조회. 겹쳐 불리면 이 작업을 함께 기다린다 (concurrency.md inflight 패턴).
  private var refreshTask: Task<Void, Never>?
  var draft: String = ""
  var isLoading: Bool = false
  var isSending: Bool = false
  var isPerformingAction: Bool = false
  var errorMessage: String?
  /// 성공 안내 토스트 (고정 · 알림 · 차단 결과)
  var noticeMessage: String?

  private let fetchChatRoomDetailUseCase: FetchChatRoomDetailUseCase
  private let fetchChatMessagesUseCase: FetchChatMessagesUseCase
  private let sendChatMessageUseCase: SendChatMessageUseCase
  private let markChatRoomReadUseCase: MarkChatRoomReadUseCase
  private let cancelOfferUseCase: CancelOfferUseCase
  private let acceptOfferUseCase: AcceptOfferUseCase
  private let completeDeliveryUseCase: CompleteDeliveryUseCase
  private let confirmReceivedUseCase: ConfirmReceivedUseCase
  private let observeChatEventsUseCase: ObserveChatEventsUseCase
  private let setChatRoomPinnedUseCase: SetChatRoomPinnedUseCase
  private let setChatRoomMutedUseCase: SetChatRoomMutedUseCase
  private let blockUserUseCase: BlockUserUseCase
  private let unblockUserUseCase: UnblockUserUseCase

  init(
    roomID: Int64,
    fetchChatRoomDetailUseCase: FetchChatRoomDetailUseCase,
    fetchChatMessagesUseCase: FetchChatMessagesUseCase,
    sendChatMessageUseCase: SendChatMessageUseCase,
    markChatRoomReadUseCase: MarkChatRoomReadUseCase,
    cancelOfferUseCase: CancelOfferUseCase,
    acceptOfferUseCase: AcceptOfferUseCase,
    completeDeliveryUseCase: CompleteDeliveryUseCase,
    confirmReceivedUseCase: ConfirmReceivedUseCase,
    observeChatEventsUseCase: ObserveChatEventsUseCase,
    setChatRoomPinnedUseCase: SetChatRoomPinnedUseCase,
    setChatRoomMutedUseCase: SetChatRoomMutedUseCase,
    blockUserUseCase: BlockUserUseCase,
    unblockUserUseCase: UnblockUserUseCase
  ) {
    self.roomID = roomID
    self.fetchChatRoomDetailUseCase = fetchChatRoomDetailUseCase
    self.fetchChatMessagesUseCase = fetchChatMessagesUseCase
    self.sendChatMessageUseCase = sendChatMessageUseCase
    self.markChatRoomReadUseCase = markChatRoomReadUseCase
    self.cancelOfferUseCase = cancelOfferUseCase
    self.acceptOfferUseCase = acceptOfferUseCase
    self.completeDeliveryUseCase = completeDeliveryUseCase
    self.confirmReceivedUseCase = confirmReceivedUseCase
    self.observeChatEventsUseCase = observeChatEventsUseCase
    self.setChatRoomPinnedUseCase = setChatRoomPinnedUseCase
    self.setChatRoomMutedUseCase = setChatRoomMutedUseCase
    self.blockUserUseCase = blockUserUseCase
    self.unblockUserUseCase = unblockUserUseCase
  }

  // MARK: - Derived

  /// 하단 안내 · 버튼. decisions/0001-chat-display-state.md 의 표를 따른다.
  var bottomAction: ChatRoomBottomAction? {
    guard let room else {
      return nil
    }
    switch room.offerStatus {
    case .waiting:
      return room.myRole == .runner ? .cancelOffer : .acceptOffer
    case .accepted, .runnerCompleted:
      // 양측이 모두 눌러야 완료 — 이미 누른 쪽만 버튼을 숨기고 상대를 기다리는 안내(시스템 메시지)를 본다.
      return didICompleteMission(room) ? nil : .completeMission
    case .allCompleted:
      return .viewMission
    case .disputed, .rejected, .cancelled:
      return nil
    }
  }

  /// 내 완료 여부: 꼬붕은 지원 RUNNER_COMPLETED, 행님은 요청 ORDER_COMPLETED.
  private func didICompleteMission(_ room: ChatRoomDetail) -> Bool {
    switch room.myRole {
    case .runner: return room.offerStatus == .runnerCompleted
    case .orderer: return room.proposalStatus == .orderCompleted
    }
  }

  var canSendMessage: Bool {
    room?.canSendMessage ?? false
  }

  /// 입력창 대신 보여 줄 안내. 대화방이 끝났으면 종료 안내가 먼저고, 진행 중이면 차단한 쪽에 따라 다르다
  /// (상대가 차단했다는 사실은 드러내지 않는다).
  var closedNotice: String {
    guard let room, room.status == .active else {
      return "채팅이 종료되었습니다. 이전 메시지는 계속 볼 수 있어요."
    }
    switch room.blockStatus {
    case .blockedByMe:
      return "차단한 사용자예요. 차단을 해제하면 대화할 수 있어요."
    case .blockedByPartner:
      return "지금은 메시지를 보낼 수 없어요."
    case .none:
      return "채팅이 종료되었습니다. 이전 메시지는 계속 볼 수 있어요."
    }
  }

  /// 상대가 아직 읽지 않은 내 메시지 ('1' 표시).
  func isUnreadByPartner(_ message: ChatMessage) -> Bool {
    guard message.sender == .me, let room else {
      return false
    }
    return message.seq > room.partnerLastReadSeq
  }

  /// 보낼 수 있는 입력: 공백 · 줄바꿈만이 아니고 화면 글자 기준 500자 이하 (서버 CHAT-REQ-003).
  var canSubmitDraft: Bool {
    canSendMessage && !isSending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && draft.count <= Self.maxMessageLength
  }

  /// 메시지 사이에 날짜가 바뀌면 날짜 구분선을 끼워 넣는다. 저장 전 내 메시지는 맨 아래에 붙인다.
  var items: [ChatRoomItem] {
    var result: [ChatRoomItem] = []
    var previous: Date?
    for message in messages {
      if previous.map({ !DisplayFormatter.isSameChatDay($0, message.sentAt) }) ?? true {
        result.append(.date(message.sentAt))
      }
      result.append(.message(message))
      previous = message.sentAt
    }
    result += pendingMessages.map { .pending($0) }
    return result
  }

  // MARK: - Load

  @MainActor
  func load() async {
    await withLoading(fallback: "채팅을 불러오지 못했어요.") {
      async let roomTask = fetchChatRoomDetailUseCase.execute(roomID: roomID)
      async let messagesTask = fetchChatMessagesUseCase.execute(roomID: roomID, query: .latest)
      let (room, page) = try await (roomTask, messagesTask)
      self.room = room
      messages = page.messages
      hasPrevious = page.hasPrevious
      lastReadRequestedSeq = max(lastReadRequestedSeq, room.myLastReadSeq)
    }
    if let room {
      await markReadIfNeeded()
    }
  }

  // MARK: - Paging · Read

  /// 맨 위 메시지가 보이면 부른다. 가장 앞 seq 보다 이전 메시지를 앞에 붙인다.
  @MainActor
  func loadPreviousIfNeeded() async {
    guard hasPrevious, !isLoadingPrevious, let first = messages.first else {
      return
    }
    isLoadingPrevious = true
    do {
      let page = try await fetchChatMessagesUseCase.execute(roomID: roomID, query: .before(seq: first.seq))
      merge(page.messages)
      hasPrevious = page.hasPrevious
    } catch {
      if !error.isCancellation {
        errorMessage = error.userMessage(fallback: "이전 메시지를 불러오지 못했어요.")
      }
    }
    isLoadingPrevious = false
  }

  /// 마지막 메시지 뒤의 새 메시지를 받아 붙이고 읽음 처리한다. 포그라운드 복귀 · 전송 뒤에 부른다 (폴링 없음).
  /// 겹쳐 불리면 진행 중인 재조회를 함께 기다린다.
  @MainActor
  func refreshNewMessages() async {
    if let refreshTask {
      await refreshTask.value
      return
    }
    let task = Task { await fetchNewMessages() }
    refreshTask = task
    await task.value
    refreshTask = nil
  }

  /// 이 방에 온 채팅 푸시. 이미 가진 메시지(id 또는 seq)면 무시하고, 아니면 새 메시지를 받아 읽음 처리한다.
  @MainActor
  func handlePush(messageID: Int64, seq: Int64) async {
    // 첫 로딩 전이면 진행 중인 로딩이 최신 페이지를 받는다 (after 0 으로 가장 오래된 페이지를 받지 않게).
    if messages.isEmpty || messages.contains(where: { $0.id == messageID }) || (messages.last?.seq ?? 0) >= seq {
      return
    }
    await refreshNewMessages()
  }

  @MainActor
  private func fetchNewMessages() async {
    let afterSeq = messages.last?.seq ?? 0
    do {
      let page = try await fetchChatMessagesUseCase.execute(roomID: roomID, query: .after(seq: afterSeq))
      merge(page.messages)
      await markReadIfNeeded()
    } catch {
      if !error.isCancellation {
        let roomID = roomID
        chatRoomLogger.warning("새 메시지 재조회 실패: room=\(roomID) \(error)")
      }
    }
  }

  /// 받은 메시지를 id 로 중복 없이 합치고 seq 순으로 정렬한다. 어떤 응답이 먼저 와도 결과가 같다.
  @MainActor
  private func merge(_ received: [ChatMessage]) {
    guard !received.isEmpty else {
      return
    }
    var byID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
    for message in received {
      byID[message.id] = message
    }
    messages = byID.values.sorted { $0.seq < $1.seq }
  }

  /// 마지막 메시지까지 읽음 처리한다. 이미 요청한 seq 이하면 보내지 않는다 (서버 읽음 위치는 뒤로만 간다).
  /// 요청 전에 값을 먼저 올려 겹친 호출이 같은 seq 를 다시 보내지 않게 하고, 실패하면 되돌려 다음 기회에 다시 보낸다.
  @MainActor
  private func markReadIfNeeded() async {
    guard let target = messages.last?.seq, target > lastReadRequestedSeq else {
      return
    }
    let previous = lastReadRequestedSeq
    lastReadRequestedSeq = target
    do {
      try await markChatRoomReadUseCase.execute(roomID: roomID, seq: target)
    } catch {
      if lastReadRequestedSeq == target {
        lastReadRequestedSeq = previous
      }
      if !error.isCancellation {
        let roomID = roomID
        chatRoomLogger.warning("읽음 처리 실패: room=\(roomID) seq=\(target) \(error)")
      }
    }
  }

  // MARK: - 실시간

  /// 실시간 사건을 받아 이 방에 반영한다. 화면을 떠나 Task 가 취소될 때까지 돈다.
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
      // 끊긴 동안의 사건은 다시 오지 않는다 — 첫 로딩이 끝났으면 상세 · 새 메시지를 다시 받는다.
      guard room != nil else {
        return
      }
      await reloadRoom()
      await refreshNewMessages()
    case let .messageCreated(eventRoomID, message):
      guard eventRoomID == roomID else {
        return
      }
      await receive(message)
    case let .roomUpdated(update):
      guard update.roomID == roomID, let room, update.version >= room.version else {
        return
      }
      self.room?.status = update.status
      self.room?.proposalStatus = update.proposalStatus
      self.room?.offerStatus = update.offerStatus
      self.room?.blockStatus = update.blockStatus
      self.room?.version = update.version
    case let .readUpdated(eventRoomID, lastReadSeq, version):
      guard eventRoomID == roomID, let room, version >= room.version else {
        return
      }
      self.room?.partnerLastReadSeq = max(room.partnerLastReadSeq, lastReadSeq)
      self.room?.version = version
    case .unreadUpdated:
      // 안읽음 수는 목록 화면이 쓴다.
      break
    }
  }

  /// 이 방의 새 메시지. 바로 다음 seq 면 붙이고, 건너뛰었으면 빠진 메시지까지 다시 받는다.
  @MainActor
  private func receive(_ message: ChatMessage) async {
    // 첫 로딩 전이면(상세 · 메시지는 함께 채워진다) 진행 중인 로딩이 최신 페이지를 받는다.
    // 이미 가진 메시지면 무시한다. 메시지가 없는 방이면 seq 1 이 다음 메시지다.
    let lastSeq = messages.last?.seq ?? 0
    guard room != nil, message.seq > lastSeq, !messages.contains(where: { $0.id == message.id }) else {
      return
    }
    guard message.seq == lastSeq + 1 else {
      await refreshNewMessages()
      return
    }
    merge([message])
    if message.sender == .me {
      // 서버는 전송한 채팅까지 읽음으로 본다 (CHAT-REQ-010)
      lastReadRequestedSeq = max(lastReadRequestedSeq, message.seq)
    } else {
      await markReadIfNeeded()
    }
  }

  // MARK: - Send

  /// 화면 글자 기준 최대 길이 (서버 CHAT-REQ-003)
  static let maxMessageLength = 500

  /// 입력을 저장 전 메시지로 옮기고 보낸다. 전송 ID 는 메시지마다 새로 만들고, 실패하면 그대로 남겨 재시도에 쓴다.
  @MainActor
  func send() async {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard canSubmitDraft else {
      return
    }
    let pending = PendingChatMessage(clientMessageID: UUID().uuidString, text: text, state: .sending)
    pendingMessages.append(pending)
    draft = ""
    await deliver(clientMessageID: pending.clientMessageID)
  }

  /// 실패한 메시지를 같은 전송 ID 로 다시 보낸다. 서버가 한 번만 저장하므로 중복되지 않는다.
  @MainActor
  func retry(clientMessageID: String) async {
    guard !isSending,
          let index = pendingMessages.firstIndex(where: { $0.clientMessageID == clientMessageID }),
          pendingMessages[index].state == .failed
    else {
      return
    }
    pendingMessages[index].state = .sending
    await deliver(clientMessageID: clientMessageID)
  }

  /// 실패한 메시지를 지운다 (서버에는 저장되지 않았다).
  @MainActor
  func deletePending(clientMessageID: String) {
    pendingMessages.removeAll { $0.clientMessageID == clientMessageID && $0.state == .failed }
  }

  @MainActor
  private func deliver(clientMessageID: String) async {
    guard let pending = pendingMessages.first(where: { $0.clientMessageID == clientMessageID }) else {
      return
    }
    isSending = true
    errorMessage = nil
    do {
      let message = try await sendChatMessageUseCase.execute(
        roomID: roomID,
        clientMessageID: clientMessageID,
        text: pending.text
      )
      pendingMessages.removeAll { $0.clientMessageID == clientMessageID }
      merge([message])
      // 서버는 전송한 채팅까지 읽음으로 본다 (CHAT-REQ-010)
      lastReadRequestedSeq = max(lastReadRequestedSeq, message.seq)
      isSending = false
      await refreshNewMessages()
      return
    } catch {
      let roomClosed = handleSendFailure(error, clientMessageID: clientMessageID)
      isSending = false
      if roomClosed {
        await reloadRoom()
      }
    }
  }

  /// 전송 실패 처리. 보낼 수 없는 방이면 메시지를 지우고 대화방을 다시 불러오고(입력 닫힘),
  /// 전송 ID 충돌이면 새 ID 로 바꿔 실패로 둔다. 그 외에는 같은 ID 로 재시도할 수 있게 실패로 둔다.
  /// 대화방을 다시 불러와야 하면(보낼 수 없는 방) true.
  @MainActor
  private func handleSendFailure(_ error: Error, clientMessageID: String) -> Bool {
    guard let index = pendingMessages.firstIndex(where: { $0.clientMessageID == clientMessageID }) else {
      return false
    }
    if error.isServerError(.chatRoomNotSendable) {
      pendingMessages.remove(at: index)
      errorMessage = error.userMessage(fallback: "채팅을 보낼 수 없는 대화방이에요.")
      return true
    }
    if error.isServerError(.chatMessageIDConflict) {
      pendingMessages[index].clientMessageID = UUID().uuidString
    }
    pendingMessages[index].state = .failed
    if !error.isCancellation {
      errorMessage = error.userMessage(fallback: "메시지를 보내지 못했어요.")
    }
    return false
  }

  /// 대화방 상세를 다시 받는다. 조회하는 동안 실시간 사건으로 더 새 version 을 반영했으면 늦게 온 옛 응답으로 되돌리지 않는다.
  @MainActor
  private func reloadRoom() async {
    do {
      let fetched = try await fetchChatRoomDetailUseCase.execute(roomID: roomID)
      if let current = room, fetched.version < current.version {
        return
      }
      room = fetched
    } catch {
      if !error.isCancellation {
        let roomID = roomID
        chatRoomLogger.warning("대화방 다시 불러오기 실패: room=\(roomID) \(error)")
      }
    }
  }

  // MARK: - Actions

  /// 꼬붕이 대기중 지원을 취소한다. 대화방은 남고 '지원 취소' 안내와 함께 종료된다.
  @MainActor
  func cancelOffer() async {
    guard let room else {
      return
    }
    await performAction(fallback: "지원을 취소하지 못했어요.") {
      try await cancelOfferUseCase.execute(offerID: room.offerID)
    }
  }

  /// 행님이 이 대화방의 꼬붕과 매칭한다. `POST /v1/offer/{offerId}/accept`
  @MainActor
  func acceptOffer() async {
    guard let room else {
      return
    }
    await performAction(fallback: "매칭하지 못했어요. 잠시 후 다시 시도해주세요.") {
      _ = try await acceptOfferUseCase.execute(offerID: room.offerID)
    }
  }

  /// 임무 수행 완료. 꼬붕은 배달 완료, 행님은 수령 확인 — 양측 모두 누르면 미션 완료.
  @MainActor
  func completeMission() async {
    guard let room else {
      return
    }
    await performAction(fallback: "임무 완료 처리에 실패했어요. 잠시 후 다시 시도해주세요.") {
      switch room.myRole {
      case .runner:
        _ = try await completeDeliveryUseCase.execute(offerID: room.offerID)
      case .orderer:
        _ = try await confirmReceivedUseCase.execute(proposalID: room.proposalID)
      }
    }
  }

  // MARK: - Menu

  /// 상단 고정 · 해제. 나에게만 적용되고 version 이 오르지 않으니 성공하면 값만 바꾼다 (목록 순서는 목록이 다시 받는다).
  @MainActor
  func togglePinned() async {
    guard let room else {
      return
    }
    let isPinned = !room.isPinned
    await updatePreference(fallback: isPinned ? "고정하지 못했어요." : "고정을 해제하지 못했어요.") {
      try await setChatRoomPinnedUseCase.execute(roomID: room.id, isPinned: isPinned)
      self.room?.isPinned = isPinned
      noticeMessage = isPinned ? "상단에 고정했어요." : "고정을 해제했어요."
    }
  }

  /// 알림 끄기 · 켜기. 꺼도 안읽음 수 · 배지는 그대로다.
  @MainActor
  func toggleMuted() async {
    guard let room else {
      return
    }
    let isMuted = !room.isMuted
    await updatePreference(fallback: isMuted ? "알림을 끄지 못했어요." : "알림을 켜지 못했어요.") {
      try await setChatRoomMutedUseCase.execute(roomID: room.id, isMuted: isMuted)
      self.room?.isMuted = isMuted
      noticeMessage = isMuted ? "알림을 껐어요." : "알림을 켰어요."
    }
  }

  /// 상대 사용자 차단. 양쪽 모두 보낼 수 없게 되고, 대화방은 그대로 남는다. 차단 상태는 상세를 다시 받아 서버 값으로 맞춘다.
  @MainActor
  func blockPartner() async {
    guard let room else {
      return
    }
    await performAction(fallback: "차단하지 못했어요. 잠시 후 다시 시도해주세요.", successNotice: "차단했어요.") {
      try await blockUserUseCase.execute(userID: room.partnerID)
    }
  }

  /// 내가 한 차단 해제. 상대도 나를 차단했다면 그 차단은 남는다 (상세의 blockStatus 로 보인다).
  @MainActor
  func unblockPartner() async {
    guard let room else {
      return
    }
    await performAction(fallback: "차단을 해제하지 못했어요. 잠시 후 다시 시도해주세요.", successNotice: "차단을 해제했어요.") {
      try await unblockUserUseCase.execute(userID: room.partnerID)
    }
  }

  @MainActor
  private func updatePreference(fallback: String, operation: () async throws -> Void) async {
    guard !isPerformingAction else {
      return
    }
    isPerformingAction = true
    // 성공 · 오류 토스트는 같은 자리에 뜬다 — 새 동작을 시작하면 둘 다 지워 겹치지 않게 한다.
    errorMessage = nil
    noticeMessage = nil
    do {
      try await operation()
    } catch {
      if !error.isCancellation {
        errorMessage = error.userMessage(fallback: fallback)
      }
    }
    isPerformingAction = false
  }

  /// 상태를 바꾸는 행동 후, 서버가 남긴 안내 메시지와 새 상태를 다시 받아온다.
  /// 메시지는 갈아 끼우지 않고 새 메시지만 붙인다 — 위로 올려 불러온 기록이 사라지지 않게.
  @MainActor
  private func performAction(
    fallback: String,
    successNotice: String? = nil,
    operation: () async throws -> Void
  ) async {
    guard !isPerformingAction else {
      return
    }
    isPerformingAction = true
    // 성공 · 오류 토스트는 같은 자리에 뜬다 — 새 동작을 시작하면 둘 다 지워 겹치지 않게 한다.
    errorMessage = nil
    noticeMessage = nil
    do {
      try await operation()
      if let successNotice {
        noticeMessage = successNotice
      }
      NotificationCenter.default.post(name: .proposalListNeedsRefresh, object: nil)
      await reloadRoom()
      await refreshNewMessages()
    } catch {
      if !error.isCancellation {
        errorMessage = error.userMessage(fallback: fallback)
      }
    }
    isPerformingAction = false
  }
}

// MARK: - Preview

/// SwiftUI `#Preview` 전용 — 더미 데이터로 채운 VM 을 만든다. 운영 코드에서 호출하지 않는다.
extension ChatRoomViewModel {
  static func preview(
    myRole: ChatRole = .runner,
    status: ChatRoomStatus = .active,
    proposalStatus: ProposalStatus = .offered,
    offerStatus: OfferStatus = .waiting
  ) -> ChatRoomViewModel {
    let viewModel = ChatRoomViewModel(
      roomID: 50,
      fetchChatRoomDetailUseCase: FetchChatRoomDetailUseCase(repository: DIContainer.chatRepository),
      fetchChatMessagesUseCase: FetchChatMessagesUseCase(repository: DIContainer.chatRepository),
      sendChatMessageUseCase: SendChatMessageUseCase(repository: DIContainer.chatRepository),
      markChatRoomReadUseCase: MarkChatRoomReadUseCase(repository: DIContainer.chatRepository),
      cancelOfferUseCase: CancelOfferUseCase(repository: DIContainer.offerRepository),
      acceptOfferUseCase: AcceptOfferUseCase(repository: DIContainer.offerRepository),
      completeDeliveryUseCase: CompleteDeliveryUseCase(repository: DIContainer.offerRepository),
      confirmReceivedUseCase: ConfirmReceivedUseCase(repository: DIContainer.proposalRepository),
      observeChatEventsUseCase: ObserveChatEventsUseCase(repository: DIContainer.chatRealtimeRepository),
      setChatRoomPinnedUseCase: SetChatRoomPinnedUseCase(repository: DIContainer.chatRepository),
      setChatRoomMutedUseCase: SetChatRoomMutedUseCase(repository: DIContainer.chatRepository),
      blockUserUseCase: BlockUserUseCase(repository: DIContainer.blockRepository),
      unblockUserUseCase: UnblockUserUseCase(repository: DIContainer.blockRepository)
    )
    let now = Date()
    viewModel.room = ChatRoomDetail(
      id: 550,
      proposalID: 1,
      offerID: 50,
      proposalTitle: "성수 베이커리 소금빵 웨이팅",
      myRole: myRole,
      partnerID: "preview-partner",
      partnerName: myRole == .runner ? "성수동 행님" : "카야잼",
      status: status,
      proposalStatus: proposalStatus,
      offerStatus: offerStatus,
      myLastReadSeq: 3,
      partnerLastReadSeq: 2,
      version: 0,
      isPinned: false,
      isMuted: false,
      blockStatus: .none,
      errandFee: 10000,
      deadline: now.addingTimeInterval(86400)
    )
    viewModel.messages = [
      ChatMessage(id: 1, seq: 1, sender: .system, text: "지원으로 채팅이 시작되었어요.", sentAt: now.addingTimeInterval(-600)),
      ChatMessage(id: 2, seq: 2, sender: .counterpart, text: "안녕하세요! 요청하신 시간에 도착할 수 있어요. 만날 장소를 알려주세요.", sentAt: now.addingTimeInterval(-300)),
      ChatMessage(id: 3, seq: 3, sender: .me, text: "안녕하세요! 오후 3시에 도착할 수 있어요.", sentAt: now.addingTimeInterval(-120))
    ]
    return viewModel
  }
}
