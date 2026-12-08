//
//  ChatRealtimeRepository.swift
//  Kkobungdan
//
//  채팅 WebSocket 실 구현. 계약: docs/API/chat-websocket.md (OpenAPI 밖).
//  사용자당 연결 1개를 열고, 끊기면 늘어나는 간격으로 다시 연결하며, 받은 사건을 모든 구독자에게 보낸다.
//  상태는 메인 액터에 둔다 (프로젝트 기본 격리) — 프레임은 작고 드물어 메인에서 해석해도 된다.
//

import Foundation
import OSLog

private let chatRealtimeLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Chat")

/// 연결이 쓰는 바깥 기능 (토큰 · 사용자 · 연결 만들기 · 기다리기). 테스트가 가짜로 바꾼다.
/// 클로저가 아니라 프로토콜인 이유: 테스트 타깃과 앱 타깃의 동시성 설정이 달라 async 클로저를 넘기면 호출 규약이 어긋난다.
protocol ChatRealtimeEnvironment: AnyObject {
  var accessToken: String? { get }
  var myUserID: String? { get }
  func makeConnection(_ request: URLRequest) -> WebSocketConnection
  /// 쓰던 토큰을 넘기면 새 토큰을 돌려준다. REST 와 같은 갱신기를 써야 갱신 토큰이 한 번만 쓰인다.
  func refreshToken(current: String?) async throws -> String
  func forceLogout()
  func sleep(seconds: TimeInterval) async throws
}

/// 실제 앱 환경. 토큰 갱신은 REST 와 같은 `HTTPClient.sharedTokenRefresher` 를 쓴다.
final class LiveChatRealtimeEnvironment: ChatRealtimeEnvironment {
  var accessToken: String? {
    TokenStorage.shared.accessToken
  }

  var myUserID: String? {
    TokenStorage.shared.userID
  }

  func makeConnection(_ request: URLRequest) -> WebSocketConnection {
    URLSessionWebSocketConnection(request: request)
  }

  func refreshToken(current: String?) async throws -> String {
    try await HTTPClient.sharedTokenRefresher.refresh(currentAccessToken: current)
  }

  func forceLogout() {
    TokenStorage.shared.forceLogout()
  }

  func sleep(seconds: TimeInterval) async throws {
    try await Task.sleep(for: .seconds(seconds))
  }
}

final class ChatRealtimeRepository: ChatRealtimeRepositoryProtocol {
  private let url: URL
  private let environment: ChatRealtimeEnvironment

  private var runTask: Task<Void, Never>?
  /// `start` 마다 바뀐다. 멈춘 뒤 끝나는 옛 연결 루프가 새 루프의 상태를 지우지 않게 한다.
  private var runID = 0
  private var connection: WebSocketConnection?
  private var subscribers: [UUID: AsyncStream<ChatEvent>.Continuation] = [:]
  /// 방마다 받은 가장 큰 version. 상태 · 읽음 사건이 순서가 바뀌어 와도 옛 것을 버린다.
  private var versionByRoomID: [Int64: Int64] = [:]

  init(
    url: URL = HTTPClient.webSocketURL(path: ChatAPIConstants.socketPath),
    environment: ChatRealtimeEnvironment = LiveChatRealtimeEnvironment()
  ) {
    self.url = url
    self.environment = environment
  }

  // MARK: - ChatRealtimeRepositoryProtocol

  func start() {
    guard runTask == nil else {
      return
    }
    runID += 1
    let id = runID
    runTask = Task { [weak self] in
      await self?.run()
      self?.finishRun(id: id)
    }
  }

  func stop() {
    runID += 1
    runTask?.cancel()
    runTask = nil
    connection?.cancel()
    connection = nil
    versionByRoomID = [:]
  }

  func events() -> AsyncStream<ChatEvent> {
    let id = UUID()
    let (stream, continuation) = AsyncStream.makeStream(of: ChatEvent.self, bufferingPolicy: .bufferingNewest(100))
    subscribers[id] = continuation
    continuation.onTermination = { [weak self] _ in
      Task { @MainActor in
        self?.subscribers[id] = nil
      }
    }
    return stream
  }

  /// 다시 연결 간격: 1 → 2 → 4 … 초, 최대 `socketMaxBackoff`.
  static func backoff(attempt: Int) -> TimeInterval {
    min(TimeInterval(1 << min(attempt, 16)), ChatAPIConstants.socketMaxBackoff)
  }

  // MARK: - 연결 루프

  private func run() async {
    var attempt = 0
    while !Task.isCancelled {
      // 로그아웃 상태면 연결하지 않는다 (로그인 뒤 메인 화면이 다시 start 한다).
      guard let token = environment.accessToken else {
        return
      }
      var request = URLRequest(url: url)
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
      let connection = environment.makeConnection(request)
      self.connection = connection
      do {
        try await connection.connect()
        attempt = 0
        broadcast(.connected)
        try await receiveLoop(connection)
      } catch ChatSocketError.unauthorized {
        connection.cancel()
        guard await renewToken(after: token) else {
          return
        }
      } catch {
        connection.cancel()
        if !Task.isCancelled {
          chatRealtimeLogger.info("채팅 연결 끊김 — 다시 연결: \(error)")
        }
      }
      guard !Task.isCancelled else {
        return
      }
      do {
        try await environment.sleep(seconds: Self.backoff(attempt: attempt))
      } catch {
        return
      }
      attempt += 1
    }
  }

  /// 인증 실패 뒤 토큰을 갱신한다. 세션을 살릴 수 없으면 강제 로그아웃하고 false (다시 연결하지 않는다).
  private func renewToken(after token: String) async -> Bool {
    do {
      _ = try await environment.refreshToken(current: token)
      return true
    } catch RepositoryError.unauthorized {
      chatRealtimeLogger.error("채팅 연결 인증 갱신 실패 — 강제 로그아웃")
      environment.forceLogout()
      return false
    } catch {
      chatRealtimeLogger.warning("채팅 연결 인증 갱신 실패(세션 유지): \(error)")
      return true
    }
  }

  private func receiveLoop(_ connection: WebSocketConnection) async throws {
    while !Task.isCancelled {
      guard let text = try await receiveFrame(connection),
            let event = ChatSocketEventDecoder.decode(text, myUserID: environment.myUserID),
            !isStale(event)
      else {
        continue
      }
      broadcast(event)
    }
  }

  /// 다음 프레임을 기다리되, 무응답 시간이 지나면 연결을 닫고 `idleTimeout` 을 던진다.
  private func receiveFrame(_ connection: WebSocketConnection) async throws -> String? {
    let environment = environment
    return try await withThrowingTaskGroup(of: String?.self) { group in
      group.addTask {
        try await connection.receive()
      }
      group.addTask {
        try await environment.sleep(seconds: ChatAPIConstants.socketIdleTimeout)
        await connection.cancel()
        throw ChatSocketError.idleTimeout
      }
      defer {
        group.cancelAll()
      }
      return try await group.next() ?? nil
    }
  }

  private func isStale(_ event: ChatEvent) -> Bool {
    let roomID: Int64
    let version: Int64
    switch event {
    case let .roomUpdated(update):
      (roomID, version) = (update.roomID, update.version)
    case let .readUpdated(id, _, eventVersion):
      (roomID, version) = (id, eventVersion)
    case .connected, .messageCreated, .unreadUpdated:
      return false
    }
    if let seen = versionByRoomID[roomID], version < seen {
      return true
    }
    versionByRoomID[roomID] = version
    return false
  }

  private func broadcast(_ event: ChatEvent) {
    for continuation in subscribers.values {
      continuation.yield(event)
    }
  }

  private func finishRun(id: Int) {
    guard id == runID else {
      return
    }
    runTask = nil
    connection = nil
  }
}
