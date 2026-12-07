//
//  OfferRepositoryTests.swift
//  KkobungdanTests
//
//  실 API OfferRepository 가 지원 응답의 대화방 ID(chatRoomId)를 엔티티로 옮기는지 고정한다.
//  대화방 ID 는 지원 ID 와 다르고, 서버 스펙상 null 일 수 있다 (데이터 이상). (서버 스펙: KkobungdanTests/Contract/openapi.json)
//

@testable import Kkobungdan
import XCTest

final class OfferRepositoryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeRepository() -> OfferRepository {
        OfferRepository(client: StubURLProtocol.makeClient())
    }

    private func offerJSON(id: Int64, chatRoomID: String) -> String {
        """
        {"id": \(id), "proposalId": 10, "ordererId": "o-1", "ordererName": "행님", "ordererLevel": 1,
         "runnerId": "r-\(id)", "runnerName": "꼬붕\(id)", "runnerLevel": 2, "status": "WAITING",
         "acceptedAt": null, "runnerConfirmedAt": null, "ordererConfirmedAt": null,
         "disputedAt": null, "resolvedAt": null, "createdAt": "2026-06-12T17:00:00+09:00",
         "chatRoomId": \(chatRoomID)}
        """
    }

    func test_지원_목록은_지원마다_대화방_ID를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: "[\(offerJSON(id: 45, chatRoomID: "25"))]")

        let offers = try await makeRepository().fetchOffersByProposal(proposalID: 10, status: [])

        XCTAssertEqual(offers.map(\.id), [45])
        XCTAssertEqual(offers.first?.chatRoomID, 25)
    }

    func test_지원_목록의_대화방_ID가_null_이면_nil_이다() async throws {
        StubURLProtocol.enqueueSuccess(data: "[\(offerJSON(id: 45, chatRoomID: "null"))]")

        let offers = try await makeRepository().fetchOffersByProposal(proposalID: 10, status: [])

        XCTAssertEqual(offers.count, 1)
        XCTAssertNil(offers.first?.chatRoomID)
    }

    func test_지원_등록_응답도_대화방_ID를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: offerJSON(id: 46, chatRoomID: "26"))

        let offer = try await makeRepository().createOffer(proposalID: 10, message: "안녕하세요")

        XCTAssertEqual(offer.chatRoomID, 26)
    }
}
