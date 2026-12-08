//
//  WebSocketConnection.swift
//  Kkobungdan
//
//  받기 전용 WebSocket 연결. 저장소가 테스트에서 가짜 연결을 쓸 수 있게 프로토콜 뒤에 둔다.
//

import Foundation

protocol WebSocketConnection: AnyObject {
  /// 핸드셰이크를 마칠 때까지 기다린다. 인증 실패면 `ChatSocketError.unauthorized`.
  func connect() async throws
  /// 다음 텍스트 프레임. 끊기면 던진다 (인증 만료로 닫히면 `ChatSocketError.unauthorized`).
  func receive() async throws -> String?
  func cancel()
}

enum ChatSocketError: Error {
  /// 핸드셰이크 403 · 연결 중 close 4401 — 토큰을 갱신하고 다시 연결한다.
  case unauthorized
  /// `ChatAPIConstants.socketIdleTimeout` 동안 아무 프레임도 없었다.
  case idleTimeout
}

/// `URLSessionWebSocketTask` 구현.
final class URLSessionWebSocketConnection: WebSocketConnection {
  private let task: URLSessionWebSocketTask

  init(request: URLRequest, session: URLSession = .shared) {
    task = session.webSocketTask(with: request)
  }

  /// 연결을 시작하고 ping 의 pong 으로 핸드셰이크가 끝났는지 확인한다 (서버 ping 은 30초 뒤에야 온다).
  func connect() async throws {
    task.resume()
    let task = task
    do {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        task.sendPing { error in
          if let error {
            continuation.resume(throwing: error)
          } else {
            continuation.resume()
          }
        }
      }
    } catch {
      throw classified(error)
    }
  }

  func receive() async throws -> String? {
    do {
      switch try await task.receive() {
      case let .string(text):
        return text
      case let .data(data):
        return String(data: data, encoding: .utf8)
      @unknown default:
        return nil
      }
    } catch {
      throw classified(error)
    }
  }

  func cancel() {
    task.cancel(with: .normalClosure, reason: nil)
  }

  private func classified(_ error: Error) -> Error {
    let status = (task.response as? HTTPURLResponse)?.statusCode
    if status == ChatAPIConstants.socketUnauthorizedStatusCode
      || task.closeCode.rawValue == ChatAPIConstants.socketUnauthorizedCloseCode {
      return ChatSocketError.unauthorized
    }
    return error
  }
}
