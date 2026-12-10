//
//  UnblockUserUseCase.swift
//  Kkobungdan
//

import Foundation

struct UnblockUserUseCase {
  private let repository: BlockRepositoryProtocol

  init(repository: BlockRepositoryProtocol) {
    self.repository = repository
  }

  func execute(userID: String) async throws {
    try await repository.unblock(userID: userID)
  }
}
