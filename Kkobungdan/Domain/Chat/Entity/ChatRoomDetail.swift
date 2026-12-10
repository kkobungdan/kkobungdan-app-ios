//
//  ChatRoomDetail.swift
//  Kkobungdan
//

import Foundation

/// 채팅 상세 화면의 대화방 정보. (서버: `ChatRoomDetailResponse`)
struct ChatRoomDetail: Equatable {
  /// 대화방 ID
  let id: Int64
  let proposalID: Int64
  /// 대화방이 연결된 지원 ID. 액션은 이 ID 로 부른다.
  let offerID: Int64
  let proposalTitle: String
  /// 이 대화방에서 나의 입장
  let myRole: ChatRole
  /// 대화 상대 사용자 ID. 차단 · 해제는 이 ID 로 부른다.
  let partnerID: String
  /// 대화 상대 이름. 탈퇴했으면 서버가 "탈퇴한 사용자" 로 내려준다.
  let partnerName: String
  // 상태 · 상대 읽음 위치 · version 은 실시간 사건(chat.room.updated · chat.read.updated)으로 바뀐다.
  var status: ChatRoomStatus
  var proposalStatus: ProposalStatus
  var offerStatus: OfferStatus
  /// 서버에 기록된 내 읽음 위치. 이 seq 이하로는 읽음 요청을 보내지 않는다.
  let myLastReadSeq: Int64
  /// 상대가 읽은 위치. 이보다 큰 seq 의 내 메시지는 '1'(상대 안읽음)로 보인다.
  var partnerLastReadSeq: Int64
  /// 상태 · 읽음 위치 · 차단이 바뀔 때마다 1 증가. 이보다 작은 version 의 실시간 사건은 버린다.
  var version: Int64
  /// 내가 상단 고정했는지 · 알림을 껐는지. 나에게만 적용되고 version 은 오르지 않는다.
  var isPinned: Bool
  var isMuted: Bool
  /// 보는 사람 기준 차단 상태. 한쪽이라도 차단하면 양쪽 모두 보낼 수 없다 (chat.room.updated 로도 바뀐다).
  var blockStatus: BlockStatus
  /// 요청 수행비 (요청 상세의 errandFee 와 같다)
  let errandFee: Int
  /// 요청 마감 시각 (요청 상세의 deadline 과 같다)
  let deadline: Date
}

/// 대화방에서 나의 입장.
enum ChatRole: String, CaseIterable {
  /// 행님 (요청자)
  case orderer = "ORDERER"
  /// 꼬붕 (지원자)
  case runner = "RUNNER"
}

extension ChatRoomDetail {
  /// 메시지를 보낼 수 있는 상태. 서버 전송 제한(CHAT-REQ-009)과 같이 ACTIVE 이고 차단이 없을 때만 열린다.
  var canSendMessage: Bool {
    status == .active && blockStatus == .none
  }
}
