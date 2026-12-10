//
//  FakeWebSocketConnection.swift
//  KkobungdanTests
//
//  채팅 실시간 저장소 테스트용 가짜 WebSocket 연결. 연결 결과를 정하고, 텍스트 프레임 · 끊김을 테스트가 흘려 넣는다.
//

@testable import Kkobungdan
import Foundation

@MainActor
final class FakeWebSocketConnection: WebSocketConnection {
    let request: URLRequest
    /// nil 이 아니면 연결(핸드셰이크)이 이 오류로 실패한다.
    var connectError: Error?
    private(set) var isCancelled = false
    private var queued: [Result<String?, Error>] = []
    private var waiter: CheckedContinuation<String?, Error>?

    init(request: URLRequest) {
        self.request = request
    }

    var bearerToken: String? {
        request.value(forHTTPHeaderField: "Authorization")
    }

    func connect() async throws {
        if let connectError {
            throw connectError
        }
    }

    func receive() async throws -> String? {
        if isCancelled {
            throw URLError(.cancelled)
        }
        if !queued.isEmpty {
            return try queued.removeFirst().get()
        }
        return try await withCheckedThrowingContinuation { waiter = $0 }
    }

    func cancel() {
        isCancelled = true
        resume(.failure(URLError(.cancelled)))
    }

    /// 서버가 텍스트 프레임을 보낸다.
    func push(_ text: String) {
        resume(.success(text))
    }

    /// 연결이 끊긴다 (네트워크 오류 · 서버 close).
    func fail(_ error: Error = URLError(.networkConnectionLost)) {
        resume(.failure(error))
    }

    private func resume(_ result: Result<String?, Error>) {
        if let waiter {
            self.waiter = nil
            waiter.resume(with: result)
        } else {
            queued.append(result)
        }
    }
}
