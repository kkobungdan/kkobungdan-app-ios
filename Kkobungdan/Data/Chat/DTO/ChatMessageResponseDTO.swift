//
//  ChatMessageResponseDTO.swift
//  Kkobungdan
//
//  메시지 한 개. 메시지 조회 항목 · `POST /v1/chat-room/{room_id}/messages` 응답이 공유한다. (서버: `ChatMessageResponse`)
//

import Foundation

struct ChatMessageResponseDTO: Decodable {
  let id: Int64
  let roomID: Int64
  let seq: Int64
  /// `ChatMessageType` raw 값
  let type: String
  /// 시스템 메시지면 nil
  let senderID: String?
  let content: String
  /// 수신자별 시스템 안내 제목. 일반 채팅이거나 제목이 없으면 nil
  let systemTitle: String?
  /// `SystemChatEvent` raw 값
  let systemEvent: String?
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case roomID = "roomId"
    case seq
    case type
    case senderID = "senderId"
    case content
    case systemTitle
    case systemEvent
    case createdAt
  }
}

extension ChatMessageResponseDTO {
  /// 보낸 사람: 시스템이거나 senderID 가 없으면 system, 내 userID 와 같으면 me, 그 외 counterpart.
  func toDomain(myUserID: String?) -> ChatMessage {
    // TODO: roomID, systemTitle, systemEvent — 시스템 카드 반영 시 엔티티에 추가
    ChatMessage(
      id: id,
      seq: seq,
      sender: ChatMessageSender(type: type, senderID: senderID, myUserID: myUserID),
      text: content,
      sentAt: DateFormatters.parse(createdAt)
    )
  }
}

extension ChatMessageSender {
  /// 서버 메시지의 보낸 사람. REST 조회 · WebSocket 이벤트가 같은 규칙을 쓴다.
  init(type: String, senderID: String?, myUserID: String?) {
    if ChatMessageType(rawValue: type) == .system || senderID == nil {
      self = .system
    } else if let myUserID, senderID == myUserID {
      self = .me
    } else {
      self = .counterpart
    }
  }
}
