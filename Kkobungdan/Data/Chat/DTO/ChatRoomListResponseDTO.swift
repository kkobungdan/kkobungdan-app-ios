//
//  ChatRoomListResponseDTO.swift
//  Kkobungdan
//
//  `GET /v1/chat-room` (채팅 목록) 응답 DTO. (서버: `ChatRoomListResponse`) 커서 페이지.
//

import Foundation

struct ChatRoomListResponseDTO: Decodable {
  let content: [ChatRoomListItemResponseDTO]
  /// 다음 페이지 커서. 마지막 페이지면 nil.
  let nextCursor: String?
}
