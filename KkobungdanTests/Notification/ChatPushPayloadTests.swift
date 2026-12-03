//
//  ChatPushPayloadTests.swift
//  KkobungdanTests
//
//  서버 FCM 계약 "2. 시스템 채팅" 의 채팅 푸시 `{"type":"CHAT","roomId","messageId","seq"}` (값은 문자열)를
//  기존 `notification_type` 알림과 구분해 파싱하는지 고정한다.
//

@testable import Kkobungdan
import XCTest

final class ChatPushPayloadTests: XCTestCase {
    func test_type_CHAT_푸시의_방_메시지_seq_를_파싱한다() {
        let payload = ChatPushPayload(userInfo: ["type": "CHAT", "roomId": "25", "messageId": "301", "seq": "7"])

        XCTAssertEqual(payload, ChatPushPayload(roomID: 25, messageID: 301, seq: 7))
    }

    func test_숫자로_와도_파싱한다() {
        let payload = ChatPushPayload(userInfo: ["type": "CHAT", "roomId": 25, "messageId": 301, "seq": 7])

        XCTAssertEqual(payload?.roomID, 25)
    }

    func test_type_이_CHAT_이_아니면_채팅_푸시가_아니다() {
        XCTAssertNil(ChatPushPayload(userInfo: ["notification_type": "refund_completed", "proposal_id": "10"]))
        XCTAssertNil(ChatPushPayload(userInfo: ["type": "NOTICE", "roomId": "25", "messageId": "301", "seq": "7"]))
    }

    func test_필드가_빠지거나_숫자가_아니면_파싱하지_않는다() {
        XCTAssertNil(ChatPushPayload(userInfo: ["type": "CHAT", "messageId": "301", "seq": "7"]))
        XCTAssertNil(ChatPushPayload(userInfo: ["type": "CHAT", "roomId": "abc", "messageId": "301", "seq": "7"]))
    }
}
