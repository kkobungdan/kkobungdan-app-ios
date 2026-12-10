//
//  ReportRepositoryProtocol.swift
//  Kkobungdan
//

import Foundation

protocol ReportRepositoryProtocol: Sendable {
  /// 의뢰 신고 사유 선택지 목록. `GET /v1/proposal-report-reasons`
  func fetchReasons() async throws -> [ReportReason]

  /// 의뢰 신고 제출. `POST /v1/proposal/{proposal_id}/reports`
  func submitReport(
    proposalID: Int64,
    reasonQuestionID: Int64,
    detailReason: String?
  ) async throws

  /// 대화 신고 사유 선택지 목록 (게시글 신고 사유와 같은 목록). `GET /v1/chat-report-reasons`
  func fetchChatReasons() async throws -> [ReportReason]

  /// 대화 신고 제출. 신고해도 대화방 상태 · 전송은 그대로다. `POST /v1/chat-room/{room_id}/reports`
  func submitChatReport(
    roomID: Int64,
    reasonQuestionID: Int64,
    detailReason: String?
  ) async throws
}
