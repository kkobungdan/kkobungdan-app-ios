//
//  PushPayloadTests.swift
//  KkobungdanTests
//

@testable import Kkobungdan
import XCTest

/// 서버 FCM 계약(지원 전 자동 알림은 `notification_type` + `proposal_id` 만, 모두 문자열)대로
/// 푸시 · 알림 목록 payload 를 파싱하는지 고정한다. 과거 이력의 `offer_id` 는 호환용으로만 남는다.
final class PushPayloadTests: XCTestCase {
  func test_offer_id_없이_proposal_id_만_온_푸시도_파싱된다() {
    let payload = PushPayload(userInfo: ["notification_type": "refund_completed", "proposal_id": "10"])

    XCTAssertEqual(payload?.type, .refundCompleted)
    XCTAssertEqual(payload?.proposalID, 10)
    XCTAssertNil(payload?.offerID)
  }

  func test_알림_목록_data_에_proposal_id_만_있어도_파싱된다() {
    let payload = PushPayload(notificationType: "payment_completed", data: #"{"proposal_id": "7"}"#)

    XCTAssertEqual(payload?.type, .paymentCompleted)
    XCTAssertEqual(payload?.proposalID, 7)
    XCTAssertNil(payload?.offerID)
  }

  func test_지원_전_자동_알림_6종을_모두_인식한다() {
    let types: [(String, PushPayload.EventType)] = [
      ("payment_completed", .paymentCompleted),
      ("payment_reminder", .paymentReminder),
      ("proposal_cancelled", .proposalCancelled),
      ("proposal_cancelled_by_user", .proposalCancelledByUser),
      ("proposal_cancelled_by_admin", .proposalCancelledByAdmin),
      ("refund_completed", .refundCompleted)
    ]
    for (raw, type) in types {
      XCTAssertEqual(PushPayload(userInfo: ["notification_type": raw, "proposal_id": "1"])?.type, type, raw)
    }
  }

  func test_proposal_id_가_없으면_파싱하지_않는다() {
    XCTAssertNil(PushPayload(userInfo: ["notification_type": "payment_reminder"]))
  }

  func test_offer_id_가_오면_기존처럼_함께_파싱된다() {
    let payload = PushPayload(userInfo: ["notification_type": "offer_accepted", "offer_id": "45", "proposal_id": "10"])

    XCTAssertEqual(payload?.type, .offerAccepted)
    XCTAssertEqual(payload?.offerID, 45)
    XCTAssertEqual(payload?.proposalID, 10)
  }
}
