//
//  DummyBackendStoreChatTests.swift
//  KkobungdanTests
//
//  더미 서버의 대화방이 실제 서버(kkobungdan-be chat-requirements.md CHAT-REQ-007 · 008)처럼 움직이는지 고정한다.
//   - 대화방 ID 는 지원 ID 와 따로 발급된다
//   - 상태: 지원 ACTIVE · 매칭 ACTIVE 유지 · 미선정/지원 취소/양측 완료 CLOSED · 분쟁 INACTIVE
//   - 대화방은 숨기지 않고, 관련 대화도 목록 순서를 다시 정렬하지 않는다
//  시드: 요청 3 (내 요청, OFFERED) 에 대기 지원 20 · 21.
//

@testable import Kkobungdan
import XCTest

final class DummyBackendStoreChatTests: XCTestCase {
    private func room(_ store: DummyBackendStore, offerID: Int64) async throws -> ChatRoom {
        let rooms = await store.fetchChatRooms()
        return try XCTUnwrap(rooms.first { $0.offerID == offerID }, "지원 \(offerID) 의 대화방이 없음")
    }

    func test_지원하면_지원_ID와_다른_ID로_ACTIVE_대화방이_생기고_첫_인사가_들어간다() async throws {
        let store = DummyBackendStore()

        let offer = try await store.createOffer(proposalID: 3, runnerID: "user-new", message: "안녕하세요!")

        let room = try await room(store, offerID: offer.id)
        XCTAssertNotEqual(room.id, offer.id)
        XCTAssertEqual(room.status, .active)
        XCTAssertEqual(room.lastMessage, "안녕하세요!")
    }

    func test_대화방_상세와_메시지는_대화방_ID로_조회한다() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)

        let detail = try await store.fetchChatRoom(roomID: room.id)
        let messages = try await store.fetchChatMessages(roomID: room.id)

        XCTAssertEqual(detail.offerID, 20)
        XCTAssertFalse(messages.isEmpty)
    }

    func test_매칭하면_선택된_방은_ACTIVE_미선정_방은_CLOSED_로_목록에_남는다() async throws {
        let store = DummyBackendStore()

        _ = try await store.acceptOffer(offerID: 20)

        let selected = try await room(store, offerID: 20)
        let notSelected = try await room(store, offerID: 21)
        XCTAssertEqual(selected.status, .active)
        XCTAssertEqual(selected.offerStatus, .accepted)
        XCTAssertEqual(notSelected.status, .closed)
        XCTAssertEqual(notSelected.offerStatus, .rejected)
    }

    func test_지원을_취소하면_대화방이_CLOSED_가_된다() async throws {
        let store = DummyBackendStore()

        try await store.cancelOffer(offerID: 21)

        let room = try await room(store, offerID: 21)
        XCTAssertEqual(room.status, .closed)
    }

    func test_한쪽만_완료하면_ACTIVE_양쪽_완료하면_CLOSED_가_된다() async throws {
        let store = DummyBackendStore()
        _ = try await store.acceptOffer(offerID: 20)

        _ = try await store.completeDelivery(offerID: 20)
        let afterRunner = try await room(store, offerID: 20)
        _ = try await store.confirmReceived(proposalID: 3)
        let afterBoth = try await room(store, offerID: 20)

        XCTAssertEqual(afterRunner.status, .active)
        XCTAssertEqual(afterBoth.status, .closed)
    }

    func test_분쟁이_접수되면_대화방이_INACTIVE_가_된다() async throws {
        let store = DummyBackendStore()
        _ = try await store.acceptOffer(offerID: 20)

        _ = try await store.raiseProposalDispute(proposalID: 3, reasonQuestionID: 1, detailReason: nil)

        let room = try await room(store, offerID: 20)
        XCTAssertEqual(room.status, .inactive)
    }

    func test_ACTIVE_가_아닌_대화방에는_메시지를_보낼_수_없다() async throws {
        let store = DummyBackendStore()
        try await store.cancelOffer(offerID: 21)
        let room = try await room(store, offerID: 21)

        do {
            _ = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-1", text: "안녕")
            XCTFail("보낼 수 없어야 합니다.")
        } catch {}
    }

    func test_관련_대화는_미션_방을_앞으로_올리지_않고_최신_채팅_순서_그대로다() async throws {
        let store = DummyBackendStore()
        // 매칭하면 미선정 방(21)에 안내가 새로 쌓여 가장 최신이 된다. 매칭된 방(20)을 앞으로 올리면 안 된다.
        _ = try await store.acceptOffer(offerID: 20)

        let all = await store.fetchChatRooms().filter { $0.proposalID == 3 }.map(\.offerID)
        let related = await store.fetchChatRooms(proposalID: 3).map(\.offerID)

        XCTAssertEqual(Array(related.prefix(2)), [21, 20])
        XCTAssertEqual(related, all)
    }
}
