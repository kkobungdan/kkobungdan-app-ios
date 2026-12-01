//
//  ChatMessageSendRequest.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/{room_id}/messages` (메시지 전송) 요청 바디. (서버: `ChatMessageSendRequest`)
//

import Foundation

struct ChatMessageSendRequest: Encodable {
  /// 앱이 메시지마다 만드는 전송 ID (1~64자). 재시도할 때 같은 값을 보내면 서버가 한 번만 저장한다.
  let clientMessageID: String
  /// 공백만 있으면 안 되고 화면 글자 기준 500자 이하 (서버 검증)
  let content: String

  enum CodingKeys: String, CodingKey {
    case clientMessageID = "clientMessageId"
    case content
  }
}
