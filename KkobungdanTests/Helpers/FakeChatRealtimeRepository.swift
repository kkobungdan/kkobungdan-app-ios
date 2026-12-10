//
//  FakeChatRealtimeRepository.swift
//  KkobungdanTests
//
//  채팅 VM 테스트용 가짜 실시간 연결. 시작 · 멈춤 횟수를 기록하고, 테스트가 사건을 흘려 넣는다.
//

@testable import Kkobungdan
import Foundation

@MainActor
final class FakeChatRealtimeRepository: ChatRealtimeRepositoryProtocol {
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var continuations: [AsyncStream<ChatEvent>.Continuation] = []

    func start() {
        startCount += 1
    }

    func stop() {
        stopCount += 1
    }

    func events() -> AsyncStream<ChatEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: ChatEvent.self)
        continuations.append(continuation)
        return stream
    }

    var subscriberCount: Int {
        continuations.count
    }

    func send(_ event: ChatEvent) {
        for continuation in continuations {
            continuation.yield(event)
        }
    }

    func finish() {
        for continuation in continuations {
            continuation.finish()
        }
    }
}
