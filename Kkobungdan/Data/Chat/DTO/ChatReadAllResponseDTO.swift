//
//  ChatReadAllResponseDTO.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/read-all` (전체 읽음) 응답 DTO. (서버: `ChatReadAllResponse`)
//

import Foundation

struct ChatReadAllResponseDTO: Decodable {
  let totalUnreadCount: Int
}
