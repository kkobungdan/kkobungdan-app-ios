//
//  ChatRepositoryProtocol.swift
//  Kkobungdan
//

import Foundation

protocol ChatRepositoryProtocol: Sendable {
  /// 내 대화방 목록 한 페이지. 서버 순서(고정한 방 먼저, 각각 마지막 채팅 최신순) 그대로. 첫 페이지는 `cursor` nil.
  func fetchChatRooms(cursor: String?) async throws -> ChatRoomPage
  /// 특정 요청에 연결된 내 대화방(관련 대화) 전부. 상태로 거르지 않고 목록 순서 그대로.
  func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom]
  /// 모든 대화방을 읽음 처리하고 남은 안읽음 합계를 돌려준다.
  func markAllAsRead() async throws -> Int
  /// 전체 대화방 안읽음 합계 (종료 · 차단된 방 포함).
  func fetchUnreadCount() async throws -> Int
  /// 대화방 상세.
  func fetchChatRoom(roomID: Int64) async throws -> ChatRoomDetail
  /// 메시지(오래된 순). 시스템 메시지 포함. 조회만으로는 읽음 처리되지 않는다.
  func fetchMessages(roomID: Int64, query: ChatMessageQuery) async throws -> ChatMessagePage
  /// 이 seq 까지 읽음 처리한다. 서버는 읽음 위치를 앞으로만 옮긴다.
  func markRead(roomID: Int64, seq: Int64) async throws
  /// 메시지를 보낸다. `clientMessageID` 가 같으면 서버가 한 번만 저장한다.
  func sendMessage(roomID: Int64, clientMessageID: String, text: String) async throws -> ChatMessage
  /// 상단 고정 · 해제. 나에게만 적용되고 실시간 사건은 없다. `PUT` · `DELETE /v1/chat-room/{room_id}/pin`
  func setPinned(roomID: Int64, isPinned: Bool) async throws
  /// 알림 끄기 · 켜기. 상대 일반 채팅 푸시만 막는다. `PUT` · `DELETE /v1/chat-room/{room_id}/mute`
  func setMuted(roomID: Int64, isMuted: Bool) async throws
}
