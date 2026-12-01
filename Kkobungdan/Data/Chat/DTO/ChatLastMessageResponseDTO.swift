//
//  ChatLastMessageResponseDTO.swift
//  Kkobungdan
//
//  채팅 목록 항목의 마지막 메시지. (서버: `ChatLastMessageResponse`)
//

import Foundation

struct ChatLastMessageResponseDTO: Decodable {
  let id: Int64
  let seq: Int64
  /// `ChatMessageType` raw 값
  let type: String
  /// 시스템 메시지면 nil
  let senderID: String?
  let content: String
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case seq
    case type
    case senderID = "senderId"
    case content
    case createdAt
  }
}
