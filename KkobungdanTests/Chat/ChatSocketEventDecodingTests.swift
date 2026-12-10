//
//  ChatSocketEventDecodingTests.swift
//  KkobungdanTests
//
//  채팅 WebSocket 이 보내는 JSON 텍스트를 도메인 이벤트로 바꾸는 규칙을 고정한다.
//  이벤트 필드 계약은 OpenAPI `ChatRealtimeEvent` 가 원본이고 `OpenAPIContractTests` 가 고정한다.
//  여기서는 type 분기 · 도메인 변환 규칙만 본다 — docs/API/chat-websocket.md
//   - type 4종: chat.message.created · chat.room.updated · chat.read.updated · chat.unread.updated
//   - ping · 모르는 type · 깨진 JSON 은 nil (연결은 유지한다)
//   - 메시지 보낸 사람 규칙은 REST 와 같다 (senderId == 내 userID → me)
//

@testable import Kkobungdan
import XCTest

final class ChatSocketEventDecodingTests: XCTestCase {
    private let myUserID = "me-1"

    private func decode(_ text: String) -> ChatEvent? {
        ChatSocketEventDecoder.decode(text, myUserID: myUserID)
    }

    func test_새_메시지_이벤트는_대화방_ID와_메시지로_바꾼다() {
        let event = decode("""
        {"type": "chat.message.created", "roomId": 25,
         "message": {"id": 301, "roomId": 25, "seq": 7, "type": "USER", "senderId": "u-2", "content": "안녕하세요",
                     "systemTitle": null, "systemEvent": null, "createdAt": "2026-06-12T18:00:00+09:00"}}
        """)

        XCTAssertEqual(
            event,
            .messageCreated(
                roomID: 25,
                message: ChatMessage(
                    id: 301, seq: 7, sender: .counterpart, text: "안녕하세요",
                    sentAt: Date(timeIntervalSince1970: 1_781_254_800)
                )
            )
        )
    }

    func test_내가_보낸_메시지와_시스템_메시지를_구분한다() {
        let mine = decode("""
        {"type": "chat.message.created", "roomId": 25,
         "message": {"id": 302, "roomId": 25, "seq": 8, "type": "USER", "senderId": "me-1", "content": "네",
                     "systemTitle": null, "systemEvent": null, "createdAt": "2026-06-12T18:00:00+09:00"}}
        """)
        let system = decode("""
        {"type": "chat.message.created", "roomId": 25,
         "message": {"id": 303, "roomId": 25, "seq": 9, "type": "SYSTEM", "senderId": null, "content": "매칭되었어요",
                     "systemTitle": "매칭", "systemEvent": "MATCHED", "createdAt": "2026-06-12T18:00:00+09:00"}}
        """)

        guard case let .messageCreated(_, mineMessage) = mine, case let .messageCreated(_, systemMessage) = system else {
            return XCTFail("메시지 이벤트가 아님: \(String(describing: mine)) \(String(describing: system))")
        }
        XCTAssertEqual(mineMessage.sender, .me)
        XCTAssertEqual(systemMessage.sender, .system)
    }

    func test_대화방_상태_이벤트는_상태와_version_을_바꾼다() {
        let event = decode("""
        {"type": "chat.room.updated", "roomId": 25, "status": "CLOSED", "statusReason": "NOT_SELECTED",
         "proposalStatus": "MATCHED", "offerStatus": "REJECTED", "blockStatus": "BLOCKED_BY_PARTNER", "version": 4}
        """)

        XCTAssertEqual(
            event,
            .roomUpdated(ChatRoomStateUpdate(
                roomID: 25, status: .closed, proposalStatus: .matched, offerStatus: .rejected,
                blockStatus: .blockedByPartner, version: 4
            ))
        )
    }

    func test_읽음_이벤트는_상대_읽음_위치와_version_을_바꾼다() {
        let event = decode(#"{"type": "chat.read.updated", "roomId": 25, "lastReadSeq": 7, "version": 5}"#)

        XCTAssertEqual(event, .readUpdated(roomID: 25, lastReadSeq: 7, version: 5))
    }

    func test_안읽음_이벤트는_방_안읽음과_전체_합계를_바꾼다() {
        let event = decode(#"{"type": "chat.unread.updated", "roomId": 25, "unreadCount": 2, "totalUnreadCount": 9}"#)

        XCTAssertEqual(event, .unreadUpdated(roomID: 25, unreadCount: 2, totalUnreadCount: 9))
    }

    func test_ping_모르는_type_깨진_JSON_은_무시한다() {
        XCTAssertNil(decode(#"{"type": "ping"}"#))
        XCTAssertNil(decode(#"{"type": "chat.typing", "roomId": 25}"#))
        XCTAssertNil(decode(#"{"type": "chat.read.updated", "roomId": 25}"#), "필드가 빠진 이벤트")
        XCTAssertNil(decode("not json"))
    }
}
