//
//  ChatReportCreateRequest.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/{room_id}/reports` 요청 바디. (서버: `ChatReportCreateRequest`)
//

import Foundation

struct ChatReportCreateRequest: Encodable {
  let reasonQuestionID: Int64
  let detailReason: String?

  enum CodingKeys: String, CodingKey {
    case reasonQuestionID = "reasonQuestionId"
    case detailReason
  }
}
