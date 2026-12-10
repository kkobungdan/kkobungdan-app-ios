//
//  TestChatRealtimeRepositoryImpl.swift
//  Kkobungdan
//
//  더미 모드의 채팅 실시간 연결. 서버가 없으므로 연결하지 않고 사건도 보내지 않는다
//  (더미 화면은 진입 · 새로고침 · 전송 응답으로 갱신된다).
//

import Foundation

final class TestChatRealtimeRepositoryImpl: ChatRealtimeRepositoryProtocol {
  func start() {}

  func stop() {}

  func events() -> AsyncStream<ChatEvent> {
    AsyncStream { _ in }
  }
}
