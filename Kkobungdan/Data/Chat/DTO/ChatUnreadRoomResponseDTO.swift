//
//  ChatUnreadRoomResponseDTO.swift
//  Kkobungdan
//
//  대화방별 안 읽은 수. (서버: `ChatUnreadRoomResponse`)
//

import Foundation

struct ChatUnreadRoomResponseDTO: Decodable {
  let roomID: Int64
  let unreadCount: Int

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case unreadCount
  }
}
