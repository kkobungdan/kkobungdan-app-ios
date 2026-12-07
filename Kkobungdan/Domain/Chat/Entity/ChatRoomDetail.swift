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
  /// 대화 상대 이름. 탈퇴했으면 서버가 "탈퇴한 사용자" 로 내려준다.
  let partnerName: String
  let status: ChatRoomStatus
  let proposalStatus: ProposalStatus
  let offerStatus: OfferStatus
  /// 서버에 기록된 내 읽음 위치. 이 seq 이하로는 읽음 요청을 보내지 않는다.
  let myLastReadSeq: Int64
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
  /// 메시지를 보낼 수 있는 상태. 서버 전송 제한(CHAT-REQ-009)과 같이 ACTIVE 에서만 열린다.
  var canSendMessage: Bool {
    status == .active
  }
}
