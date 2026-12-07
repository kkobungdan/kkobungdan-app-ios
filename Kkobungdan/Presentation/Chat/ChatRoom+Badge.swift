//
//  ChatRoom+Badge.swift
//  Kkobungdan
//
//  채팅 배지는 서버가 준 지원 상태로 수행 기록 카드와 같은 규칙을 쓴다 (decisions/0001-chat-display-state.md).
//  대화방은 항상 지원 1건에 묶여 있고 지원 상태가 요청 상태보다 우선하므로 요청 상태는 보지 않는다.
//

import Foundation

extension ChatRoom {
  var badge: BadgeItem {
    ActivityStatusBadge.badge(offerStatus: offerStatus)
  }
}

extension ChatRoomDetail {
  var badge: BadgeItem {
    ActivityStatusBadge.badge(offerStatus: offerStatus)
  }
}
