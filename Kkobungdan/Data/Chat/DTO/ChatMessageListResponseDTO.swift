//
//  ChatMessageListResponseDTO.swift
//  Kkobungdan
//
//  `GET /v1/chat-room/{room_id}/messages` (메시지 조회) 응답 DTO. (서버: `ChatMessageListResponse`)
//

import Foundation

struct ChatMessageListResponseDTO: Decodable {
  let content: [ChatMessageResponseDTO]
  /// 더 이전 메시지가 있는지 (`beforeSeq` 로 이어서 조회)
  let hasPrevious: Bool
}
