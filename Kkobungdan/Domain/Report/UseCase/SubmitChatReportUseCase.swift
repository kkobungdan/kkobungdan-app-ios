//
//  SubmitChatReportUseCase.swift
//  Kkobungdan
//

import Foundation

struct SubmitChatReportUseCase {
  private let repository: ReportRepositoryProtocol

  init(repository: ReportRepositoryProtocol) {
    self.repository = repository
  }

  func execute(
    roomID: Int64,
    reasonQuestionID: Int64,
    detailReason: String?
  ) async throws {
    try await repository.submitChatReport(
      roomID: roomID,
      reasonQuestionID: reasonQuestionID,
      detailReason: detailReason
    )
  }
}
