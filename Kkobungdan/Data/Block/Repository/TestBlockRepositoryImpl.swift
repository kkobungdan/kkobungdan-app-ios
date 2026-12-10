//
//  TestBlockRepositoryImpl.swift
//  Kkobungdan
//
//  더미 전용. 지연 시뮬레이션 후 DummyBackendStore 에 위임한다 (차단은 대화방 전송 가능 여부에 영향을 준다).
//

import Foundation

final class TestBlockRepositoryImpl: BlockRepositoryProtocol {
  private static let simulatedLatency: UInt64 = 300_000_000
  private let store: DummyBackendStore

  init(store: DummyBackendStore) {
    self.store = store
  }

  func block(userID: String) async throws {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    await store.blockUser(userID: userID)
  }

  func unblock(userID: String) async throws {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    await store.unblockUser(userID: userID)
  }
}
