//
//  StopChatRealtimeUseCase.swift
//  Kkobungdan
//

import Foundation

/// 채팅 실시간 연결을 닫는다 (백그라운드 · 로그아웃).
struct StopChatRealtimeUseCase {
  private let repository: ChatRealtimeRepositoryProtocol

  init(repository: ChatRealtimeRepositoryProtocol) {
    self.repository = repository
  }

  func execute() async {
    await repository.stop()
  }
}
