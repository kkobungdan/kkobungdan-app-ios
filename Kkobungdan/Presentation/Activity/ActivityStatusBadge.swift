//
//  ActivityStatusBadge.swift
//  Kkobungdan
//
//  proposal / offer 상태(status)를 화면 배지(BadgeItem)로 매핑한다.
//  날짜·금액 포맷팅은 `DisplayFormatter` 참고.
//

import SwiftUI

enum ActivityStatusBadge {
  static let waitingBadge = BadgeItem(text: "대기중", textColor: .blue500, bgColor: .blue000)
  static let newOfferBadge = BadgeItem(text: "새로운 지원 도착", textColor: .amber600, bgColor: .amber000)
  static let inProgressBadge = BadgeItem(text: "진행중", textColor: .indigo500, bgColor: .indigo000)
  static let completedBadge = BadgeItem(text: "완료", textColor: .emerald500, bgColor: .emerald000)
  static let cancelledBadge = BadgeItem(text: "취소", textColor: .gray500, bgColor: .gray100)
  static let unpaidBadge = BadgeItem(text: "미입금", textColor: .rose500, bgColor: .rose000)
  static let disputedBadge = BadgeItem(text: "분쟁중", textColor: .rose800, bgColor: .rose000, iconName: "icon_wavy_warning_fill")

  /// 요청 상태 배지. 지원이 도착한 요청은 '대기중 + 새로운 지원 도착' 두 개다.
  /// 요청 목록 · 상세 · 활동 탭의 내 요청이 쓴다.
  static func badges(proposalStatus: ProposalStatus) -> [BadgeItem] {
    switch proposalStatus {
    case .holding:
      return [unpaidBadge]
    case .posted:
      return [waitingBadge]
    case .offered:
      return [waitingBadge, newOfferBadge]
    case .matched, .orderCompleted:
      return [inProgressBadge]
    case .allCompleted:
      return [completedBadge]
    case .disputed:
      return [disputedBadge]
    case .cancelled, .refundPending, .refunded, .reported:
      return [cancelledBadge]
    }
  }

  /// 지원 상태 배지. 활동 탭의 내 지원과 채팅(목록 · 상세 · 관련 대화)이 쓴다 —
  /// 지원 상태가 있으면 요청 상태보다 우선한다 (decisions/0001-chat-display-state.md).
  static func badge(offerStatus: OfferStatus) -> BadgeItem {
    switch offerStatus {
    case .waiting:
      return waitingBadge
    case .accepted, .runnerCompleted:
      return inProgressBadge
    case .allCompleted:
      return completedBadge
    case .disputed:
      return disputedBadge
    case .rejected, .cancelled:
      return cancelledBadge
    }
  }
}
