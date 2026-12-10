//
//  NotificationType.swift
//  Kkobungdan
//
//  Created by 김가희 on 6/11/26.
//

import Foundation
import OSLog

private let notificationTypeLogger = Logger(
  subsystem: "com.kkobungdan.Kkobungdan",
  category: "Notification"
)

enum NotificationType: String, Decodable, CaseIterable {
  case proposalNew = "proposal_new"
  case proposalMatched = "proposal_matched"
  case proposalCancelled = "proposal_cancelled"
  /// 지원 전 행님 취소
  case proposalCancelledByUser = "proposal_cancelled_by_user"
  /// 지원 전 관리자 취소
  case proposalCancelledByAdmin = "proposal_cancelled_by_admin"
  /// 지원 전 환불 완료
  case refundCompleted = "refund_completed"
  case offerNew = "offer_new"
  case offerAccepted = "offer_accepted"
  case offerRejected = "offer_rejected"
  case executionStarted = "execution_started"
  case executionCompleted = "execution_completed"
  case paymentCompleted = "payment_completed"
  case paymentFailed = "payment_failed"
  case paymentReminder = "payment_reminder"
  case systemAnnouncement = "system_announcement"
  case custom
  case offerSubmitted = "offer_submitted"
  case meetingConfirmed = "meeting_confirmed"
  case disputeRaised = "dispute_raised"
  /// 게시글 신고 승인으로 내 요청이 내려감 (지원 이력이 없을 때)
  case proposalReported = "proposal_reported"
  /// 대화 신고 접수 · 승인 · 반려 · 경고
  case chatReportReceived = "chat_report_received"
  case chatReportAccepted = "chat_report_accepted"
  case chatReportRejected = "chat_report_rejected"
  case chatReportWarning = "chat_report_warning"
  case unknown = "__unknown__"

  init(from decoder: any Decoder) throws {
    let rawValue = try decoder.singleValueContainer().decode(String.self)
    if let known = NotificationType(rawValue: rawValue), known != .unknown {
      self = known
    } else {
      notificationTypeLogger.error("알 수 없는 notification_type: \(rawValue, privacy: .public)")
      self = .unknown
    }
  }
}
