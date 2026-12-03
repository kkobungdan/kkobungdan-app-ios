//
//  FetchChatRoomsUseCase.swift
//  Kkobungdan
//

import Foundation

struct FetchChatRoomsUseCase {
  private let repository: ChatRepositoryProtocol

  init(repository: ChatRepositoryProtocol) {
    self.repository = repository
  }

  /// 목록 한 페이지. 첫 페이지는 `cursor` nil.
  func execute(cursor: String?) async throws -> ChatRoomPage {
    try await repository.fetchChatRooms(cursor: cursor)
  }

  /// 요청 상세의 관련 대화.
  func execute(proposalID: Int64) async throws -> [ChatRoom] {
    try await repository.fetchChatRooms(proposalID: proposalID)
  }
}
