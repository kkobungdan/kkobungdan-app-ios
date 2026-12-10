//
//  BlockUserUseCase.swift
//  Kkobungdan
//

import Foundation

struct BlockUserUseCase {
  private let repository: BlockRepositoryProtocol

  init(repository: BlockRepositoryProtocol) {
    self.repository = repository
  }

  func execute(userID: String) async throws {
    try await repository.block(userID: userID)
  }
}
