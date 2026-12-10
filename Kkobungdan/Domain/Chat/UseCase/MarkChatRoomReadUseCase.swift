//
//  MarkChatRoomReadUseCase.swift
//  Kkobungdan
//

import Foundation

/// 대화방을 이 seq 까지 읽음 처리한다.
struct MarkChatRoomReadUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  func execute(roomID: Int64, seq: Int64) async throws {
    try await repository.markRead(roomID: roomID, seq: seq)
  }
}
