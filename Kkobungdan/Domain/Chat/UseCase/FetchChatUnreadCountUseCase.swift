//
//  FetchChatUnreadCountUseCase.swift
//  Kkobungdan
//

import Foundation

/// 채팅 탭 배지 · 목록 헤더에 쓰는 전체 안읽음 합계.
struct FetchChatUnreadCountUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  func execute() async throws -> Int {
    try await repository.fetchUnreadCount()
  }
}
