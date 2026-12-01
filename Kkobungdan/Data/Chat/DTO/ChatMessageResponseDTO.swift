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
