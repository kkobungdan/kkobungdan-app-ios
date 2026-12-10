//
//  ReportTarget.swift
//  Kkobungdan
//
//  신고 화면이 어떤 신고 API 를 부를지 가르는 라우팅 대상. 화면 · 사유 규칙은 같고 API 만 다르다.
//

import Foundation

enum ReportTarget: Hashable {
  /// 요청 게시글 신고. 사유 `GET /v1/proposal-report-reasons`, 제출 `POST /v1/proposal/{id}/reports`
  case proposal(proposalID: Int64)
  /// 대화 신고 (상대방). 사유 `GET /v1/chat-report-reasons`, 제출 `POST /v1/chat-room/{id}/reports`.
  /// 신고해도 대화방은 그대로다.
  case chatRoom(roomID: Int64)
}
