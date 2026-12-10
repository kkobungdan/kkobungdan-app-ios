//
//  ChatReportResponseDTO.swift
//  Kkobungdan
//
//  `POST /v1/chat-room/{room_id}/reports` 응답. 앱은 성공 여부만 본다. (서버: `ChatReportResponse`)
//

import Foundation

struct ChatReportResponseDTO: Decodable {
  let id: Int64
  let roomID: Int64
  let reasonQuestionID: Int64
  let reasonQuestionText: String
  let detailReason: String?
  /// `ChatReportStatus` raw 값
  let status: String
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case roomID = "roomId"
    case reasonQuestionID = "reasonQuestionId"
    case reasonQuestionText
    case detailReason
    case status
    case createdAt
  }
}
