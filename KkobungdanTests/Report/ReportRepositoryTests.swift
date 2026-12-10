//
//  ReportRepositoryTests.swift
//  KkobungdanTests
//
//  대화 신고 API 경로 · 본문을 고정한다.
//   - 사유: GET /v1/chat-report-reasons (게시글 신고 사유와 같은 스키마, displayOrder 순)
//   - 제출: POST /v1/chat-room/{room_id}/reports { reasonQuestionId, detailReason }
//

@testable import Kkobungdan
import XCTest

final class ReportRepositoryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeRepository() -> ReportRepository {
        ReportRepository(client: StubURLProtocol.makeClient())
    }

    func test_대화_신고_사유는_GET_chat_report_reasons_를_표시_순서로_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: """
        [{"id": 2, "questionText": "기타", "displayOrder": 2, "requiresDetail": true},
         {"id": 1, "questionText": "욕설이에요", "displayOrder": 1, "requiresDetail": false}]
        """)

        let reasons = try await makeRepository().fetchChatReasons()

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/v1/chat-report-reasons")
        XCTAssertEqual(reasons.map(\.id), [1, 2])
        XCTAssertEqual(reasons.map(\.requiresDetail), [false, true])
    }

    func test_대화_신고는_POST_chat_room_reports_에_사유와_상세를_보낸다() async throws {
        StubURLProtocol.enqueueSuccess(data: """
        {"id": 9, "roomId": 25, "reasonQuestionId": 2, "reasonQuestionText": "기타",
         "detailReason": "상세", "status": "PENDING", "createdAt": "2026-06-12T18:00:00+09:00"}
        """)

        try await makeRepository().submitChatReport(roomID: 25, reasonQuestionID: 2, detailReason: "상세")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/chat-room/25/reports")
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(json["reasonQuestionId"] as? Int, 2)
        XCTAssertEqual(json["detailReason"] as? String, "상세")
    }

    func test_이미_신고한_대화방이면_DUPLICATE_CHAT_REPORT_로_올린다() async throws {
        StubURLProtocol.enqueue(409, """
        {"success": false, "error": {"code": "DUPLICATE_CHAT_REPORT", "message": "이미 신고한 채팅방입니다.", "details": null},
         "timestamp": "2026-06-12T18:00:00+09:00"}
        """)

        do {
            try await makeRepository().submitChatReport(roomID: 25, reasonQuestionID: 1, detailReason: nil)
            XCTFail("오류가 나야 한다")
        } catch {
            XCTAssertTrue(error.isServerError(.duplicateChatReport))
        }
    }
}
