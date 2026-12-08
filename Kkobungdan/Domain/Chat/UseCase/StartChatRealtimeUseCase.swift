//
//  StartChatRealtimeUseCase.swift
//  Kkobungdan
//

import Foundation

/// 채팅 실시간 연결을 연다 (포그라운드 · 로그인된 메인 화면).
struct StartChatRealtimeUseCase {
  private let repository: ChatRealtimeRepositoryProtocol

  init(repository: ChatRealtimeRepositoryProtocol) {
    self.repository = repository
  }

  func execute() async {
    await repository.start()
  }
}
