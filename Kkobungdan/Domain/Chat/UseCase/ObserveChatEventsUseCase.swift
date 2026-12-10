//
//  ObserveChatEventsUseCase.swift
//  Kkobungdan
//

import Foundation

/// 채팅 실시간 사건을 구독한다. 화면이 사라지면(구독 Task 취소) 구독도 끝난다.
struct ObserveChatEventsUseCase {
  private let repository: ChatRealtimeRepositoryProtocol

  init(repository: ChatRealtimeRepositoryProtocol) {
    self.repository = repository
  }

  func execute() async -> AsyncStream<ChatEvent> {
    await repository.events()
  }
}
