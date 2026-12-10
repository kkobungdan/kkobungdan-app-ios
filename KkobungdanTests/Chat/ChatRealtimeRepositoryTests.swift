//
//  ChatRealtimeRepositoryTests.swift
//  KkobungdanTests
//
//  채팅 WebSocket 연결의 수명을 고정한다. (계약: docs/API/chat-websocket.md)
//   - 사용자당 연결 1개, Authorization: Bearer 헤더, 연결될 때마다 connected
//   - 끊기면 1 → 2 → 4 … 최대 30초 간격으로 다시 연결, 연결되면 간격을 처음으로
//   - 70초 동안 아무 프레임(ping 포함)도 없으면 끊고 다시 연결
//   - 인증 실패(403 · close 4401)면 토큰을 갱신하고 새 토큰으로 다시 연결, 갱신이 unauthorized 면 강제 로그아웃
//   - 같은 방의 version 이 이미 받은 값보다 작은 사건은 버린다
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ChatRealtimeRepositoryTests: XCTestCase {
    private var token: String? = "token-1"
    private var connections: [FakeWebSocketConnection] = []
    /// 순서대로 다음 연결의 핸드셰이크 결과로 쓴다. 비면 연결에 성공한다.
    private var connectErrors: [Error] = []
    private var refreshedWith: [String?] = []
    private var refreshResult: Result<String, Error> = .success("token-2")
    private var forceLogoutCount = 0
    private var backoffs: [TimeInterval] = []
    /// true 면 다음 무응답 대기(70초)가 바로 끝난다 (한 번만).
    private var fireIdleTimeoutOnce = false
    private var received: [ChatEvent] = []
    private var collector: Task<Void, Never>?

    override func tearDown() async throws {
        collector?.cancel()
        collector = nil
        connections = []
        connectErrors = []
        received = []
        backoffs = []
        try await super.tearDown()
    }

    private func makeRepository() -> ChatRealtimeRepository {
        ChatRealtimeRepository(url: URL(string: "wss://api.test/v1/chat/ws")!, environment: self)
    }

    private func subscribe(_ repository: ChatRealtimeRepository) async {
        let stream = await repository.events()
        collector = Task { [unowned self] in
            for await event in stream {
                received.append(event)
            }
        }
    }

    /// 조건이 참이 될 때까지 다른 작업에 실행을 넘긴다 (고정 sleep 없이, 횟수 제한).
    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 2000 where !condition() {
            await Task.yield()
        }
        XCTAssertTrue(condition(), "조건을 기다리다 끝남", file: file, line: line)
    }

    private func roomUpdated(version: Int64) -> String {
        """
        {"type": "chat.room.updated", "roomId": 25, "status": "ACTIVE", "statusReason": null,
         "proposalStatus": "MATCHED", "offerStatus": "ACCEPTED", "blockStatus": "NONE", "version": \(version)}
        """
    }

    private func readUpdated(version: Int64) -> String {
        #"{"type": "chat.read.updated", "roomId": 25, "lastReadSeq": 3, "version": \#(version)}"#
    }

    // MARK: - 연결

    func test_시작하면_토큰을_헤더에_넣어_한_번만_연결하고_connected_를_보낸다() async {
        let repository = makeRepository()
        await subscribe(repository)

        await repository.start()
        await repository.start()
        await waitUntil { received == [.connected] }

        XCTAssertEqual(connections.count, 1)
        XCTAssertEqual(connections.first?.bearerToken, "Bearer token-1")
        XCTAssertEqual(connections.first?.request.url?.absoluteString, "wss://api.test/v1/chat/ws")
        await repository.stop()
    }

    func test_로그인_토큰이_없으면_연결하지_않는다() async {
        token = nil
        let repository = makeRepository()

        await repository.start()
        for _ in 0 ..< 50 {
            await Task.yield()
        }

        XCTAssertEqual(connections.count, 0)
        await repository.stop()
    }

    func test_받은_이벤트를_모든_구독자에게_보내고_ping_은_보내지_않는다() async {
        let repository = makeRepository()
        await subscribe(repository)
        let other = await repository.events()
        await repository.start()
        await waitUntil { connections.count == 1 && received == [.connected] }

        connections[0].push(#"{"type": "ping"}"#)
        connections[0].push(#"{"type": "chat.unread.updated", "roomId": 25, "unreadCount": 2, "totalUnreadCount": 9}"#)
        await waitUntil { received.count == 2 }

        XCTAssertEqual(received.last, .unreadUpdated(roomID: 25, unreadCount: 2, totalUnreadCount: 9))
        var iterator = other.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertEqual(first, .connected)
        XCTAssertEqual(second, .unreadUpdated(roomID: 25, unreadCount: 2, totalUnreadCount: 9))
        await repository.stop()
    }

    func test_같은_방의_version_이_이미_받은_값보다_작은_사건은_버린다() async {
        let repository = makeRepository()
        await subscribe(repository)
        await repository.start()
        await waitUntil { received == [.connected] }

        connections[0].push(roomUpdated(version: 5))
        connections[0].push(readUpdated(version: 4))
        connections[0].push(readUpdated(version: 6))
        await waitUntil { received.count == 3 }

        XCTAssertEqual(received.dropFirst().map(version), [5, 6])
        await repository.stop()
    }

    // MARK: - 다시 연결

    func test_끊기면_1초_2초로_늘려_다시_연결하고_연결되면_처음_간격으로_돌아간다() async {
        connectErrors = [URLError(.cannotConnectToHost), URLError(.cannotConnectToHost)]
        let repository = makeRepository()
        await subscribe(repository)

        await repository.start()
        await waitUntil { connections.count == 3 && received == [.connected] }
        connections[2].fail()
        await waitUntil { connections.count == 4 && received == [.connected, .connected] }

        XCTAssertEqual(backoffs, [1, 2, 1])
        await repository.stop()
    }

    func test_다시_연결_간격은_30초를_넘지_않는다() {
        XCTAssertEqual(ChatRealtimeRepository.backoff(attempt: 0), 1)
        XCTAssertEqual(ChatRealtimeRepository.backoff(attempt: 3), 8)
        XCTAssertEqual(ChatRealtimeRepository.backoff(attempt: 5), 30)
        XCTAssertEqual(ChatRealtimeRepository.backoff(attempt: 40), 30)
    }

    func test_70초동안_아무_프레임이_없으면_끊고_다시_연결한다() async {
        fireIdleTimeoutOnce = true
        let repository = makeRepository()

        await repository.start()
        await waitUntil { connections.count == 2 }

        XCTAssertTrue(connections[0].isCancelled)
        await repository.stop()
    }

    func test_멈추면_연결을_닫고_다시_연결하지_않는다() async {
        let repository = makeRepository()
        await repository.start()
        await waitUntil { connections.count == 1 }

        await repository.stop()
        for _ in 0 ..< 50 {
            await Task.yield()
        }

        XCTAssertTrue(connections[0].isCancelled)
        XCTAssertEqual(connections.count, 1)
        XCTAssertEqual(backoffs, [])
    }

    // MARK: - 토큰

    func test_인증_실패면_쓰던_토큰으로_갱신을_요청하고_새_토큰으로_다시_연결한다() async {
        connectErrors = [ChatSocketError.unauthorized]
        let repository = makeRepository()
        await subscribe(repository)

        await repository.start()
        await waitUntil { connections.count == 2 && received == [.connected] }

        XCTAssertEqual(refreshedWith, ["token-1"])
        XCTAssertEqual(connections[1].bearerToken, "Bearer token-2")
        await repository.stop()
    }

    func test_연결_중_인증이_끊겨도_토큰을_갱신하고_다시_연결한다() async {
        let repository = makeRepository()
        await repository.start()
        await waitUntil { connections.count == 1 }

        connections[0].fail(ChatSocketError.unauthorized)
        await waitUntil { connections.count == 2 }

        XCTAssertEqual(refreshedWith, ["token-1"])
        XCTAssertEqual(connections[1].bearerToken, "Bearer token-2")
        await repository.stop()
    }

    func test_토큰_갱신이_unauthorized_면_강제_로그아웃하고_다시_연결하지_않는다() async {
        connectErrors = [ChatSocketError.unauthorized]
        refreshResult = .failure(RepositoryError.unauthorized)
        let repository = makeRepository()

        await repository.start()
        await waitUntil { forceLogoutCount == 1 }
        for _ in 0 ..< 50 {
            await Task.yield()
        }

        XCTAssertEqual(connections.count, 1)
        XCTAssertEqual(backoffs, [])
        await repository.stop()
    }

    private func version(_ event: ChatEvent) -> Int64? {
        switch event {
        case let .roomUpdated(update): return update.version
        case let .readUpdated(_, _, version): return version
        default: return nil
        }
    }
}

extension ChatRealtimeRepositoryTests: ChatRealtimeEnvironment {
    var accessToken: String? { token }
    var myUserID: String? { "me-1" }

    func makeConnection(_ request: URLRequest) -> WebSocketConnection {
        let connection = FakeWebSocketConnection(request: request)
        if !connectErrors.isEmpty {
            connection.connectError = connectErrors.removeFirst()
        }
        connections.append(connection)
        return connection
    }

    func refreshToken(current: String?) async throws -> String {
        refreshedWith.append(current)
        let new = try refreshResult.get()
        token = new
        return new
    }

    func forceLogout() {
        forceLogoutCount += 1
    }

    func sleep(seconds: TimeInterval) async throws {
        if seconds == ChatAPIConstants.socketIdleTimeout {
            if fireIdleTimeoutOnce {
                fireIdleTimeoutOnce = false
                return
            }
            try await Task.sleep(for: .seconds(3600))
            return
        }
        backoffs.append(seconds)
    }
}
