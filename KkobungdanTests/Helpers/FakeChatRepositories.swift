//
//  FakeChatRepositories.swift
//  KkobungdanTests
//
//  채팅 화면 VM 테스트용 가짜 저장소. 돌려줄 값을 정하고, 받은 호출을 기록한다.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

final class FakeChatRepository: ChatRepositoryProtocol, @unchecked Sendable {
    /// 커서별 목록 페이지. 없으면 `rooms` 를 한 페이지로 돌려준다.
    var rooms: [ChatRoom] = []
    var roomPages: [String: ChatRoomPage] = [:]
    var firstRoomPage: ChatRoomPage?
    private(set) var requestedCursors: [String?] = []
    /// 이 커서의 목록 요청은 `releaseHeldRoomPage()` 를 부를 때까지 응답하지 않는다 (겹침 테스트용).
    var holdCursor: String?
    private var heldRoomPage: CheckedContinuation<Void, Never>?

    var unreadTotal = 0
    /// nil 이 아니면 안읽음 수 조회가 이 오류로 실패한다.
    var unreadError: Error?
    var markAllResult = 0
    private(set) var markAllAsReadCount = 0

    var detail: ChatRoomDetail?
    private(set) var fetchDetailCount = 0

    /// `.latest` 응답
    var latestPage = ChatMessagePage(messages: [], hasPrevious: false)
    /// `.before(seq)` 응답
    var beforePages: [Int64: ChatMessagePage] = [:]
    /// `.after(seq)` 응답 (seq 와 무관하게 이 메시지들)
    var afterMessages: [ChatMessage] = []
    private(set) var queries: [ChatMessageQuery] = []
    private(set) var readSeqs: [Int64] = []
    /// 읽음 요청 결과 큐. 비었으면 성공.
    var readErrors: [Error] = []

    /// 전송 결과 큐. 비었으면 성공 (보낸 내용 · 다음 seq 로 응답).
    var sendErrors: [Error] = []
    /// 성공 응답에 쓸 메시지 (id · seq 지정용). nil 이면 자동.
    var sendResponse: ChatMessage?
    private(set) var sentClientMessageIDs: [String] = []

    func releaseHeldRoomPage() {
        heldRoomPage?.resume()
        heldRoomPage = nil
    }

    func fetchChatRooms(cursor: String?) async throws -> ChatRoomPage {
        requestedCursors.append(cursor)
        if let holdCursor, cursor == holdCursor {
            await withCheckedContinuation { heldRoomPage = $0 }
        }
        if let cursor {
            return roomPages[cursor] ?? ChatRoomPage(rooms: [], nextCursor: nil)
        }
        return firstRoomPage ?? ChatRoomPage(rooms: rooms, nextCursor: nil)
    }

    func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom] {
        rooms.filter { $0.proposalID == proposalID }
    }

    func markAllAsRead() async throws -> Int {
        markAllAsReadCount += 1
        return markAllResult
    }

    func fetchUnreadCount() async throws -> Int {
        if let unreadError {
            throw unreadError
        }
        return unreadTotal
    }

    func fetchChatRoom(roomID _: Int64) async throws -> ChatRoomDetail {
        fetchDetailCount += 1
        guard let detail else { throw RepositoryError.notFound }
        return detail
    }

    func fetchMessages(roomID _: Int64, query: ChatMessageQuery) async throws -> ChatMessagePage {
        queries.append(query)
        switch query {
        case .latest: return latestPage
        case let .before(seq): return beforePages[seq] ?? ChatMessagePage(messages: [], hasPrevious: false)
        case .after: return ChatMessagePage(messages: afterMessages, hasPrevious: true)
        }
    }

    func markRead(roomID _: Int64, seq: Int64) async throws {
        readSeqs.append(seq)
        if !readErrors.isEmpty {
            throw readErrors.removeFirst()
        }
    }

    func sendMessage(roomID _: Int64, clientMessageID: String, text: String) async throws -> ChatMessage {
        sentClientMessageIDs.append(clientMessageID)
        if !sendErrors.isEmpty {
            throw sendErrors.removeFirst()
        }
        if let sendResponse {
            return sendResponse
        }
        let seq = Int64(1000 + sentClientMessageIDs.count)
        return ChatMessage(id: seq, seq: seq, sender: .me, text: text, sentAt: Date())
    }
}

final class FakeOfferRepository: OfferRepositoryProtocol, @unchecked Sendable {
    private(set) var cancelledOfferIDs: [Int64] = []
    private(set) var acceptedOfferIDs: [Int64] = []
    private(set) var completedOfferIDs: [Int64] = []

    func createOffer(proposalID _: Int64, message _: String) async throws -> Offer { Offer.dummy }
    func fetchOffersByProposal(proposalID _: Int64, status _: [OfferStatus]) async throws -> [Offer] { [] }
    func fetchOfferDetail(offerID _: Int64) async throws -> OfferDetail { throw RepositoryError.notFound }

    func cancelOffer(offerID: Int64) async throws { cancelledOfferIDs.append(offerID) }

    func acceptOffer(offerID: Int64) async throws -> OfferAcceptResult {
        acceptedOfferIDs.append(offerID)
        return OfferAcceptResult(
            proposalID: 1, offerID: offerID, proposalStatus: .matched, acceptedOfferStatus: .accepted,
            rejectedOfferCount: 0, ordererID: "o", runnerID: "r", acceptedAt: Date()
        )
    }

    func completeDelivery(offerID: Int64) async throws -> Offer {
        completedOfferIDs.append(offerID)
        return Offer.dummy
    }

    func raiseDispute(offerID _: Int64, reasonQuestionID _: Int64, detailReason _: String?) async throws -> Offer {
        Offer.dummy
    }
}

final class FakeProposalRepository: ProposalRepositoryProtocol, @unchecked Sendable {
    /// `fetchProposal(id:)` 결과. nil 이면 실패한다.
    var detail: ProposalDetail?
    private(set) var fetchedProposalIDs: [Int64] = []
    private(set) var confirmedProposalIDs: [Int64] = []

    func fetchProposals(status _: [ProposalStatus], page _: Int, size _: Int) async throws -> [Proposal] { [] }

    func fetchProposal(id: Int64) async throws -> ProposalDetail {
        fetchedProposalIDs.append(id)
        guard let detail else { throw RepositoryError.notFound }
        return detail
    }

    func createProposal(title _: String, content _: String, deadline _: String, errandFee _: Int) async throws -> Proposal {
        Proposal.dummy
    }

    func updateProposal(
        id _: Int64, title _: String, content _: String, deadline _: String, errandFee _: String
    ) async throws -> Proposal {
        Proposal.dummy
    }

    func cancelProposal(id _: Int64) async throws -> Proposal { Proposal.dummy }

    func confirmReceived(proposalID: Int64) async throws -> ProposalDetail {
        confirmedProposalIDs.append(proposalID)
        return try await fetchProposal(id: proposalID)
    }

    func raiseDispute(proposalID _: Int64, reasonQuestionID _: Int64, detailReason _: String?) async throws -> ProposalDetail {
        throw RepositoryError.notFound
    }
}
