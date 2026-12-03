//
//  MarkAllChatRoomsReadUseCase.swift
//  Kkobungdan
//

import Foundation

struct MarkAllChatRoomsReadUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  /// 남은 안읽음 합계를 돌려준다.
  func execute() async throws -> Int {
    try await repository.markAllAsRead()
  }
}
