//
//  ChatRoomPreferenceResponseDTO.swift
//  Kkobungdan
//
//  `PUT` · `DELETE /v1/chat-room/{room_id}/pin` · `mute` 응답. 내 설정만 담는다. (서버: `ChatRoomPreferenceResponse`)
//

import Foundation

struct ChatRoomPreferenceResponseDTO: Decodable {
  let roomID: Int64
  let isPinned: Bool
  let isMuted: Bool

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case isPinned
    case isMuted
  }
}
