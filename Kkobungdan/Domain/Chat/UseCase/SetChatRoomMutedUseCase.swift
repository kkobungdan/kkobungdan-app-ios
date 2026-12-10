//
//  SetChatRoomMutedUseCase.swift
//  Kkobungdan
//

import Foundation

struct SetChatRoomMutedUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  func execute(roomID: Int64, isMuted: Bool) async throws {
    try await repository.setMuted(roomID: roomID, isMuted: isMuted)
  }
}
