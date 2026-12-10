//
//  ChatUnreadSummaryResponseDTO.swift
//  Kkobungdan
//
//  `GET /v1/chat-room/unread-count` (안 읽은 수) 응답 DTO. (서버: `ChatUnreadSummaryResponse`)
//

import Foundation

struct ChatUnreadSummaryResponseDTO: Decodable {
  let totalUnreadCount: Int
  let rooms: [ChatUnreadRoomResponseDTO]
}
