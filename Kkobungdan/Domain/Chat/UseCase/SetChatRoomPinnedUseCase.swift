//
//  SetChatRoomPinnedUseCase.swift
//  Kkobungdan
//

import Foundation

struct SetChatRoomPinnedUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  func execute(roomID: Int64, isPinned: Bool) async throws {
    try await repository.setPinned(roomID: roomID, isPinned: isPinned)
  }
}
