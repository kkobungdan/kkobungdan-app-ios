//
//  AppRouterPushRoutingTests.swift
//  KkobungdanTests
//

@testable import Kkobungdan
import XCTest

/// 지원 전 자동 알림을 눌렀을 때 이동할 화면을 고정한다 (서버 FCM 계약 "1. 기존 알림 — 지원 전").
/// 요청 상세 = 활동 탭 → 내 요청 상세, 홈 = 홈 탭 루트. 역할 판별 이벤트는 네트워크 의존이라 제외한다.
@MainActor
final class AppRouterPushRoutingTests: XCTestCase {
  func test_입금_확인과_지원_전_취소_환불_알림은_내_요청_상세로_간다() async {
    let types: [PushPayload.EventType] = [
      .paymentCompleted, .proposalCancelledByUser, .proposalCancelledByAdmin, .refundCompleted, .proposalReported
    ]
    for type in types {
      let router = AppRouter()
      router.selectedTab = .chat

      await router.route(push: PushPayload(type: type, offerID: nil, proposalID: 10))

      XCTAssertEqual(router.selectedTab, .activity, "\(type)")
      XCTAssertEqual(router.activitySegment, .orderer, "\(type)")
      XCTAssertEqual(router.activityPath, [.myProposalDetail(proposalID: 10)], "\(type)")
    }
  }

  func test_입금_독촉과_미입금_자동_취소_알림은_홈으로_간다() async {
    for type in [PushPayload.EventType.paymentReminder, .proposalCancelled] {
      let router = AppRouter()
      router.selectedTab = .chat
      router.homePath = [.myProposalDetail(proposalID: 1)]

      await router.route(push: PushPayload(type: type, offerID: nil, proposalID: 10))

      XCTAssertEqual(router.selectedTab, .home, "\(type)")
      XCTAssertEqual(router.homePath, [], "\(type)")
    }
  }

  func test_offer_id_가_있는_지원_수락은_기존처럼_내_지원_상세로_간다() async {
    let router = AppRouter()

    await router.route(push: PushPayload(type: .offerAccepted, offerID: 45, proposalID: 10))

    XCTAssertEqual(router.activitySegment, .runner)
    XCTAssertEqual(router.activityPath, [.offerDetail(proposalID: 10, offerID: 45)])
  }

  func test_offer_id_가_없는_지원_수락은_수행_기록으로_간다() async {
    let router = AppRouter()

    await router.route(push: PushPayload(type: .offerAccepted, offerID: nil, proposalID: 10))

    XCTAssertEqual(router.selectedTab, .activity)
    XCTAssertEqual(router.activitySegment, .runner)
    XCTAssertEqual(router.activityPath, [])
  }
}
