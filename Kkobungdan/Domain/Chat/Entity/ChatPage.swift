//
//  ChatPage.swift
//  Kkobungdan
//

import Foundation

/// 채팅 목록 한 페이지. `nextCursor` 가 nil 이면 마지막 페이지다.
struct ChatRoomPage: Equatable {
  let rooms: [ChatRoom]
  let nextCursor: String?
}

/// 메시지 한 묶음(오래된 순). `hasPrevious` 면 더 앞선 메시지가 있다.
struct ChatMessagePage: Equatable {
  let messages: [ChatMessage]
  let hasPrevious: Bool
}

/// 메시지 조회 범위. 서버는 beforeSeq · afterSeq 를 함께 받지 않아 하나만 고르게 한다.
enum ChatMessageQuery: Equatable {
  /// 최근 메시지 한 페이지
  case latest
  /// 이 seq 보다 앞선 메시지 한 페이지 (위로 스크롤)
  case before(seq: Int64)
  /// 이 seq 뒤의 메시지 전부 (진입 뒤 새 메시지)
  case after(seq: Int64)
}
