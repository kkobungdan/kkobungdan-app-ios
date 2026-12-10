//
//  BlockRepository.swift
//  Kkobungdan
//

import Foundation

final class BlockRepository: BlockRepositoryProtocol {
  private let client: HTTPClient

  init(client: HTTPClient = .shared) {
    self.client = client
  }

  func block(userID: String) async throws {
    // TODO: 응답(name · blockedAt) — 차단 목록 화면 반영 시 엔티티에 추가 (docs/TechDebt.md)
    let _: BlockedUserResponseDTO = try await client.post("/v1/user/\(userID)/block")
  }

  func unblock(userID: String) async throws {
    try await client.delete("/v1/user/\(userID)/block")
  }
}
