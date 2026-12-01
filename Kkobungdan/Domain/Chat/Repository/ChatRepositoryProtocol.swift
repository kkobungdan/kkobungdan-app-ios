//
//  ChatRepositoryProtocol.swift
//  Kkobungdan
//

import Foundation

protocol ChatRepositoryProtocol: Sendable {
  /// 내 대화방 목록. 서버 순서(마지막 채팅 최신순) 그대로.
  // TODO: PR3 — 커서 페이지(`cursor` · `nextCursor`)
  func fetchChatRooms() async throws -> [ChatRoom]
  /// 특정 요청에 연결된 내 대화방(관련 대화). 상태로 거르지 않고 목록 순서 그대로.
  // TODO: 서버 `GET /v1/chat-room?proposalId` 가 생기면 교체 (지금은 목록 첫 페이지에서 거른다)
  func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom]
  /// 모든 대화방을 읽음 처리한다.
  func markAllAsRead() async throws
  /// 대화방 상세.
  func fetchChatRoom(roomID: Int64) async throws -> ChatRoomDetail
  /// 대화방 메시지(오래된 순, 최근 30개). 시스템 메시지 포함.
  // TODO: PR3 — 이전 메시지(`beforeSeq` · `hasPrevious`)
  func fetchMessages(roomID: Int64) async throws -> [ChatMessage]
  /// 메시지를 보낸다. `clientMessageID` 가 같으면 서버가 한 번만 저장한다.
  func sendMessage(roomID: Int64, clientMessageID: String, text: String) async throws -> ChatMessage
}
