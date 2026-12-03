//
//  PushRouteStore.swift
//  Kkobungdan
//
//  푸시 배너 탭으로 들어온 payload 를 UI(라우터)가 소비할 때까지 보관한다.
//  콜드 스타트(앱 종료 상태에서 탭)에서도 메인 탭이 뜬 뒤 꺼내 쓸 수 있다.
//

import Foundation
import UserNotifications

@Observable
@MainActor
final class PushRouteStore {
  static let shared = PushRouteStore()

  /// 아직 라우팅되지 않은 푸시 딥링크. 소비 측이 이동 처리 후 nil 로 되돌린다.
  var pending: PushPayload?

  /// 포그라운드에서 푸시가 도착할 때마다 증가. 홈 알림 뱃지·알림 목록 갱신 트리거.
  var foregroundPushCount = 0

  /// 아직 라우팅되지 않은 채팅 푸시 (탭 → 그 대화방).
  var pendingChat: ChatPushPayload?

  /// 지금 화면에 보이는 대화방. 채팅방 화면이 나타날 때 넣고 사라질 때 자기 것이면 지운다.
  var visibleChatRoomID: Int64?

  /// 보이는 대화방에 온 최근 채팅 푸시. 그 방 화면이 새 메시지를 받는 신호.
  var visibleRoomPush: ChatPushPayload?

  /// 다른 화면에서 채팅 푸시를 받을 때마다 증가. 채팅 목록 · 안읽음 갱신 트리거.
  var chatPushCount = 0

  /// 처리한 채팅 푸시마다 증가 (보고 있는 방 포함). 활동 탭 상태 갱신 트리거 — 매칭 · 미선정 · 완료 · 분쟁이
  /// 알림이 아니라 시스템 채팅 + 채팅 푸시로만 온다 (서버 FCM 계약 "2. 시스템 채팅").
  var chatEventCount = 0

  /// 처리한 채팅 푸시 messageID (최근 `handledChatMessageLimit` 개). 같은 메시지 푸시가 다시 와도 한 번만 처리한다.
  private var handledChatMessageIDs: [Int64] = []
  static let handledChatMessageLimit = 50

  /// 앱을 쓰는 중 받은 채팅 푸시. 보고 있는 그 방이면 아무것도 표시하지 않고(배너 · 소리 · 알림 센터 없음) 그 방이
  /// 새 메시지를 받게 하고, 다른 화면이면 iOS 기본 배너를 보이고 채팅 목록 · 안읽음을 다시 받게 한다.
  func handleForegroundChatPush(_ push: ChatPushPayload) -> UNNotificationPresentationOptions {
    guard !handledChatMessageIDs.contains(push.messageID) else {
      return []
    }
    handledChatMessageIDs.append(push.messageID)
    chatEventCount += 1
    if handledChatMessageIDs.count > Self.handledChatMessageLimit {
      handledChatMessageIDs.removeFirst(handledChatMessageIDs.count - Self.handledChatMessageLimit)
    }
    if push.roomID == visibleChatRoomID {
      visibleRoomPush = push
      return []
    }
    chatPushCount += 1
    return [.banner, .list, .badge, .sound]
  }
}
