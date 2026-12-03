//
//  ChatRoom+Badge.swift
//  Kkobungdan
//
//  채팅 배지는 서버가 준 요청 · 지원 상태로 수행 기록 카드와 같은 규칙을 쓴다 (decisions/0001-chat-display-state.md).
//

import Foundation

extension ChatRoom {
  var badge: BadgeItem {
    ActivityStatusBadge.chatBadge(proposalStatus: proposalStatus, offerStatus: offerStatus)
  }
}

extension ChatRoomDetail {
  var badge: BadgeItem {
    ActivityStatusBadge.chatBadge(proposalStatus: proposalStatus, offerStatus: offerStatus)
  }
}
