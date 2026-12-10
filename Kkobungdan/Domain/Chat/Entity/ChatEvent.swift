//
//  ChatEvent.swift
//  Kkobungdan
//

import Foundation

/// 채팅 실시간 연결(WebSocket)로 받는 사건. 받기 전용 — 전송 · 읽음 처리는 REST 로 한다.
/// 끊긴 동안의 사건은 다시 오지 않으므로, `connected` 를 받으면 화면이 REST 로 놓친 것을 복구한다.
enum ChatEvent: Equatable {
  /// 연결이 (다시) 열렸다. 첫 연결도 포함한다.
  case connected
  /// 새 메시지 (두 참여자 모두 받는다. 내가 보낸 것도 온다)
  case messageCreated(roomID: Int64, message: ChatMessage)
  /// 대화방 상태 · 의뢰 상태 · 지원 상태가 바뀌었다 (두 참여자)
  case roomUpdated(ChatRoomStateUpdate)
  /// 상대가 읽은 위치가 바뀌었다 (상대방에게만 온다)
  case readUpdated(roomID: Int64, lastReadSeq: Int64, version: Int64)
  /// 내 안읽음 수가 바뀌었다 (본인에게만 온다)
  case unreadUpdated(roomID: Int64, unreadCount: Int, totalUnreadCount: Int)
}

/// 대화방 상태 변경. `version` 은 대화방 상태 · 읽음 위치가 바뀔 때마다 1 증가하는 서버 값이라,
/// 이미 본 값보다 작으면 늦게 도착한 옛 사건이다.
struct ChatRoomStateUpdate: Equatable {
  let roomID: Int64
  let status: ChatRoomStatus
  let proposalStatus: ProposalStatus
  let offerStatus: OfferStatus
  /// 받는 사람 기준 차단 상태. 차단 · 해제하면 두 사람 사이의 모든 대화방에 온다.
  let blockStatus: BlockStatus
  let version: Int64
}
