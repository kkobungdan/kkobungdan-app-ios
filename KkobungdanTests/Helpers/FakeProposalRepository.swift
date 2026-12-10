//
//  FakeProposalRepository.swift
//  KkobungdanTests
//
//  채팅방 VM 테스트용 가짜 요청 저장소. 요약(수행비 · 마감) 조회 결과를 정하고, 수령 확인에 받은 요청 ID 를 기록한다.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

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
