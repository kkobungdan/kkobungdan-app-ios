//
//  ChatRealtimeRepositoryProtocol.swift
//  Kkobungdan
//

import Foundation

/// 채팅 실시간 연결 (서버 WebSocket, 사용자당 1개). 받기 전용이다.
protocol ChatRealtimeRepositoryProtocol: Sendable {
  /// 연결을 연다. 이미 열려 있거나 여는 중이면 아무것도 하지 않는다. 끊기면 스스로 다시 연결한다.
  func start() async
  /// 연결을 닫고 다시 연결하지 않는다 (백그라운드 · 로그아웃).
  func stop() async
  /// 받은 사건. 구독자마다 따로 받는다. 구독 전 사건은 오지 않는다.
  func events() async -> AsyncStream<ChatEvent>
}
