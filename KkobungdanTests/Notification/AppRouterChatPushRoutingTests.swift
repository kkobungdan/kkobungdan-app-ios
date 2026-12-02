//
//  AppRouterChatPushRoutingTests.swift
//  KkobungdanTests
//
//  채팅 푸시를 누르면 채팅 탭의 그 대화방으로 간다 (서버 FCM 계약: roomId 채팅방, 종료된 방도 연다).
//

@testable import Kkobungdan
import XCTest

@MainActor
final class AppRouterChatPushRoutingTests: XCTestCase {
    func test_채팅_푸시를_누르면_채팅_탭의_그_대화방으로_간다() async {
        let router = AppRouter()
        router.selectedTab = .home
        router.chatPath = [.chatRoom(roomID: 1)]

        router.route(chatPush: ChatPushPayload(roomID: 25, messageID: 301, seq: 7))

        XCTAssertEqual(router.selectedTab, .chat)
        XCTAssertEqual(router.chatPath, [.chatRoom(roomID: 25)])
    }

    func test_이미_그_대화방이_열려_있으면_다시_열지_않는다() async {
        let router = AppRouter()
        router.selectedTab = .chat
        router.chatPath = [.chatRoom(roomID: 25)]

        router.route(chatPush: ChatPushPayload(roomID: 25, messageID: 302, seq: 8))

        XCTAssertEqual(router.chatPath, [.chatRoom(roomID: 25)])
    }
}
