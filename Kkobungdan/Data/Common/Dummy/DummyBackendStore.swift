//
//  DummyBackendStore.swift
//  Kkobungdan
//
//  Created by 김가희 on 5/18/26.
//
//  더미 환경에서 실제 백엔드의 단일 DB + 트랜잭션 cascade 를 흉내내는 인메모리 저장소.
//  proposal / offer 데이터가 한 actor 안에서 관리되어, 상태 전이가
//  여러 Test*RepositoryImpl 로 흩어지지 않고 이 곳에 모인다.
//

import Foundation

actor DummyBackendStore {
  private var proposals: [Proposal] = Proposal.dummyList
  private var ordererIDByProposalID: [Int64: String] = Proposal.dummyOrdererIDByProposalID
  private var offers: [Offer] = Offer.dummyList
  private var nextProposalID: Int64 = 100
  private var nextOfferID: Int64 = 1000
  private var disputeEvidenceByProposalID: [Int64: DisputeEvidence] = DisputeEvidence.dummyByProposalID
  private var nextDisputeEvidenceID: Int64 = 100
  /// 대화방 ID → 대화방. 대화방 상태는 요청·지원 상태와 별개로 저장하고, 아래 상태 전이마다 서버 규칙대로 함께 갱신한다.
  private var chatRoomByID: [Int64: DummyChatRoom] = ChatRoom.dummyRoomByID
  private var nextChatRoomID: Int64 = 5000
  private var nextChatMessageID: Int64 = 1_000_000
  /// 차단한 사람 userID → 차단당한 사람 userID 들. 한쪽이라도 차단하면 두 사람 사이의 모든 방에서 보낼 수 없다.
  private var blockedUserIDsByUserID: [String: Set<String>] = [:]

  // MARK: - Proposal

  /// 홈 피드용 proposal 목록. `status` 가 비어 있으면 아직 의뢰자가 수락하지 않아 다른 러너가
  /// 지원할 수 있는 활성 상태(`.posted` = 등록 완료·지원 대기 / `.offered` = 새로운 지원 도착)만
  /// 반환하고, 지정되면 해당 상태들로 필터한다.
  func fetchProposals(status: [ProposalStatus], page: Int, size: Int) -> [Proposal] {
    let filtered: [Proposal]
    if status.isEmpty {
      filtered = proposals.filter {
        $0.status == .posted || $0.status == .offered
      }
    } else {
      filtered = proposals.filter { status.contains($0.status) }
    }
    return paginate(filtered, page: page, size: size)
  }

  func fetchProposal(id: Int64) throws -> ProposalDetail {
    guard let proposal = proposals.first(where: { $0.id == id }) else {
      throw RepositoryError.notFound
    }
    return detail(proposal)
  }

  /// 내부 저장 타입 Proposal → 상세 응답 엔티티 ProposalDetail. 요청자 레벨은 ordererID 로 채운다.
  private func detail(_ proposal: Proposal) -> ProposalDetail {
    let ordererID = ordererIDByProposalID[proposal.id] ?? ""
    return ProposalDetail(
      id: proposal.id,
      title: proposal.title,
      content: proposal.content,
      deadline: proposal.deadline,
      errandFee: proposal.errandFee,
      status: proposal.status,
      ordererID: ordererID,
      ordererName: DummySession.displayName(for: ordererID),
      ordererLevel: DummySession.level(for: ordererID)
    )
  }

  func createProposal(
    ordererID: String,
    title: String,
    content: String,
    deadline: Date,
    errandFee: Int
  ) -> Proposal {
    let newID = nextProposalID
    nextProposalID += 1
    let stub = Proposal(
      id: newID,
      title: title,
      content: content,
      deadline: deadline,
      errandFee: errandFee,
      status: .holding
    )
    ordererIDByProposalID[newID] = ordererID
    proposals.insert(stub, at: 0)
    return stub
  }

  func updateProposal(
    id: Int64,
    title: String,
    content: String,
    deadline: Date,
    errandFee: Int?
  ) throws -> Proposal {
    guard let index = proposals.firstIndex(where: { $0.id == id }) else {
      throw RepositoryError.notFound
    }
    let existing = proposals[index]
    guard canEditOrCancel(existing.status) else {
      throw RepositoryError.conflict
    }
    let updated = Proposal(
      id: existing.id,
      title: title,
      content: content,
      deadline: deadline,
      errandFee: errandFee ?? existing.errandFee,
      status: existing.status
    )
    proposals[index] = updated
    return updated
  }

  /// proposal 취소 시 관련 WAITING/ACCEPTED offer 도 같은 트랜잭션으로 REJECTED 전이.
  /// 입금 전(HOLDING) 취소는 즉시 CANCELLED, 입금 확인 후(POSTED/OFFERED) 취소는 환불이 생성되어 REFUND_PENDING.
  func cancelProposal(id: Int64) throws -> Proposal {
    guard let index = proposals.firstIndex(where: { $0.id == id }) else {
      throw RepositoryError.notFound
    }
    let existing = proposals[index]
    guard canEditOrCancel(existing.status) else {
      throw RepositoryError.conflict
    }
    let cancelledStatus: ProposalStatus = existing.status == .holding ? .cancelled : .refundPending
    let cancelled = with(existing, status: cancelledStatus)
    proposals[index] = cancelled
    rejectActiveOffers(forProposalID: id)
    return cancelled
  }

  /// 오더러 수령 확인. `POST /v1/proposal/{id}/confirm-received`
  /// 러너가 이미 완료(RUNNER_COMPLETED)했으면 양측 정산(ALL_COMPLETED), 아니면 ORDER_COMPLETED.
  func confirmReceived(proposalID: Int64) throws -> ProposalDetail {
    guard let proposalIndex = proposals.firstIndex(where: { $0.id == proposalID }) else {
      throw RepositoryError.notFound
    }
    let proposal = proposals[proposalIndex]
    guard proposal.status == .matched else {
      throw RepositoryError.conflict
    }
    if let offerIndex = offers.firstIndex(where: {
      $0.proposalID == proposalID && $0.status == .runnerCompleted
    }) {
      offers[offerIndex] = with(offers[offerIndex], status: .allCompleted)
      updateChatRoom(offerID: offers[offerIndex].id, status: .closed, reason: .allConfirmed, systemMessage: DummyChatSystemText.completed)
      let done = with(proposal, status: .allCompleted)
      proposals[proposalIndex] = done
      return detail(done)
    }
    let updated = with(proposal, status: .orderCompleted)
    proposals[proposalIndex] = updated
    if let offer = offers.first(where: { $0.proposalID == proposalID && $0.status == .accepted }) {
      updateChatRoom(offerID: offer.id, status: .active, reason: nil, systemMessage: DummyChatSystemText.waitingRunnerComplete)
    }
    return detail(updated)
  }

  /// 오더러 분쟁 제기. `POST /v1/proposal/{id}/dispute`
  /// 제기 당사자(actor)는 이 proposal 의 오더러다.
  func raiseProposalDispute(proposalID: Int64, reasonQuestionID: Int64, detailReason: String?) throws -> ProposalDetail {
    guard let proposalIndex = proposals.firstIndex(where: { $0.id == proposalID }) else {
      throw RepositoryError.notFound
    }
    let updated = with(proposals[proposalIndex], status: .disputed)
    proposals[proposalIndex] = updated
    var disputedOfferID: Int64?
    if let offerIndex = offers.firstIndex(where: {
      $0.proposalID == proposalID && ($0.status == .accepted || $0.status == .runnerCompleted)
    }) {
      offers[offerIndex] = with(offers[offerIndex], status: .disputed)
      disputedOfferID = offers[offerIndex].id
      updateChatRoom(offerID: offers[offerIndex].id, status: .inactive, reason: .ordererDisputed, systemMessage: DummyChatSystemText.disputed)
    }
    recordDisputeEvidence(
      proposalID: proposalID,
      offerID: disputedOfferID,
      actorID: ordererIDByProposalID[proposalID] ?? "",
      reasonQuestionID: reasonQuestionID,
      detailReason: detailReason
    )
    return detail(updated)
  }

  // MARK: - Offer

  /// 첫 offer 면 proposal POSTED/WAITING → OFFERED 로 같이 전이.
  /// 대화방을 만들고 '채팅 시작' 안내 뒤에 지원 메시지를 첫 채팅으로 넣는다.
  func createOffer(proposalID: Int64, runnerID: String, message: String) throws -> Offer {
    // 재지원 불가 — 취소·거절된 지원이 있어도 같은 요청에는 다시 지원할 수 없다.
    let duplicated = offers.contains {
      $0.proposalID == proposalID && $0.runnerID == runnerID
    }
    if duplicated {
      throw RepositoryError.conflict
    }
    let newID = nextOfferID
    nextOfferID += 1
    let offer = Offer(
      id: newID,
      proposalID: proposalID,
      runnerID: runnerID,
      runnerName: DummySession.displayName(for: runnerID),
      runnerLevel: DummySession.level(for: runnerID),
      status: .waiting,
      createdAt: Date(),
      chatRoomID: nil
    )
    offers.append(offer)
    updateChatRoom(offerID: newID, status: .active, reason: nil, systemMessage: DummyChatSystemText.started)
    if !message.isEmpty, let roomID = chatRoomID(offerID: newID) {
      // 첫 인사는 꼬붕이 보낸 일반 채팅 (CHAT-REQ-006) — 행님의 안읽음에 들어간다.
      appendChatMessage(roomID: roomID, senderID: runnerID, text: message, clientMessageID: nil)
    }
    promoteToOfferedIfNeeded(proposalID: proposalID)
    return withChatRoom(offer)
  }

  func fetchOffersByProposal(proposalID: Int64, status: [OfferStatus]) -> [Offer] {
    offers
      .filter { $0.proposalID == proposalID && (status.isEmpty || status.contains($0.status)) }
      .sorted { $0.createdAt > $1.createdAt }
      .map(withChatRoom)
  }

  /// `GET /v1/offer/{offerId}` 인메모리 흉내.
  func fetchOfferDetail(offerID: Int64) throws -> OfferDetail {
    guard let offer = offers.first(where: { $0.id == offerID }) else {
      throw RepositoryError.notFound
    }
    return OfferDetail(
      id: offer.id,
      proposalID: offer.proposalID,
      runnerID: offer.runnerID,
      runnerName: offer.runnerName,
      status: offer.status,
      createdAt: offer.createdAt
    )
  }

  func cancelOffer(offerID: Int64) throws {
    guard let index = offers.firstIndex(where: { $0.id == offerID }) else {
      throw RepositoryError.notFound
    }
    guard offers[index].status == .waiting else {
      throw RepositoryError.conflict
    }
    offers[index] = with(offers[index], status: .cancelled)
    updateChatRoom(offerID: offerID, status: .closed, reason: .offerCancelled, systemMessage: DummyChatSystemText.offerCancelled)
  }

  /// `POST /v1/offer/{offerId}/accept` 의 인메모리 흉내.
  /// offer ACCEPTED, 같은 proposal 의 나머지 WAITING offer REJECTED, proposal MATCHED 로 전이.
  func acceptOffer(offerID: Int64) throws -> OfferAcceptResult {
    guard let offerIndex = offers.firstIndex(where: { $0.id == offerID }) else {
      throw RepositoryError.notFound
    }
    let offer = offers[offerIndex]
    guard offer.status == .waiting else {
      throw RepositoryError.conflict
    }
    guard let proposalIndex = proposals.firstIndex(where: { $0.id == offer.proposalID }) else {
      throw RepositoryError.notFound
    }
    let proposal = proposals[proposalIndex]
    guard proposal.status == .offered else {
      throw RepositoryError.conflict
    }

    let rejectedCount = acceptOfferAndRejectOthers(acceptedOfferID: offerID, proposalID: offer.proposalID)
    let matched = with(proposal, status: .matched)
    proposals[proposalIndex] = matched

    return OfferAcceptResult(
      proposalID: matched.id,
      offerID: offerID,
      proposalStatus: .matched,
      acceptedOfferStatus: .accepted,
      rejectedOfferCount: rejectedCount,
      ordererID: ordererIDByProposalID[proposal.id] ?? "",
      runnerID: offer.runnerID,
      acceptedAt: Date()
    )
  }

  /// 러너 배달 완료. `POST /v1/offer/{id}/complete-delivery`
  /// 오더러가 이미 수령 확인(ORDER_COMPLETED)했으면 양측 정산(ALL_COMPLETED), 아니면 RUNNER_COMPLETED.
  func completeDelivery(offerID: Int64) throws -> Offer {
    guard let offerIndex = offers.firstIndex(where: { $0.id == offerID }) else {
      throw RepositoryError.notFound
    }
    let offer = offers[offerIndex]
    guard offer.status == .accepted else {
      throw RepositoryError.conflict
    }
    guard let proposalIndex = proposals.firstIndex(where: { $0.id == offer.proposalID }) else {
      throw RepositoryError.notFound
    }
    let proposal = proposals[proposalIndex]
    if proposal.status == .orderCompleted {
      let done = with(offer, status: .allCompleted)
      offers[offerIndex] = done
      updateChatRoom(offerID: offer.id, status: .closed, reason: .allConfirmed, systemMessage: DummyChatSystemText.completed)
      proposals[proposalIndex] = with(proposal, status: .allCompleted)
      return withChatRoom(done)
    }
    let updated = with(offer, status: .runnerCompleted)
    offers[offerIndex] = updated
    updateChatRoom(offerID: offer.id, status: .active, reason: nil, systemMessage: DummyChatSystemText.waitingOrdererComplete)
    return withChatRoom(updated)
  }

  /// 러너 분쟁 제기. `POST /v1/offer/{id}/dispute`
  /// 제기 당사자(actor)는 이 offer 의 러너다.
  func raiseOfferDispute(offerID: Int64, reasonQuestionID: Int64, detailReason: String?) throws -> Offer {
    guard let offerIndex = offers.firstIndex(where: { $0.id == offerID }) else {
      throw RepositoryError.notFound
    }
    let updated = with(offers[offerIndex], status: .disputed)
    offers[offerIndex] = updated
    updateChatRoom(offerID: updated.id, status: .inactive, reason: .runnerDisputed, systemMessage: DummyChatSystemText.disputed)
    if let proposalIndex = proposals.firstIndex(where: { $0.id == updated.proposalID }) {
      proposals[proposalIndex] = with(proposals[proposalIndex], status: .disputed)
    }
    recordDisputeEvidence(
      proposalID: updated.proposalID,
      offerID: updated.id,
      actorID: updated.runnerID,
      reasonQuestionID: reasonQuestionID,
      detailReason: detailReason
    )
    return withChatRoom(updated)
  }

  /// 분쟁 증빙 조회. `GET /v1/dispute-evidence?proposalId=` · `?offerId=`
  /// 실제 제기 당사자(actor)를 그대로 돌려줘, 클라이언트가 "내가 신청/피신청"을 구분할 수 있게 한다.
  func disputeEvidence(for query: DisputeEvidenceQuery) throws -> DisputeEvidence {
    let proposalID: Int64
    switch query {
    case let .proposal(id):
      proposalID = id
    case let .offer(id):
      guard let offer = offers.first(where: { $0.id == id }) else {
        throw RepositoryError.notFound
      }
      proposalID = offer.proposalID
    }
    guard let evidence = disputeEvidenceByProposalID[proposalID] else {
      throw RepositoryError.notFound
    }
    return evidence
  }

  private func recordDisputeEvidence(
    proposalID: Int64,
    offerID: Int64?,
    actorID: String,
    reasonQuestionID: Int64,
    detailReason: String?
  ) {
    disputeEvidenceByProposalID[proposalID] = DisputeEvidence(
      id: nextDisputeEvidenceID,
      proposalID: proposalID,
      offerID: offerID ?? 0,
      actorID: actorID,
      reasonQuestionID: reasonQuestionID,
      detailReason: detailReason,
      createdAt: Date()
    )
    nextDisputeEvidenceID += 1
  }

  // MARK: - Activity

  /// 내 proposal 활동. /v1/proposal/own 의 인메모리 흉내.
  func fetchMyProposals(
    userID: String,
    status: [ProposalStatus],
    page: Int,
    size: Int
  ) -> [MyProposal] {
    let mine = proposals.filter { ordererIDByProposalID[$0.id] == userID }
    let filtered = status.isEmpty ? mine : mine.filter { status.contains($0.status) }
    return paginate(filtered, page: page, size: size).map { proposal in
      MyProposal(
        id: proposal.id,
        title: proposal.title,
        content: proposal.content,
        deadline: proposal.deadline,
        errandFee: proposal.errandFee,
        status: proposal.status
      )
    }
  }

  /// 내 offer 활동. /v1/offer/own 의 인메모리 흉내.
  func fetchMyOffers(
    userID: String,
    status: [OfferStatus],
    page: Int,
    size: Int
  ) -> [MyOffer] {
    let mine = offers.filter { $0.runnerID == userID }
    let filtered = status.isEmpty ? mine : mine.filter { status.contains($0.status) }
    return paginate(filtered, page: page, size: size).map { offer in
      MyOffer(
        id: offer.id,
        proposalID: offer.proposalID,
        runnerID: offer.runnerID,
        status: offer.status,
        createdAt: offer.createdAt
      )
    }
  }

  private func paginate<T>(_ items: [T], page: Int, size: Int) -> [T] {
    let start = page * size
    guard start < items.count else {
      return []
    }
    return Array(items[start ..< min(start + size, items.count)])
  }

  // MARK: - Private cascade helpers

  private func canEditOrCancel(_ status: ProposalStatus) -> Bool {
    status == .holding || status == .posted || status == .offered
  }

  private func rejectActiveOffers(forProposalID proposalID: Int64) {
    for index in offers.indices where offers[index].proposalID == proposalID {
      let offer = offers[index]
      guard offer.status == .waiting || offer.status == .accepted else {
        continue
      }
      offers[index] = with(offer, status: .rejected)
      updateChatRoom(offerID: offer.id, status: .closed, reason: .proposalCancelled, systemMessage: DummyChatSystemText.notMatched)
    }
  }

  private func promoteToOfferedIfNeeded(proposalID: Int64) {
    guard let index = proposals.firstIndex(where: { $0.id == proposalID }) else {
      return
    }
    let proposal = proposals[index]
    guard proposal.status == .posted else {
      return
    }
    proposals[index] = with(proposal, status: .offered)
  }

  private func acceptOfferAndRejectOthers(acceptedOfferID: Int64, proposalID: Int64) -> Int {
    var rejectedCount = 0
    for index in offers.indices where offers[index].proposalID == proposalID {
      let offer = offers[index]
      if offer.id == acceptedOfferID {
        offers[index] = with(offer, status: .accepted)
        // 매칭 확정은 별도 안내 없이 상태만 진행중으로 바뀐다.
        updateChatRoom(offerID: offer.id, status: .active, reason: nil, systemMessage: nil)
      } else if offer.status == .waiting {
        offers[index] = with(offer, status: .rejected)
        updateChatRoom(offerID: offer.id, status: .closed, reason: .notSelected, systemMessage: DummyChatSystemText.notMatched)
        rejectedCount += 1
      }
    }
    return rejectedCount
  }

  private func with(_ proposal: Proposal, status: ProposalStatus) -> Proposal {
    Proposal(
      id: proposal.id,
      title: proposal.title,
      content: proposal.content,
      deadline: proposal.deadline,
      errandFee: proposal.errandFee,
      status: status
    )
  }

  private func with(_ offer: Offer, status: OfferStatus) -> Offer {
    Offer(
      id: offer.id,
      proposalID: offer.proposalID,
      runnerID: offer.runnerID,
      runnerName: offer.runnerName,
      runnerLevel: offer.runnerLevel,
      status: status,
      createdAt: offer.createdAt,
      chatRoomID: offer.chatRoomID
    )
  }

  /// 응답용 지원. 서버처럼 그 지원의 대화방 ID 를 채운다 (대화방은 지원할 때 만들어진다).
  private func withChatRoom(_ offer: Offer) -> Offer {
    Offer(
      id: offer.id,
      proposalID: offer.proposalID,
      runnerID: offer.runnerID,
      runnerName: offer.runnerName,
      runnerLevel: offer.runnerLevel,
      status: offer.status,
      createdAt: offer.createdAt,
      chatRoomID: chatRoomID(offerID: offer.id)
    )
  }
}

// MARK: - Chat

/// 대화방·메시지. 저장 프로퍼티(`chatRoomByID` · `nextChatRoomID` · `nextChatMessageID`)는 actor 본문에 있고,
/// 같은 파일의 extension 이라 private 멤버를 그대로 공유한다. (actor 본문 길이 제한으로 분리)
/// 서버 규칙(kkobungdan-be chat-requirements.md)을 따른다: 조회는 읽음이 아니고(010), 안읽음은 읽음 위치 뒤의
/// 상대 · 시스템 메시지(011), 같은 전송 ID 는 한 번만 저장한다.
extension DummyBackendStore {
  /// 내가 참여한 대화방 목록 한 페이지. 서버처럼 고정한 방 먼저, 각각 마지막 채팅이 최신인 방부터, `ChatAPIConstants.roomPageSize` 개씩.
  /// 대화방은 지원(offer) 1건당 1개 — 내가 지원자이거나, 내 요청에 들어온 지원이면 내 대화방이다.
  /// 지원 시 생성되고 삭제되지 않는다. 커서는 다음 페이지의 시작 위치다.
  func fetchChatRooms(cursor: String?) -> ChatRoomPage {
    let all = allChatRooms()
    let start = cursor.flatMap(Int.init) ?? 0
    let end = min(start + ChatAPIConstants.roomPageSize, all.count)
    guard start < end else {
      return ChatRoomPage(rooms: [], nextCursor: nil)
    }
    return ChatRoomPage(rooms: Array(all[start ..< end]), nextCursor: end < all.count ? "\(end)" : nil)
  }

  /// 특정 요청의 내 대화방(관련 대화). 상태와 무관하게 전부, 목록 순서 그대로 내려준다(숨기거나 다시 정렬하지 않는다).
  func fetchChatRooms(proposalID: Int64) -> [ChatRoom] {
    allChatRooms().filter { $0.proposalID == proposalID }
  }

  /// 내 모든 대화방을 지금까지의 메시지로 읽음 처리하고 남은 안읽음 합계를 돌려준다 (CHAT-REQ-012).
  func markAllChatRoomsAsRead() -> Int {
    let me = DummySession.currentUserID
    for room in chatRoomByID.values where (try? chatParticipant(roomID: room.id)) != nil {
      chatRoomByID[room.id]?.lastReadSeqByUserID[me] = room.lastSeq
    }
    return fetchChatUnreadCount()
  }

  /// 내 전체 안읽음 합계 (종료 · 차단된 방 포함).
  func fetchChatUnreadCount() -> Int {
    allChatRooms().reduce(0) { $0 + $1.unreadCount }
  }

  /// 대화방 상세. 내가 참여한 대화방(내가 지원자이거나 내 요청에 들어온 지원)만 조회할 수 있다.
  func fetchChatRoom(roomID: Int64) throws -> ChatRoomDetail {
    let participant = try chatParticipant(roomID: roomID)
    return ChatRoomDetail(
      id: roomID,
      proposalID: participant.proposal.id,
      offerID: participant.offer.id,
      proposalTitle: participant.proposal.title,
      myRole: participant.myRole,
      partnerID: participant.counterpartID,
      partnerName: DummySession.displayName(for: participant.counterpartID),
      status: participant.room.status,
      proposalStatus: participant.proposal.status,
      offerStatus: participant.offer.status,
      myLastReadSeq: participant.room.lastReadSeqByUserID[DummySession.currentUserID] ?? 0,
      partnerLastReadSeq: participant.room.lastReadSeqByUserID[participant.counterpartID] ?? 0,
      // 더미는 실시간 연결이 없어 version 을 쓰지 않는다
      version: 0,
      isPinned: participant.room.pinnedUserIDs.contains(DummySession.currentUserID),
      isMuted: participant.room.mutedUserIDs.contains(DummySession.currentUserID),
      blockStatus: blockStatus(with: participant.counterpartID),
      errandFee: participant.proposal.errandFee,
      deadline: participant.proposal.deadline
    )
  }

  /// 메시지(오래된 순). 최근 · 이전은 `ChatAPIConstants.messagePageSize` 개, 새 메시지는 `afterPageSize` 개까지.
  func fetchChatMessages(roomID: Int64, query: ChatMessageQuery) throws -> ChatMessagePage {
    let participant = try chatParticipant(roomID: roomID)
    let all = participant.room.messages.map { chatMessage($0) }
    let pageSize = ChatAPIConstants.messagePageSize
    switch query {
    case .latest:
      return ChatMessagePage(messages: Array(all.suffix(pageSize)), hasPrevious: all.count > pageSize)
    case let .before(seq):
      let earlier = all.filter { $0.seq < seq }
      return ChatMessagePage(messages: Array(earlier.suffix(pageSize)), hasPrevious: earlier.count > pageSize)
    case let .after(seq):
      let later = all.filter { $0.seq > seq }
      return ChatMessagePage(
        messages: Array(later.prefix(ChatAPIConstants.afterPageSize)),
        hasPrevious: all.first.map { $0.seq <= seq } ?? false
      )
    }
  }

  /// 이 seq 까지 읽음 처리. 읽음 위치는 뒤로만 가고, 앞선 seq 는 성공으로 두고 무시한다. 없는 seq 는 거부한다.
  func markChatRead(roomID: Int64, seq: Int64) throws {
    let participant = try chatParticipant(roomID: roomID)
    guard participant.room.messages.contains(where: { $0.seq == seq }) else {
      throw RepositoryError.server(code: .chatReadSeqInvalid, message: "채팅방에 없는 채팅입니다.")
    }
    let me = DummySession.currentUserID
    let current = participant.room.lastReadSeqByUserID[me] ?? 0
    chatRoomByID[roomID]?.lastReadSeqByUserID[me] = max(current, seq)
  }

  /// 메시지 전송. 서버처럼 ACTIVE 이고 어느 쪽도 차단하지 않은 대화방에만 보낼 수 있다.
  func sendChatMessage(roomID: Int64, clientMessageID: String, text: String) throws -> ChatMessage {
    let participant = try chatParticipant(roomID: roomID)
    guard participant.room.status == .active, blockStatus(with: participant.counterpartID) == .none else {
      throw RepositoryError.server(code: .chatRoomNotSendable, message: "채팅을 보낼 수 없는 채팅방입니다.")
    }
    let me = DummySession.currentUserID
    // 같은 전송 ID 로 다시 오면 처음 저장한 메시지를 돌려준다. 내용이나 대화방이 다르면 거부한다 (openapi 409).
    let saved = chatRoomByID.values.lazy
      .flatMap { room in room.messages.map { (roomID: room.id, message: $0) } }
      .first { $0.message.clientMessageID == clientMessageID && $0.message.senderID == me }
    if let (savedRoomID, saved) = saved {
      guard savedRoomID == roomID, saved.text == text else {
        throw RepositoryError.server(code: .chatMessageIDConflict, message: "이미 다른 내용으로 보낸 채팅입니다.")
      }
      return chatMessage(saved)
    }
    let message = appendChatMessage(roomID: roomID, senderID: me, text: text, clientMessageID: clientMessageID)
    // 전송하면 그 채팅까지 읽음 처리된다 (CHAT-REQ-010)
    chatRoomByID[roomID]?.lastReadSeqByUserID[me] = message.seq
    return chatMessage(message)
  }

  /// 상단 고정 · 해제. 나에게만 적용된다.
  func setChatRoomPinned(roomID: Int64, isPinned: Bool) throws {
    _ = try chatParticipant(roomID: roomID)
    let me = DummySession.currentUserID
    if isPinned {
      chatRoomByID[roomID]?.pinnedUserIDs.insert(me)
    } else {
      chatRoomByID[roomID]?.pinnedUserIDs.remove(me)
    }
  }

  /// 알림 끄기 · 켜기. 나에게만 적용되고 안읽음 수는 그대로 센다.
  func setChatRoomMuted(roomID: Int64, isMuted: Bool) throws {
    _ = try chatParticipant(roomID: roomID)
    let me = DummySession.currentUserID
    if isMuted {
      chatRoomByID[roomID]?.mutedUserIDs.insert(me)
    } else {
      chatRoomByID[roomID]?.mutedUserIDs.remove(me)
    }
  }

  /// 사용자 차단. 이미 차단했어도 성공한다. 대화방 · 요청 · 지원은 숨기지 않는다.
  func blockUser(userID: String) {
    blockedUserIDsByUserID[DummySession.currentUserID, default: []].insert(userID)
  }

  /// 내가 한 차단 해제. 상대가 나를 차단했다면 그 차단은 그대로다.
  func unblockUser(userID: String) {
    blockedUserIDsByUserID[DummySession.currentUserID]?.remove(userID)
  }

  /// 내 기준 차단 상태. 둘 다 차단했으면 내가 해제할 수 있는 `blockedByMe`.
  private func blockStatus(with counterpartID: String) -> BlockStatus {
    let me = DummySession.currentUserID
    if blockedUserIDsByUserID[me]?.contains(counterpartID) == true {
      return .blockedByMe
    }
    if blockedUserIDsByUserID[counterpartID]?.contains(me) == true {
      return .blockedByPartner
    }
    return .none
  }

  private struct ChatParticipant {
    let room: DummyChatRoom
    let offer: Offer
    let proposal: Proposal
    let myRole: ChatRole
    let counterpartID: String
  }

  /// 내 대화방 전체 (페이지 전). 고정한 방 먼저, 각각 마지막 채팅 최신순.
  private func allChatRooms() -> [ChatRoom] {
    let me = DummySession.currentUserID
    return chatRoomByID.values.compactMap { room -> ChatRoom? in
      guard let participant = try? chatParticipant(roomID: room.id) else {
        return nil
      }
      return ChatRoom(
        id: room.id,
        proposalID: participant.proposal.id,
        offerID: participant.offer.id,
        proposalTitle: participant.proposal.title,
        myRole: participant.myRole,
        partnerName: DummySession.displayName(for: participant.counterpartID),
        lastMessage: room.lastMessage,
        lastMessageAt: room.lastMessageAt,
        unreadCount: room.unreadCount(for: me),
        status: room.status,
        proposalStatus: participant.proposal.status,
        offerStatus: participant.offer.status,
        isPinned: room.pinnedUserIDs.contains(me),
        isMuted: room.mutedUserIDs.contains(me)
      )
    }
    .sorted { lhs, rhs in
      if lhs.isPinned != rhs.isPinned {
        return lhs.isPinned
      }
      let lhsAt = lhs.lastMessageAt ?? .distantPast
      let rhsAt = rhs.lastMessageAt ?? .distantPast
      return lhsAt != rhsAt ? lhsAt > rhsAt : lhs.id > rhs.id
    }
  }

  private func chatParticipant(roomID: Int64) throws -> ChatParticipant {
    guard let room = chatRoomByID[roomID],
          let offer = offers.first(where: { $0.id == room.offerID }),
          let proposal = proposals.first(where: { $0.id == offer.proposalID })
    else {
      throw RepositoryError.notFound
    }
    let me = DummySession.currentUserID
    let ordererID = ordererIDByProposalID[proposal.id] ?? ""
    if offer.runnerID == me {
      return ChatParticipant(room: room, offer: offer, proposal: proposal, myRole: .runner, counterpartID: ordererID)
    }
    if ordererID == me {
      return ChatParticipant(room: room, offer: offer, proposal: proposal, myRole: .orderer, counterpartID: offer.runnerID)
    }
    throw RepositoryError.notFound
  }

  private func chatMessage(_ message: DummyChatMessage) -> ChatMessage {
    let sender: ChatMessageSender
    if let senderID = message.senderID {
      sender = senderID == DummySession.currentUserID ? .me : .counterpart
    } else {
      sender = .system
    }
    return ChatMessage(id: message.id, seq: message.seq, sender: sender, text: message.text, sentAt: message.sentAt)
  }

  /// 대화방에 메시지를 붙인다. seq 는 대화방마다 1부터, id 는 전체에서 증가한다.
  @discardableResult
  private func appendChatMessage(
    roomID: Int64,
    senderID: String?,
    text: String,
    clientMessageID: String?
  ) -> DummyChatMessage {
    let seq = (chatRoomByID[roomID]?.lastSeq ?? 0) + 1
    let message = DummyChatMessage(
      id: nextChatMessageID, seq: seq, clientMessageID: clientMessageID, senderID: senderID, text: text, sentAt: Date()
    )
    nextChatMessageID += 1
    chatRoomByID[roomID]?.messages.append(message)
    return message
  }

  /// 대화방 ID 는 지원 ID 와 따로 발급한다 (서버처럼).
  private func issueChatRoomID() -> Int64 {
    defer { nextChatRoomID += 1 }
    return nextChatRoomID
  }

  private func chatRoomID(offerID: Int64) -> Int64? {
    chatRoomByID.values.first { $0.offerID == offerID }?.id
  }

  /// 상태 전이에 맞춰 대화방 상태를 바꾸고, 안내가 있으면 시스템 메시지로 남긴다.
  /// 대화방이 없으면 새로 만든다(지원 시 생성).
  private func updateChatRoom(
    offerID: Int64,
    status: ChatRoomStatus,
    reason: ChatRoomStatusReason?,
    systemMessage: String?
  ) {
    let roomID = chatRoomID(offerID: offerID) ?? issueChatRoomID()
    var room = chatRoomByID[roomID] ?? DummyChatRoom(
      id: roomID, offerID: offerID, status: status, statusReason: reason, messages: [], lastReadSeqByUserID: [:]
    )
    room.status = status
    room.statusReason = reason
    chatRoomByID[roomID] = room
    if let systemMessage {
      appendChatMessage(roomID: roomID, senderID: nil, text: systemMessage, clientMessageID: nil)
    }
  }
}
