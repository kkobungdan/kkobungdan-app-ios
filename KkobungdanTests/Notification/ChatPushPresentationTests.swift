//
//  ChatPushPresentationTests.swift
//  KkobungdanTests
//
//  앱을 쓰는 중 채팅 푸시를 받았을 때 (서버 FCM 계약: 현재 방에서 숨기기 · 다른 화면 배너는 앱이 처리):
//   - 보고 있는 그 방 → 배너 · 소리 · 알림 센터 모두 없이, 그 방이 새 메시지를 받게 한다
//   - 다른 화면 → iOS 기본 배너, 채팅 목록 · 안읽음을 다시 받게 한다
//   - 같은 messageId 는 한 번만 처리한다
//   - 어느 경우든 활동 탭(내 요청 · 내 지원) 상태를 다시 받게 한다 — 매칭 · 완료 · 분쟁이 이제 채팅 푸시로만 온다
//

@testable import Kkobungdan
import UserNotifications
import XCTest

@MainActor
final class ChatPushPresentationTests: XCTestCase {
    private let push = ChatPushPayload(roomID: 25, messageID: 301, seq: 7)

    func test_보고_있는_방의_푸시는_숨기고_그_방이_새_메시지를_받게_한다() async {
        let store = PushRouteStore()
        store.visibleChatRoomID = 25

        let options = store.handleForegroundChatPush(push)

        XCTAssertEqual(options, [])
        XCTAssertEqual(store.visibleRoomPush, push)
        XCTAssertEqual(store.chatPushCount, 0)
    }

    func test_다른_화면에서는_배너를_보이고_채팅_목록을_다시_받게_한다() async {
        let store = PushRouteStore()
        store.visibleChatRoomID = 99

        let options = store.handleForegroundChatPush(push)

        XCTAssertEqual(options, [.banner, .list, .badge, .sound])
        XCTAssertNil(store.visibleRoomPush)
        XCTAssertEqual(store.chatPushCount, 1)
    }

    func test_채팅방을_보고_있지_않아도_배너를_보인다() async {
        let store = PushRouteStore()

        XCTAssertEqual(store.handleForegroundChatPush(push), [.banner, .list, .badge, .sound])
    }

    func test_같은_messageId_는_한_번만_처리한다() async {
        let store = PushRouteStore()

        _ = store.handleForegroundChatPush(push)
        let second = store.handleForegroundChatPush(push)

        XCTAssertEqual(second, [])
        XCTAssertEqual(store.chatPushCount, 1)
        XCTAssertEqual(store.chatEventCount, 1)
    }

    func test_보고_있는_방이든_다른_화면이든_활동_탭을_다시_받게_한다() async {
        let store = PushRouteStore()
        store.visibleChatRoomID = 25

        _ = store.handleForegroundChatPush(push)
        _ = store.handleForegroundChatPush(ChatPushPayload(roomID: 99, messageID: 302, seq: 1))

        XCTAssertEqual(store.chatEventCount, 2)
    }
}
