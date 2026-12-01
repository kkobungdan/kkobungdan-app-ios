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

  func fetchChatRooms() async throws -> [ChatRoom] {
    let dto: ChatRoomListResponseDTO = try await client.get(
      "/v1/chat-room",
      params: ["size": ChatAPIConstants.roomPageSize]
    )
    // TODO: PR3 — nextCursor 로 다음 페이지
    return dto.content.map { $0.toDomain() }
  }

  /// 서버에 참여자용 요청 필터가 없어 목록 첫 페이지에서 같은 요청의 대화방만 고른다 (상태로 거르지 않는다).
  func fetchChatRooms(proposalID: Int64) async throws -> [ChatRoom] {
    try await fetchChatRooms().filter { $0.proposalID == proposalID }
  }

  func markAllAsRead() async throws {
    // TODO: PR3 — 응답의 totalUnreadCount 로 배지 갱신
    let _: ChatReadAllResponseDTO = try await client.post("/v1/chat-room/read-all")
  }

  func fetchChatRoom(roomID: Int64) async throws -> ChatRoomDetail {
    let dto: ChatRoomDetailResponseDTO = try await client.get("/v1/chat-room/\(roomID)")
    return dto.toDomain()
  }

  func fetchMessages(roomID: Int64) async throws -> [ChatMessage] {
    let dto: ChatMessageListResponseDTO = try await client.get("/v1/chat-room/\(roomID)/messages")
    let myUserID = myUserID()
    return dto.content.map { $0.toDomain(myUserID: myUserID) }
  }

  func sendMessage(roomID: Int64, clientMessageID: String, text: String) async throws -> ChatMessage {
    let dto: ChatMessageResponseDTO = try await client.post(
      "/v1/chat-room/\(roomID)/messages",
      body: ChatMessageSendRequest(clientMessageID: clientMessageID, content: text)
    )
    return dto.toDomain(myUserID: myUserID())
  }
}
