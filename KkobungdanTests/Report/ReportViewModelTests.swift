//
//  ReportViewModelTests.swift
//  KkobungdanTests
//
//  신고 화면 상태를 고정한다. 게시글 신고와 대화 신고는 같은 화면 · 같은 사유 규칙(reason-survey.md)을 쓰고
//  대상에 따라 사유 조회 · 제출 API 만 다르다.
//   - 대화 신고: 대화 신고 사유를 받고, 대화방 ID 로 제출한다
//   - requiresDetail 사유(기타)는 상세 사유가 있어야 제출할 수 있다. 공백 상세는 보내지 않는다
//   - 이미 신고했으면(409 DUPLICATE_CHAT_REPORT) 서버 문구를 보여 주고 화면에 머문다
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ReportViewModelTests: XCTestCase {
    private var repository: FakeReportRepository!

    override func setUp() {
        super.setUp()
        repository = FakeReportRepository()
        repository.proposalReasons = [ReportReason(id: 1, questionText: "스팸이에요", displayOrder: 1, requiresDetail: false)]
        repository.chatReasons = [
            ReportReason(id: 11, questionText: "욕설이에요", displayOrder: 1, requiresDetail: false),
            ReportReason(id: 12, questionText: "기타", displayOrder: 2, requiresDetail: true)
        ]
    }

    override func tearDown() {
        repository = nil
        super.tearDown()
    }

    private func makeViewModel(_ target: ReportTarget) -> ReportViewModel {
        ReportViewModel(
            target: target,
            fetchReasonsUseCase: FetchReportReasonsUseCase(repository: repository),
            fetchChatReasonsUseCase: FetchChatReportReasonsUseCase(repository: repository),
            submitProposalReportUseCase: SubmitProposalReportUseCase(repository: repository),
            submitChatReportUseCase: SubmitChatReportUseCase(repository: repository)
        )
    }

    func test_대화_신고는_대화_신고_사유를_받고_대화방_ID_로_제출한다() async throws {
        let viewModel = makeViewModel(.chatRoom(roomID: 25))
        await viewModel.load()
        XCTAssertEqual(viewModel.reasons.map(\.id), [11, 12])

        viewModel.select(try XCTUnwrap(viewModel.reasons.first))
        await viewModel.submit()

        XCTAssertEqual(repository.chatReports.map(\.roomID), [25])
        XCTAssertEqual(repository.chatReports.map(\.reasonQuestionID), [11])
        XCTAssertEqual(repository.chatReports.first?.detailReason, nil)
        XCTAssertTrue(repository.proposalReports.isEmpty)
        XCTAssertTrue(viewModel.didSubmit)
    }

    func test_게시글_신고는_게시글_신고_사유를_받고_요청_ID_로_제출한다() async throws {
        let viewModel = makeViewModel(.proposal(proposalID: 3))
        await viewModel.load()
        XCTAssertEqual(viewModel.reasons.map(\.id), [1])

        viewModel.select(try XCTUnwrap(viewModel.reasons.first))
        await viewModel.submit()

        XCTAssertEqual(repository.proposalReports.map(\.proposalID), [3])
        XCTAssertTrue(repository.chatReports.isEmpty)
    }

    func test_기타_사유는_상세를_적어야_제출할_수_있고_앞뒤_공백은_뺀다() async throws {
        let viewModel = makeViewModel(.chatRoom(roomID: 25))
        await viewModel.load()
        viewModel.select(try XCTUnwrap(viewModel.reasons.last))

        viewModel.detail = "   "
        XCTAssertFalse(viewModel.canSubmit)

        viewModel.detail = "  계속 욕해요  "
        XCTAssertTrue(viewModel.canSubmit)
        await viewModel.submit()

        XCTAssertEqual(repository.chatReports.first?.detailReason, "계속 욕해요")
    }

    func test_이미_신고한_대화방이면_서버_문구를_보여주고_화면에_머문다() async throws {
        repository.submitError = RepositoryError.server(code: .duplicateChatReport, message: "이미 신고한 채팅방입니다.")
        let viewModel = makeViewModel(.chatRoom(roomID: 25))
        await viewModel.load()
        viewModel.select(try XCTUnwrap(viewModel.reasons.first))

        await viewModel.submit()

        XCTAssertEqual(viewModel.errorMessage, "이미 신고한 채팅방입니다.")
        XCTAssertFalse(viewModel.didSubmit)
    }
}
