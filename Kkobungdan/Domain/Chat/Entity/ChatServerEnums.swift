//
//  ChatServerEnums.swift
//  Kkobungdan
//
//  서버 채팅 API 의 enum. raw 값은 서버 스펙과 같다 (`OpenAPIContractTests` 가 검사).
//  DTO 는 String 으로 받고 `init(rawValue:)` 로 바꾼다 — 모르는 값 하나로 목록 전체가 깨지지 않게.
//

import Foundation

/// 대화방에서 채팅을 보낼 수 있는지. 임무 단계는 의뢰 · 지원 상태가 표현한다.
enum ChatRoomStatus: String, CaseIterable {
  case active = "ACTIVE"
  case inactive = "INACTIVE"
  case closed = "CLOSED"
}

/// 같은 대화방 상태 안에서 앱에 보여 줄 이유.
enum ChatRoomStatusReason: String, CaseIterable {
  case ordererDisputed = "ORDERER_DISPUTED"
  case runnerDisputed = "RUNNER_DISPUTED"
  case notSelected = "NOT_SELECTED"
  case offerCancelled = "OFFER_CANCELLED"
  case proposalCancelled = "PROPOSAL_CANCELLED"
  case adminCancelled = "ADMIN_CANCELLED"
  case allConfirmed = "ALL_CONFIRMED"
  case disputeCompleted = "DISPUTE_COMPLETED"
  case disputeFailed = "DISPUTE_FAILED"
}

/// 일반 채팅(사용자) / 시스템 안내.
enum ChatMessageType: String, CaseIterable {
  case user = "USER"
  case system = "SYSTEM"
}

/// 시스템 메시지를 만든 사건.
enum SystemChatEvent: String, CaseIterable {
  case offerCreated = "OFFER_CREATED"
  case matched = "MATCHED"
  case notSelected = "NOT_SELECTED"
  case offerCancelled = "OFFER_CANCELLED"
  case runnerCompleted = "RUNNER_COMPLETED"
  case ordererConfirmed = "ORDERER_CONFIRMED"
  case allConfirmed = "ALL_CONFIRMED"
  case disputeRaised = "DISPUTE_RAISED"
  case disputeCompleted = "DISPUTE_COMPLETED"
  case disputeFailed = "DISPUTE_FAILED"
  case proposalCancelled = "PROPOSAL_CANCELLED"
  case adminCancelledAfterMatch = "ADMIN_CANCELLED_AFTER_MATCH"
  case payoutCompleted = "PAYOUT_COMPLETED"
  case refundCompleted = "REFUND_COMPLETED"
  case proposalReported = "PROPOSAL_REPORTED"
}

/// 상대와의 차단 상태 (보는 사람 기준). 둘 다 차단했으면 서버가 내가 해제할 수 있는 `blockedByMe` 를 준다.
enum BlockStatus: String, CaseIterable {
  case none = "NONE"
  case blockedByMe = "BLOCKED_BY_ME"
  case blockedByPartner = "BLOCKED_BY_PARTNER"
}
