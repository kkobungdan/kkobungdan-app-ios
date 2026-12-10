//
//  DummyBackendStoreChatTests.swift
//  KkobungdanTests
//
//  더미 서버의 대화방이 실제 서버(kkobungdan-be chat-requirements.md CHAT-REQ-007 · 008)처럼 움직이는지 고정한다.
//   - 대화방 ID 는 지원 ID 와 따로 발급된다
//   - 상태: 지원 ACTIVE · 매칭 ACTIVE 유지 · 미선정/지원 취소/양측 완료 CLOSED · 분쟁 INACTIVE
//   - 대화방은 숨기지 않고, 관련 대화도 목록 순서를 다시 정렬하지 않는다
//   - 읽음 · 안읽음 · 전송 멱등 · seq · 페이지 크기 (CHAT-REQ-010 · 011 · 014)
//  시드: 요청 3 (내 요청, OFFERED) 에 대기 지원 20 · 21. 내가 행님이다.
//

@testable import Kkobungdan
import XCTest

final class DummyBackendStoreChatTests: XCTestCase {
    private func room(_ store: DummyBackendStore, offerID: Int64) async throws -> ChatRoom {
        let rooms = await store.fetchChatRooms(cursor: nil).rooms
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

    func test_지원_목록과_지원_등록_응답은_그_지원의_대화방_ID를_준다() async throws {
        let store = DummyBackendStore()
        let created = try await store.createOffer(proposalID: 3, runnerID: "user-new", message: "")

        let offers = await store.fetchOffersByProposal(proposalID: 3, status: [])

        XCTAssertFalse(offers.isEmpty)
        for offer in offers {
            let room = try await room(store, offerID: offer.id)
            XCTAssertEqual(offer.chatRoomID, room.id, "지원 \(offer.id)")
        }
        let createdRoom = try await room(store, offerID: created.id)
        XCTAssertEqual(created.chatRoomID, createdRoom.id)
    }

    func test_임무_수행_완료와_분쟁_응답도_그_지원의_대화방_ID를_준다() async throws {
        let store = DummyBackendStore()
        let roomID = try await room(store, offerID: 20).id
        _ = try await store.acceptOffer(offerID: 20)

        let completed = try await store.completeDelivery(offerID: 20)
        let disputed = try await store.raiseOfferDispute(offerID: 20, reasonQuestionID: 1, detailReason: nil)

        XCTAssertEqual(completed.chatRoomID, roomID)
        XCTAssertEqual(disputed.chatRoomID, roomID)
    }

    func test_대화방_상세와_메시지는_대화방_ID로_조회한다() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)

        let detail = try await store.fetchChatRoom(roomID: room.id)
        let messages = try await store.fetchChatMessages(roomID: room.id, query: .latest).messages

        XCTAssertEqual(detail.offerID, 20)
        XCTAssertFalse(messages.isEmpty)
        let proposal = try await store.fetchProposal(id: detail.proposalID)
        XCTAssertEqual(detail.errandFee, proposal.errandFee)
        XCTAssertEqual(detail.deadline, proposal.deadline)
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

        let all = await store.fetchChatRooms(cursor: nil).rooms.filter { $0.proposalID == 3 }.map(\.offerID)
        let related = await store.fetchChatRooms(proposalID: 3).map(\.offerID)

        XCTAssertEqual(Array(related.prefix(2)), [21, 20])
        XCTAssertEqual(related, all)
    }

    // MARK: - 고정 · 알림 끄기 · 차단

    func test_고정한_대화방이_목록_앞에_오고_해제하면_원래_순서로_돌아간다() async throws {
        let store = DummyBackendStore()
        let before = await store.fetchChatRooms(cursor: nil).rooms.map(\.id)
        let last = try XCTUnwrap(before.last)

        try await store.setChatRoomPinned(roomID: last, isPinned: true)
        let pinned = await store.fetchChatRooms(cursor: nil).rooms
        XCTAssertEqual(pinned.first?.id, last)
        XCTAssertEqual(pinned.first?.isPinned, true)
        let detail = try await store.fetchChatRoom(roomID: last)
        XCTAssertTrue(detail.isPinned)

        try await store.setChatRoomPinned(roomID: last, isPinned: false)
        let after = await store.fetchChatRooms(cursor: nil).rooms.map(\.id)
        XCTAssertEqual(after, before)
    }

    func test_알림을_꺼도_안읽음_수는_그대로_센다() async throws {
        let store = DummyBackendStore()
        let target = try await room(store, offerID: 20)
        let unreadBefore = await store.fetchChatUnreadCount()

        try await store.setChatRoomMuted(roomID: target.id, isMuted: true)

        let muted = try await room(store, offerID: 20)
        XCTAssertTrue(muted.isMuted)
        XCTAssertEqual(muted.unreadCount, target.unreadCount)
        let unreadAfter = await store.fetchChatUnreadCount()
        XCTAssertEqual(unreadAfter, unreadBefore)
        let detail = try await store.fetchChatRoom(roomID: target.id)
        XCTAssertTrue(detail.isMuted)
    }

    func test_차단하면_내_기준_BLOCKED_BY_ME_이고_메시지를_보낼_수_없다() async throws {
        let store = DummyBackendStore()
        let target = try await room(store, offerID: 20)
        let partnerID = try await store.fetchChatRoom(roomID: target.id).partnerID

        await store.blockUser(userID: partnerID)

        let blocked = try await store.fetchChatRoom(roomID: target.id)
        XCTAssertEqual(blocked.blockStatus, .blockedByMe)
        XCTAssertEqual(blocked.status, .active, "차단해도 대화방 상태는 그대로")
        do {
            _ = try await store.sendChatMessage(roomID: target.id, clientMessageID: "c-block", text: "안녕")
            XCTFail("차단하면 보낼 수 없어야 합니다.")
        } catch {
            XCTAssertTrue(error.isServerError(.chatRoomNotSendable))
        }
        let rooms = await store.fetchChatRooms(cursor: nil).rooms
        XCTAssertTrue(rooms.contains { $0.id == target.id }, "차단해도 목록에서 숨기지 않는다")

        await store.unblockUser(userID: partnerID)
        let unblocked = try await store.fetchChatRoom(roomID: target.id)
        XCTAssertEqual(unblocked.blockStatus, .none)
        _ = try await store.sendChatMessage(roomID: target.id, clientMessageID: "c-unblock", text: "다시 안녕")
    }

    // MARK: - 읽음 · 안읽음

    func test_메시지_조회만으로는_읽음_처리하지_않는다() async throws {
        let store = DummyBackendStore()
        let before = try await room(store, offerID: 20)
        XCTAssertGreaterThan(before.unreadCount, 0)

        _ = try await store.fetchChatMessages(roomID: before.id, query: .latest)

        let after = try await room(store, offerID: 20)
        XCTAssertEqual(after.unreadCount, before.unreadCount)
    }

    func test_읽음_위치는_뒤로만_가고_없는_seq_는_CHAT_READ_SEQ_INVALID() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)
        let latest = try await store.fetchChatMessages(roomID: room.id, query: .latest)
        let lastSeq = try XCTUnwrap(latest.messages.last?.seq)

        try await store.markChatRead(roomID: room.id, seq: lastSeq)
        try await store.markChatRead(roomID: room.id, seq: 1)

        let read = try await self.room(store, offerID: 20)
        XCTAssertEqual(read.unreadCount, 0, "앞선 seq 요청은 성공하지만 읽음 위치를 되돌리지 않는다")
        do {
            try await store.markChatRead(roomID: room.id, seq: lastSeq + 100)
            XCTFail("없는 seq 는 거부해야 합니다.")
        } catch {
            XCTAssertTrue(error.isServerError(.chatReadSeqInvalid), "\(error)")
        }
    }

    func test_안읽음_수는_읽음_위치_뒤의_상대_메시지와_시스템_메시지다() async throws {
        let store = DummyBackendStore()
        let totalBefore = await store.fetchChatUnreadCount()

        // 다른 꼬붕이 내 요청에 지원 — 시스템 안내 1 + 첫 인사 1
        let offer = try await store.createOffer(proposalID: 3, runnerID: "user-new", message: "안녕하세요!")

        let room = try await room(store, offerID: offer.id)
        XCTAssertEqual(room.unreadCount, 2)
        let totalAfter = await store.fetchChatUnreadCount()
        XCTAssertEqual(totalAfter, totalBefore + 2)
    }

    func test_전체_읽음은_모든_대화방을_읽고_남은_합계를_돌려준다() async {
        let store = DummyBackendStore()

        let total = await store.markAllChatRoomsAsRead()

        XCTAssertEqual(total, 0)
        let unread = await store.fetchChatUnreadCount()
        XCTAssertEqual(unread, 0)
    }

    // MARK: - 전송

    func test_같은_전송_ID_는_한_번만_저장된다() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)

        let first = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-1", text: "안녕")
        let second = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-1", text: "안녕")

        XCTAssertEqual(first, second)
        let messages = try await store.fetchChatMessages(roomID: room.id, query: .latest).messages
        XCTAssertEqual(messages.filter { $0.id == first.id }.count, 1)
    }

    func test_같은_전송_ID_에_내용이_다르면_CHAT_MESSAGE_ID_CONFLICT() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)
        _ = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-1", text: "안녕")

        do {
            _ = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-1", text: "다른 내용")
            XCTFail("충돌해야 합니다.")
        } catch {
            XCTAssertTrue(error.isServerError(.chatMessageIDConflict), "\(error)")
        }
    }

    func test_같은_전송_ID_를_다른_대화방에_보내면_CHAT_MESSAGE_ID_CONFLICT() async throws {
        let store = DummyBackendStore()
        let first = try await room(store, offerID: 20)
        let second = try await room(store, offerID: 21)
        _ = try await store.sendChatMessage(roomID: first.id, clientMessageID: "c-1", text: "안녕")

        do {
            _ = try await store.sendChatMessage(roomID: second.id, clientMessageID: "c-1", text: "안녕")
            XCTFail("충돌해야 합니다.")
        } catch {
            XCTAssertTrue(error.isServerError(.chatMessageIDConflict), "\(error)")
        }
    }

    // MARK: - seq · 페이지

    func test_메시지_seq_는_대화방마다_1부터_증가한다() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)

        let seqs = try await store.fetchChatMessages(roomID: room.id, query: .latest).messages.map(\.seq)

        XCTAssertEqual(seqs, Array(1 ... Int64(seqs.count)))
    }

    func test_최근_메시지는_한_페이지만_주고_이전_메시지는_beforeSeq_로_이어진다() async throws {
        let store = DummyBackendStore()
        let room = try await room(store, offerID: 20)
        for index in 0 ..< ChatAPIConstants.messagePageSize {
            _ = try await store.sendChatMessage(roomID: room.id, clientMessageID: "c-\(index)", text: "메시지 \(index)")
        }

        let latest = try await store.fetchChatMessages(roomID: room.id, query: .latest)
        let firstSeq = try XCTUnwrap(latest.messages.first?.seq)
        let previous = try await store.fetchChatMessages(roomID: room.id, query: .before(seq: firstSeq))

        XCTAssertEqual(latest.messages.count, ChatAPIConstants.messagePageSize)
        XCTAssertTrue(latest.hasPrevious)
        XCTAssertEqual(previous.messages.map(\.seq), Array(1 ..< firstSeq))
        XCTAssertFalse(previous.hasPrevious)
    }

    func test_목록은_정한_크기로_나눠_cursor_로_이어진다() async throws {
        let store = DummyBackendStore()
        for index in 0 ..< ChatAPIConstants.roomPageSize {
            _ = try await store.createOffer(proposalID: 3, runnerID: "user-page-\(index)", message: "지원 \(index)")
        }

        let first = await store.fetchChatRooms(cursor: nil)
        let cursor = try XCTUnwrap(first.nextCursor)
        let second = await store.fetchChatRooms(cursor: cursor)

        XCTAssertEqual(first.rooms.count, ChatAPIConstants.roomPageSize)
        XCTAssertFalse(second.rooms.isEmpty)
        XCTAssertNil(second.nextCursor)
        XCTAssertTrue(Set(first.rooms.map(\.id)).isDisjoint(with: second.rooms.map(\.id)))
    }
}
