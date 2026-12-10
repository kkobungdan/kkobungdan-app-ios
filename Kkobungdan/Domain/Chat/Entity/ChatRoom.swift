//
//  ChatRoom.swift
//  Kkobungdan
//

import Foundation

/// 채팅 목록의 대화방 한 개. (서버: `ChatRoomListItemResponse`)
/// 대화방은 지원(offer) 1건당 1개 — 지원 시 서버가 만들고 지우지 않는다. 대화방 ID 와 지원 ID 는 다르다.
struct ChatRoom: Equatable, Identifiable {
  /// 대화방 ID
  let id: Int64
  let proposalID: Int64
  /// 대화방이 연결된 지원 ID. 지원 취소 · 매칭 · 완료 같은 액션은 이 ID 로 부른다.
  let offerID: Int64
  /// 대화가 연결된 요청 제목
  let proposalTitle: String
  /// 이 대화방에서 나의 입장
  let myRole: ChatRole
  /// 대화 상대 이름. 탈퇴했으면 서버가 "탈퇴한 사용자" 로 내려준다.
  let partnerName: String
  // 아래 값은 실시간 사건(새 메시지 · 안읽음 · 방 상태)으로 바뀐다.
  /// 마지막 채팅 내용. 채팅이 없으면 nil
  var lastMessage: String?
  var lastMessageAt: Date?
  var unreadCount: Int
  /// 채팅 전송 가능 여부 (ACTIVE 만 전송 가능)
  var status: ChatRoomStatus
  /// 배지 · 하단 버튼은 의뢰 · 지원 상태로 표시한다 (decisions/0001-chat-display-state.md)
  var proposalStatus: ProposalStatus
  var offerStatus: OfferStatus
  /// 내가 상단 고정했는지. 고정한 방이 목록 앞에 온다 (정렬은 서버가 한다).
  var isPinned: Bool
  /// 내가 알림을 껐는지. 꺼도 안읽음 수 · 배지는 그대로 센다.
  var isMuted: Bool
}
