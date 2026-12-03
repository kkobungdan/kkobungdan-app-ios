//
//  FakeOfferRepository.swift
//  KkobungdanTests
//
//  채팅방 VM 테스트용 가짜 지원 저장소. 지원 취소 · 매칭 · 꼬붕 완료에 받은 지원 ID 를 기록한다.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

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
