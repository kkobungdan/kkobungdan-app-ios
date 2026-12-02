//
//  AppIconBadgeUpdaterTests.swift
//  KkobungdanTests
//
//  앱 아이콘 배지 = 알림 미읽음 + 채팅 안읽음 (서버 CHAT-REQ-018 과 같은 계산).
//  푸시는 메시지가 올 때만 배지를 바꾸므로, 앱 안에서 읽으면 앱이 다시 맞춘다.
//

@testable import Kkobungdan
import XCTest

@MainActor
final class AppIconBadgeUpdaterTests: XCTestCase {
    private enum BadgeError: Error {
        case failed
    }

    func test_알림_미읽음과_채팅_안읽음을_더해_배지에_넣는다() async {
        var counts: [Int] = []
        let updater = AppIconBadgeUpdater { counts.append($0) }

        await updater.update(notificationUnread: 3, chatUnread: 4)

        XCTAssertEqual(counts, [7])
    }

    func test_합계가_같으면_다시_넣지_않는다() async {
        var counts: [Int] = []
        let updater = AppIconBadgeUpdater { counts.append($0) }

        await updater.update(notificationUnread: 3, chatUnread: 4)
        await updater.update(notificationUnread: 4, chatUnread: 3)
        await updater.update(notificationUnread: 0, chatUnread: 0)

        XCTAssertEqual(counts, [7, 0])
    }

    func test_한쪽이라도_아직_받지_못했으면_배지를_건드리지_않는다() async {
        var counts: [Int] = []
        let updater = AppIconBadgeUpdater { counts.append($0) }

        await updater.update(notificationUnread: nil, chatUnread: nil)
        await updater.update(notificationUnread: 3, chatUnread: nil)
        await updater.update(notificationUnread: nil, chatUnread: 4)

        XCTAssertEqual(counts, [], "서버가 푸시로 넣어 둔 배지를 받기 전 값(0)으로 덮어쓰지 않는다")
    }

    func test_넣기에_실패하면_다음에_같은_값으로_다시_넣는다() async {
        var attempts: [Int] = []
        var fails = true
        let updater = AppIconBadgeUpdater { count in
            attempts.append(count)
            if fails {
                fails = false
                throw BadgeError.failed
            }
        }

        await updater.update(notificationUnread: 1, chatUnread: 1)
        await updater.update(notificationUnread: 1, chatUnread: 1)

        XCTAssertEqual(attempts, [2, 2])
    }
}
