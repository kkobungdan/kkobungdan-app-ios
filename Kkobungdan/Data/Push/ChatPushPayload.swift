//
//  ChatPushPayload.swift
//  Kkobungdan
//
//  채팅 푸시 payload. 서버 FCM 계약(kkobungdan-be `docs/api-spec/notification-fcm-payload.md` "2. 시스템 채팅"):
//  `{"type": "CHAT", "roomId": "25", "messageId": "301", "seq": "7"}` — 값은 문자열로 온다.
//  지원 등록 이후의 사건(매칭 · 미선정 · 완료 · 분쟁 등)도 알림이 아니라 시스템 채팅 + 이 푸시로 온다.
//  기존 `notification_type` 알림(`PushPayload`)과 키가 달라 따로 파싱한다.
//

import Foundation

struct ChatPushPayload: Equatable {
  static let type = "CHAT"

  let roomID: Int64
  /// 중복 처리 방지용
  let messageID: Int64
  /// 대화방 안 순번. 이미 가진 메시지인지 판단하는 데 쓴다.
  let seq: Int64

  init(roomID: Int64, messageID: Int64, seq: Int64) {
    self.roomID = roomID
    self.messageID = messageID
    self.seq = seq
  }

  /// APNs `userInfo`(FCM data 필드가 최상위에 병합돼 들어온다)에서 파싱한다. 채팅 푸시가 아니거나 계약과 어긋나면 nil.
  init?(userInfo: [AnyHashable: Any]) {
    guard
      userInfo["type"] as? String == Self.type,
      let roomID = Self.int64(userInfo["roomId"]),
      let messageID = Self.int64(userInfo["messageId"]),
      let seq = Self.int64(userInfo["seq"])
    else {
      return nil
    }
    self.init(roomID: roomID, messageID: messageID, seq: seq)
  }

  private static func int64(_ value: Any?) -> Int64? {
    if let number = value as? NSNumber {
      return number.int64Value
    }
    if let string = value as? String {
      return Int64(string)
    }
    return nil
  }
}
