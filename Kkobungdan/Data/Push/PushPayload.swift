//
//  PushPayload.swift
//  Kkobungdan
//

import Foundation

/// 알림/푸시에서 화면 라우팅에 필요한 payload.
/// 알림 목록 API 는 `notification_type` 과 JSON 문자열 `data` 를 분리해 내려준다.
/// 예: `"notification_type": "offer_accepted", "data": "{\"offer_id\": \"45\", \"proposal_id\": \"10\"}"`
/// 푸시(APNs userInfo)는 최상위에 병합돼 온다: `{"notification_type": "offer_accepted", "offer_id": "45", "proposal_id": "10"}`
/// `offer_id`·`proposal_id` 는 문자열로 오며, `int64(_:)` 가 String/NSNumber 를 모두 파싱한다.
/// 서버 FCM 계약(kkobungdan-be `docs/api-spec/notification-fcm-payload.md`): 지원 전 자동 알림은
/// `notification_type` + `proposal_id` 만 보낸다. `offer_id` 는 과거 이력 호환용이라 없을 수 있다.
/// 이동할 곳이 없는 알림은 nil 이다 (눌러도 알림 목록에 머문다): 표에 없는 `notification_type`(앞으로 늘 수 있다),
/// 채팅 신고 알림(`chat_report_*` — 신고자 · 채팅방을 숨기려고 ID 를 담지 않는다), 테스트 발송(`custom`).
/// 지원 등록 이후 사건(`offer_*` · `meeting_confirmed` 등)은 이제 채팅 푸시로 오고, 이 타입들은 과거 알림 목록 항목용으로 남는다.
struct PushPayload: Equatable {
  /// 정책 문서 "이벤트별 data payload" 의 `notification_type` 과 1:1.
  /// 알림 목록 API 의 `NotificationType`(서버 enum 15종) 과 달리, 푸시로 발송되는 이벤트만 담는다.
  enum EventType: String {
    /// 지원자 발생 (수신: 요청자)
    case offerNew = "offer_new"
    /// 지원 완료 (수신: 지원자 본인)
    case offerSubmitted = "offer_submitted"
    /// 지원 수락 (수신: 선택된 지원자)
    case offerAccepted = "offer_accepted"
    /// 탈락 통보 (수신: 탈락 지원자 전원)
    case offerRejected = "offer_rejected"
    /// 만남 확인 (수신: 상대방 — 요청자/지원자 양방향 동일 타입)
    case meetingConfirmed = "meeting_confirmed"
    /// 양측 확인 완료 (수신: 요청자 + 지원자)
    case executionCompleted = "execution_completed"
    /// 분쟁 접수 (수신: 상대방 — 요청자/지원자 양방향 동일 타입)
    case disputeRaised = "dispute_raised"
    /// 입금 확인 · 게시물 등록 완료 (수신: 요청자) → 요청 상세
    case paymentCompleted = "payment_completed"
    /// 입금 독촉 (수신: 요청자) → 홈
    case paymentReminder = "payment_reminder"
    /// 24시간 미입금 자동 취소 (수신: 요청자) → 홈
    case proposalCancelled = "proposal_cancelled"
    /// 지원 전 행님 취소 (수신: 요청자) → 요청 상세
    case proposalCancelledByUser = "proposal_cancelled_by_user"
    /// 지원 전 관리자 취소 (수신: 요청자) → 요청 상세
    case proposalCancelledByAdmin = "proposal_cancelled_by_admin"
    /// 지원 전 환불 완료 (수신: 요청자) → 요청 상세
    case refundCompleted = "refund_completed"
    /// 지원 전 게시글 신고 승인으로 요청이 내려감 (수신: 요청자) → 요청 상세
    case proposalReported = "proposal_reported"
  }

  let type: EventType
  /// 지원 전 알림에는 없다.
  let offerID: Int64?
  let proposalID: Int64
}

extension PushPayload {
  /// 알림 목록 API 의 `notification_type` + `data`(JSON 문자열)에서 파싱한다.
  init?(notificationType: String, data: String?) {
    guard
      let type = EventType(rawValue: notificationType),
      let object = Self.dataObject(from: data),
      let proposalID = Self.int64(object["proposal_id"])
    else {
      return nil
    }
    self.init(type: type, offerID: Self.int64(object["offer_id"]), proposalID: proposalID)
  }

  /// APNs `userInfo`(FCM data 필드가 최상위에 병합돼 들어온다)에서 파싱한다. 계약과 어긋나면 nil.
  init?(userInfo: [AnyHashable: Any]) {
    guard
      let rawType = userInfo["notification_type"] as? String,
      let type = EventType(rawValue: rawType)
    else {
      return nil
    }

    if
      let object = Self.dataObject(from: userInfo["data"] as? String),
      let proposalID = Self.int64(object["proposal_id"]) {
      self.init(type: type, offerID: Self.int64(object["offer_id"]), proposalID: proposalID)
      return
    }

    guard let proposalID = Self.int64(userInfo["proposal_id"]) else {
      return nil
    }
    self.init(type: type, offerID: Self.int64(userInfo["offer_id"]), proposalID: proposalID)
  }

  private static func dataObject(from data: String?) -> [String: Any]? {
    guard
      let data,
      let jsonData = data.data(using: .utf8)
    else {
      return nil
    }
    return (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any]
  }

  private static func int64(_ value: Any?) -> Int64? {
    if let number = value as? NSNumber {
      return number.int64Value
    }
    if let string = value as? String {
      return Int64(string)
    }
    return nil
  }
}
