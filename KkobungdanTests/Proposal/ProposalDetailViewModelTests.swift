//
//  ProposalDetailViewModelTests.swift
//  KkobungdanTests
//
//  '지원하기' 를 눌렀을 때 정산 계좌 등록 화면을 거칠지 고정한다.
//  계좌가 이미 있으면 등록 화면을 건너뛰고, 없거나 확인하지 못하면 등록 화면으로 간다 (그 화면이 다시 확인한다).
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ProposalDetailViewModelTests: XCTestCase {
    private var settlement: FakeSettlementRepository!

    override func setUp() {
        super.setUp()
        settlement = FakeSettlementRepository()
    }

    private func makeViewModel() -> ProposalDetailViewModel {
        ProposalDetailViewModel(
            proposalID: 1,
            fetchDetailUseCase: FetchProposalDetailUseCase(repository: FakeProposalRepository()),
            fetchOffersByProposalUseCase: FetchOffersByProposalUseCase(repository: FakeOfferRepository()),
            fetchSettlementAccountUseCase: FetchSettlementAccountUseCase(settlementRepository: settlement)
        )
    }

    func test_정산_계좌가_있으면_계좌_등록_화면을_건너뛴다() async {
        settlement.account = SettlementAccount(
            bankName: "국민은행", maskedAccountNumber: "123-****-7890", accountHolder: "김꼬붕", updatedAt: Date()
        )

        let needsAccount = await makeViewModel().needsSettlementAccount()

        XCTAssertFalse(needsAccount)
    }

    func test_정산_계좌가_없으면_계좌_등록_화면으로_간다() async {
        let needsAccount = await makeViewModel().needsSettlementAccount()

        XCTAssertTrue(needsAccount)
    }

    func test_계좌_확인에_실패하면_계좌_등록_화면으로_간다() async {
        settlement.fetchError = RepositoryError.network

        let needsAccount = await makeViewModel().needsSettlementAccount()

        XCTAssertTrue(needsAccount)
    }
}
