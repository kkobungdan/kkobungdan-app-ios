//
//  BlockRepositoryTests.swift
//  KkobungdanTests
//
//  사용자 차단 API 경로를 고정한다.
//   - 차단: POST /v1/user/{user_id}/block (응답 BlockedUserResponse)
//   - 해제: DELETE /v1/user/{user_id}/block (204)
//

@testable import Kkobungdan
import XCTest

final class BlockRepositoryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeRepository() -> BlockRepository {
        BlockRepository(client: StubURLProtocol.makeClient())
    }

    func test_차단은_POST_user_id_block_을_부른다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"userId": "u-2", "name": "카야잼", "blockedAt": "2026-06-12T18:00:00+09:00"}"#
        )

        try await makeRepository().block(userID: "u-2")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/user/u-2/block")
    }

    func test_차단_해제는_DELETE_user_id_block_을_부른다() async throws {
        StubURLProtocol.enqueue(204, "")

        try await makeRepository().unblock(userID: "u-2")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "DELETE")
        XCTAssertEqual(request.url?.path, "/v1/user/u-2/block")
    }
}
