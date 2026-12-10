//
//  AppIconBadgeUpdater.swift
//  Kkobungdan
//
//  앱 아이콘 배지 = 알림 미읽음 + 채팅 안읽음 (서버 CHAT-REQ-018 의 aps.badge 와 같은 계산).
//  푸시는 메시지가 올 때만 배지를 바꾸므로, 앱 안에서 읽으면 이 값으로 다시 맞춘다.
//

import Foundation
import OSLog
import UserNotifications

private let badgeLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Push")

@MainActor
final class AppIconBadgeUpdater {
  private let setBadgeCount: (Int) async throws -> Void
  /// 마지막으로 넣은 값. 같으면 다시 넣지 않는다. 실패하면 기억하지 않아 다음에 다시 넣는다.
  private var lastCount: Int?

  init(setBadgeCount: @escaping (Int) async throws -> Void = { try await UNUserNotificationCenter.current().setBadgeCount($0) }) {
    self.setBadgeCount = setBadgeCount
  }

  /// 둘 다 서버에서 한 번 이상 받은 값일 때만 넣는다 (nil = 아직 못 받음). 받기 전 값(0)으로 넣으면
  /// 서버가 푸시(aps.badge)로 넣어 둔 합계를 지우게 된다.
  func update(notificationUnread: Int?, chatUnread: Int?) async {
    guard let notificationUnread, let chatUnread else {
      return
    }
    let total = notificationUnread + chatUnread
    guard total != lastCount else {
      return
    }
    do {
      try await setBadgeCount(total)
      lastCount = total
    } catch {
      badgeLogger.warning("앱 아이콘 배지 갱신 실패: \(error)")
    }
  }
}
