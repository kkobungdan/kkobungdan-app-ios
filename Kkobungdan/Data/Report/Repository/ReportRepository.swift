//
//  ReportRepository.swift
//  Kkobungdan
//

import Foundation

final class ReportRepository: ReportRepositoryProtocol {
  private let client: HTTPClient

  init(client: HTTPClient = .shared) {
    self.client = client
  }

  func fetchReasons() async throws -> [ReportReason] {
    try await reasons(path: "/v1/proposal-report-reasons")
  }

  func fetchChatReasons() async throws -> [ReportReason] {
    try await reasons(path: "/v1/chat-report-reasons")
  }

  /// 게시글 · 대화 신고 사유는 같은 스키마(`ProposalReportReasonQuestionResponse`)다.
  private func reasons(path: String) async throws -> [ReportReason] {
    let dtos: [ProposalReportReasonQuestionResponseDTO] = try await client.get(path)
    return dtos
      .sorted { $0.displayOrder < $1.displayOrder }
      .map { $0.toDomain() }
  }

  func submitReport(
    proposalID: Int64,
    reasonQuestionID: Int64,
    detailReason: String?
  ) async throws {
    let _: ProposalReportResponseDTO = try await client.post(
      "/v1/proposal/\(proposalID)/reports",
      body: ProposalReportCreateRequest(
        reasonQuestionID: reasonQuestionID,
        detailReason: detailReason
      )
    )
  }

  func submitChatReport(
    roomID: Int64,
    reasonQuestionID: Int64,
    detailReason: String?
  ) async throws {
    let _: ChatReportResponseDTO = try await client.post(
      "/v1/chat-room/\(roomID)/reports",
      body: ChatReportCreateRequest(
        reasonQuestionID: reasonQuestionID,
        detailReason: detailReason
      )
    )
  }
}
