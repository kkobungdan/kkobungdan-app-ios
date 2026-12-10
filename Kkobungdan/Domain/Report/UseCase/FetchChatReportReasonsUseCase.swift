//
//  FetchChatReportReasonsUseCase.swift
//  Kkobungdan
//

import Foundation

struct FetchChatReportReasonsUseCase {
  private let repository: ReportRepositoryProtocol

  init(repository: ReportRepositoryProtocol) {
    self.repository = repository
  }

  func execute() async throws -> [ReportReason] {
    try await repository.fetchChatReasons()
  }
}
