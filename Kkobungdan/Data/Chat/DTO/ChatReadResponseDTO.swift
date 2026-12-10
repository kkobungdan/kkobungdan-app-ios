//
//  ChatReadResponseDTO.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/{room_id}/read` (읽음 처리) 응답 DTO. (서버: `ChatReadResponse`)
//

import Foundation

struct ChatReadResponseDTO: Decodable {
  let roomID: Int64
  let lastReadSeq: Int64
  let unreadCount: Int

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case lastReadSeq
    case unreadCount
  }
}
