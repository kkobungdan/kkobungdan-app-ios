//
//  AppRouter+PushRouting.swift
//  Kkobungdan
//
//  푸시 payload → 탭 전환 + push 스택 변환. (알림 정책 문서 "이벤트별 알림 계약" 기준)
//

import Foundation
import OSLog

private let pushRoutingLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Push")

extension AppRouter {
  /// 푸시 배너 탭으로 들어온 payload 를 해당 화면으로 라우팅한다.
  /// `meeting_confirmed` 처럼 요청자·지원자 양쪽에 같은 타입으로 오는 이벤트는
  /// proposal 상세의 `ordererID` 와 내 userID 를 비교해 입장을 판별한다.
  @MainActor
  func route(push payload: PushPayload) async {
    switch payload.type {
    case .offerNew:
      // 수신: 요청자 — 내 의뢰 상세로
      showMyProposal(proposalID: payload.proposalID)
    case .offerSubmitted, .offerAccepted:
      // 수신: 지원자 본인 — 내 지원 상세로
      showMyOffer(proposalID: payload.proposalID, offerID: payload.offerID)
    case .paymentCompleted, .proposalCancelledByUser, .proposalCancelledByAdmin, .refundCompleted, .proposalReported:
      // 수신: 요청자 (지원 전) — 내 요청 상세로
      showMyProposal(proposalID: payload.proposalID)
    case .paymentReminder, .proposalCancelled:
      // 수신: 요청자 (입금 독촉 · 24시간 미입금 자동 취소) — 홈으로
      showHome()
    case .offerRejected:
      // 수신: 탈락 지원자 — payload 의 offer_id 가 "선택된 지원자"의 것이라
      // 내 지원 상세를 특정할 수 없다. 수행 기록의 '취소' 카테고리(REJECTED 포함)로 이동.
      showActivityRoot(segment: .runner, filter: .cancelled)
    case .meetingConfirmed, .executionCompleted, .disputeRaised:
      // 요청자·지원자 양쪽에 같은 타입으로 오는 이벤트 → 역할 판별 후 라우팅
      await routeByRole(payload: payload)
    }
  }

  @MainActor
  private func routeByRole(payload: PushPayload) async {
    do {
      let detail = try await FetchProposalDetailUseCase(repository: DIContainer.proposalRepository)
        .execute(id: payload.proposalID)
      if detail.ordererID == TokenStorage.shared.userID {
        showMyProposal(proposalID: payload.proposalID)
      } else {
        showMyOffer(proposalID: payload.proposalID, offerID: payload.offerID)
      }
    } catch {
      pushRoutingLogger.warning("푸시 라우팅용 proposal 조회 실패, 활동 탭으로 대체: \(error)")
      showActivityRoot(segment: .orderer, filter: .all)
    }
  }

  @MainActor
  private func showMyProposal(proposalID: Int64) {
    selectedTab = .activity
    activitySegment = .orderer
    activityFilter = .all
    activityPath = [.myProposalDetail(proposalID: proposalID)]
  }

  /// `offerID` 가 없으면(과거 이력 호환 필드라 빠질 수 있다) 지원 상세를 특정할 수 없어 수행 기록으로 보낸다.
  @MainActor
  private func showMyOffer(proposalID: Int64, offerID: Int64?) {
    guard let offerID else {
      pushRoutingLogger.warning("지원 푸시에 offer_id 없음, 수행 기록으로 대체: proposal=\(proposalID)")
      showActivityRoot(segment: .runner, filter: .all)
      return
    }
    selectedTab = .activity
    activitySegment = .runner
    activityFilter = .all
    activityPath = [.offerDetail(proposalID: proposalID, offerID: offerID)]
  }

  @MainActor
  private func showHome() {
    selectedTab = .home
    homePath = []
  }

  @MainActor
  private func showActivityRoot(segment: ActivitySegment, filter: ActivityStatusFilter) {
    selectedTab = .activity
    activitySegment = segment
    activityFilter = filter
    activityPath = []
  }

  /// 채팅 푸시 → 채팅 탭의 그 대화방 (서버 FCM 계약: 종료된 방도 기록을 볼 수 있어 상태와 관계없이 연다).
  /// 이미 그 방이 맨 위에 열려 있으면 다시 열지 않는다.
  @MainActor
  func route(chatPush payload: ChatPushPayload) {
    selectedTab = .chat
    let route = AppRoute.chatRoom(roomID: payload.roomID)
    if chatPath.last != route {
      chatPath = [route]
    }
  }
}
