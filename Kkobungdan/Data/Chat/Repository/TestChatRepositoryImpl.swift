//
//  TestChatRepositoryImpl.swift
//  Kkobungdan
//
//  더미 전용. 지연 시뮬레이션 후 DummyBackendStore 에 위임한다.
//

import Foundation

final class TestChatRepositoryImpl: ChatRepositoryProtocol {
  private static let simulatedLatency: UInt64 = 300_000_000
  private let store: DummyBackendStore

  init(store: DummyBackendStore) {
    self.store = store
  }

  func fetchChatRooms(cursor: String?) async throws -> ChatRoomPage {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return await store.fetchChatRooms(cursor: cursor)
  }

  func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom] {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return await store.fetchChatRooms(proposalID: proposalID)
  }

  func markAllAsRead() async throws -> Int {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return await store.markAllChatRoomsAsRead()
  }

  func fetchUnreadCount() async throws -> Int {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return await store.fetchChatUnreadCount()
  }

  func fetchChatRoom(roomID: Int64) async throws -> ChatRoomDetail {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return try await store.fetchChatRoom(roomID: roomID)
  }

  func fetchMessages(roomID: Int64, query: ChatMessageQuery) async throws -> ChatMessagePage {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return try await store.fetchChatMessages(roomID: roomID, query: query)
  }

  func markRead(roomID: Int64, seq: Int64) async throws {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    try await store.markChatRead(roomID: roomID, seq: seq)
  }

  func sendMessage(roomID: Int64, clientMessageID: String, text: String) async throws -> ChatMessage {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    return try await store.sendChatMessage(roomID: roomID, clientMessageID: clientMessageID, text: text)
  }

  func setPinned(roomID: Int64, isPinned: Bool) async throws {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    try await store.setChatRoomPinned(roomID: roomID, isPinned: isPinned)
  }

  func setMuted(roomID: Int64, isMuted: Bool) async throws {
    try await Task.sleep(nanoseconds: Self.simulatedLatency)
    try await store.setChatRoomMuted(roomID: roomID, isMuted: isMuted)
  }
}
