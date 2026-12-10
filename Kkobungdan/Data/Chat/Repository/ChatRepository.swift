//
//  ChatRepository.swift
//  Kkobungdan
//
//  실 API 구현. 서버 스펙: `KkobungdanTests/Contract/openapi.json` 의 `/v1/chat-room*`.
//

import Foundation

final class ChatRepository: ChatRepositoryProtocol {
  private let client: HTTPClient
  /// 메시지의 내 것 판별용. 테스트가 저장소(UserDefaults)에 기대지 않게 주입한다.
  private let myUserID: () -> String?

  init(client: HTTPClient = .shared, myUserID: @escaping () -> String? = { TokenStorage.shared.userID }) {
    self.client = client
    self.myUserID = myUserID
  }

  func fetchChatRooms(cursor: String?) async throws -> ChatRoomPage {
    try await fetchChatRoomPage(cursor: cursor, proposalID: nil)
  }

  /// 서버가 `proposalId` 로 거른 내 대화방을 끝까지 이어 받는다. 서버 순서 그대로, 앱이 다시 거르지 않는다.
  /// 빈 페이지이거나 같은 cursor 가 다시 오면 멈춘다 (무한 호출 방지).
  func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom] {
    var rooms: [ChatRoom] = []
    var cursor: String?
    var seenCursors: Set<String> = []
    repeat {
      let page = try await fetchChatRoomPage(cursor: cursor, proposalID: proposalID)
      rooms += page.rooms
      cursor = page.nextCursor
      if page.rooms.isEmpty {
        break
      }
      if let next = cursor, !seenCursors.insert(next).inserted {
        break
      }
    } while cursor != nil
    return rooms
  }

  private func fetchChatRoomPage(cursor: String?, proposalID: Int64?) async throws -> ChatRoomPage {
    var params: [String: Any] = ["size": ChatAPIConstants.roomPageSize]
    if let cursor {
      params["cursor"] = cursor
    }
    if let proposalID {
      params["proposalId"] = proposalID
    }
    let dto: ChatRoomListResponseDTO = try await client.get("/v1/chat-room", params: params)
    return ChatRoomPage(rooms: dto.content.map { $0.toDomain() }, nextCursor: dto.nextCursor)
  }

  func markAllAsRead() async throws -> Int {
    let dto: ChatReadAllResponseDTO = try await client.post("/v1/chat-room/read-all")
    return dto.totalUnreadCount
  }

  func fetchUnreadCount() async throws -> Int {
    // TODO: rooms(대화방별 안읽음) — 목록 밖 대화방 배지가 필요해지면 엔티티에 추가
    let dto: ChatUnreadSummaryResponseDTO = try await client.get("/v1/chat-room/unread-count")
    return dto.totalUnreadCount
  }

  func fetchChatRoom(roomID: Int64) async throws -> ChatRoomDetail {
    let dto: ChatRoomDetailResponseDTO = try await client.get("/v1/chat-room/\(roomID)")
    return dto.toDomain()
  }

  /// `.after` 는 서버가 한 번에 `afterPageSize` 개까지만 주므로, 꽉 차 있으면 마지막 seq 뒤를 이어 받는다.
  func fetchMessages(roomID: Int64, query: ChatMessageQuery) async throws -> ChatMessagePage {
    switch query {
    case .latest:
      return try await messagePage(roomID: roomID, params: [:])
    case let .before(seq):
      return try await messagePage(roomID: roomID, params: ["beforeSeq": seq])
    case let .after(seq):
      var messages: [ChatMessage] = []
      var afterSeq = seq
      var hasPrevious = false
      while true {
        let page = try await messagePage(roomID: roomID, params: ["afterSeq": afterSeq])
        if messages.isEmpty {
          hasPrevious = page.hasPrevious
        }
        messages += page.messages
        guard page.messages.count >= ChatAPIConstants.afterPageSize, let last = page.messages.last?.seq else {
          break
        }
        afterSeq = last
      }
      return ChatMessagePage(messages: messages, hasPrevious: hasPrevious)
    }
  }

  func markRead(roomID: Int64, seq: Int64) async throws {
    // TODO: 응답의 unreadCount — 대화방별 배지가 필요해지면 반영
    let _: ChatReadResponseDTO = try await client.post(
      "/v1/chat-room/\(roomID)/read",
      body: ChatReadRequest(seq: seq)
    )
  }

  func sendMessage(roomID: Int64, clientMessageID: String, text: String) async throws -> ChatMessage {
    let dto: ChatMessageResponseDTO = try await client.post(
      "/v1/chat-room/\(roomID)/messages",
      body: ChatMessageSendRequest(clientMessageID: clientMessageID, content: text)
    )
    return dto.toDomain(myUserID: myUserID())
  }

  func setPinned(roomID: Int64, isPinned: Bool) async throws {
    try await setPreference(path: "/v1/chat-room/\(roomID)/pin", isOn: isPinned)
  }

  func setMuted(roomID: Int64, isMuted: Bool) async throws {
    try await setPreference(path: "/v1/chat-room/\(roomID)/mute", isOn: isMuted)
  }

  /// 켜기는 PUT(응답 `ChatRoomPreferenceResponse`), 끄기는 DELETE. 성공하면 요청한 값이 서버 값이라 응답은 쓰지 않는다.
  private func setPreference(path: String, isOn: Bool) async throws {
    if isOn {
      let _: ChatRoomPreferenceResponseDTO = try await client.put(path)
    } else {
      try await client.delete(path)
    }
  }

  private func messagePage(roomID: Int64, params: [String: Any]) async throws -> ChatMessagePage {
    let dto: ChatMessageListResponseDTO = try await client.get("/v1/chat-room/\(roomID)/messages", params: params)
    let myUserID = myUserID()
    return ChatMessagePage(messages: dto.content.map { $0.toDomain(myUserID: myUserID) }, hasPrevious: dto.hasPrevious)
  }
}
