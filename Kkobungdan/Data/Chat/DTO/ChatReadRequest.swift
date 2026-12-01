//
//  ChatReadRequest.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/{room_id}/read` (읽음 처리) 요청 바디. (서버: `ChatReadRequest`)
//

import Foundation

struct ChatReadRequest: Encodable {
  /// 여기까지 읽었다고 알릴 메시지 seq. 서버는 앞으로만 갱신한다.
  let seq: Int64
}
