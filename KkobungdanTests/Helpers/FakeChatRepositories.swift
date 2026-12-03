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
    var rooms: [ChatRoom] = []
    var detail: ChatRoomDetail?
    var messages: [ChatMessage] = []
    private(set) var sentClientMessageIDs: [String] = []
    private(set) var markAllAsReadCount = 0

    func fetchChatRooms() async throws -> [ChatRoom] { rooms }

    func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom] {
        rooms.filter { $0.proposalID == proposalID }
    }

    func markAllAsRead() async throws { markAllAsReadCount += 1 }

    func fetchChatRoom(roomID _: Int64) async throws -> ChatRoomDetail {
        guard let detail else { throw RepositoryError.notFound }
        return detail
    }

    func fetchMessages(roomID _: Int64) async throws -> [ChatMessage] { messages }

    func sendMessage(roomID _: Int64, clientMessageID: String, text: String) async throws -> ChatMessage {
        sentClientMessageIDs.append(clientMessageID)
        return ChatMessage(id: Int64(sentClientMessageIDs.count), sender: .me, text: text, sentAt: Date())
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
