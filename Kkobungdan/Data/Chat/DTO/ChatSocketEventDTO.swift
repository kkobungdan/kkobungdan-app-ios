//
//  ChatSocketEventDTO.swift
//  Kkobungdan
//
//  채팅 WebSocket 이벤트 DTO. OpenAPI 밖의 계약이라 `OpenAPIContractTests` 에 등록하지 않고
//  `ChatSocketEventDecodingTests` 가 고정한다 — 계약 문서: docs/API/chat-websocket.md
//

import Foundation
import OSLog

private let chatSocketLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Chat")

/// `type` 으로 이벤트 종류를 고른다. 나머지 필드는 종류마다 다르다.
private struct ChatSocketEnvelopeDTO: Decodable {
  let type: String
}

/// `chat.message.created`. 메시지는 채팅 조회 응답과 같은 형식이지만 `roomId` 가 없을 수 있어 따로 둔다.
private struct ChatSocketMessageCreatedDTO: Decodable {
  let roomID: Int64
  let message: ChatSocketMessageDTO

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case message
  }
}

private struct ChatSocketMessageDTO: Decodable {
  let id: Int64
  let seq: Int64
  /// `ChatMessageType` raw 값
  let type: String
  let senderID: String?
  let content: String
  let systemTitle: String?
  /// `SystemChatEvent` raw 값
  let systemEvent: String?
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case seq
    case type
    case senderID = "senderId"
    case content
    case systemTitle
    case systemEvent
    case createdAt
  }
}

/// `chat.room.updated`
private struct ChatSocketRoomUpdatedDTO: Decodable {
  let roomID: Int64
  /// `ChatRoomStatus` raw 값
  let status: String
  /// `ChatRoomStatusReason` raw 값
  let statusReason: String?
  /// `ProposalStatus` raw 값
  let proposalStatus: String
  /// `OfferStatus` raw 값
  let offerStatus: String
  let version: Int64

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case status
    case statusReason
    case proposalStatus
    case offerStatus
    case version
  }
}

/// `chat.read.updated` (상대가 읽은 위치)
private struct ChatSocketReadUpdatedDTO: Decodable {
  let roomID: Int64
  let lastReadSeq: Int64
  let version: Int64

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case lastReadSeq
    case version
  }
}

/// `chat.unread.updated` (내 안읽음 수)
private struct ChatSocketUnreadUpdatedDTO: Decodable {
  let roomID: Int64
  let unreadCount: Int
  let totalUnreadCount: Int

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case unreadCount
    case totalUnreadCount
  }
}

enum ChatSocketEventDecoder {
  /// 텍스트 프레임 하나를 이벤트로 바꾼다. `ping` · 모르는 type · 깨진 JSON 은 nil — 연결은 그대로 둔다.
  static func decode(_ text: String, myUserID: String?) -> ChatEvent? {
    let data = Data(text.utf8)
    let decoder = JSONDecoder()
    guard let envelope = try? decoder.decode(ChatSocketEnvelopeDTO.self, from: data) else {
      return nil
    }
    do {
      switch envelope.type {
      case "chat.message.created":
        let dto = try decoder.decode(ChatSocketMessageCreatedDTO.self, from: data)
        // TODO: systemTitle, systemEvent — 시스템 카드 반영 시 엔티티에 추가 (REST 와 같음)
        let message = ChatMessage(
          id: dto.message.id,
          seq: dto.message.seq,
          sender: ChatMessageSender(type: dto.message.type, senderID: dto.message.senderID, myUserID: myUserID),
          text: dto.message.content,
          sentAt: DateFormatters.parse(dto.message.createdAt)
        )
        return .messageCreated(roomID: dto.roomID, message: message)
      case "chat.room.updated":
        let dto = try decoder.decode(ChatSocketRoomUpdatedDTO.self, from: data)
        // TODO: statusReason — UI 반영 시 엔티티에 추가 (REST 와 같음)
        return .roomUpdated(ChatRoomStateUpdate(
          roomID: dto.roomID,
          status: ChatRoomStatus(rawValue: dto.status) ?? .closed,
          proposalStatus: ProposalStatus(rawValue: dto.proposalStatus) ?? .cancelled,
          offerStatus: OfferStatus(rawValue: dto.offerStatus) ?? .cancelled,
          version: dto.version
        ))
      case "chat.read.updated":
        let dto = try decoder.decode(ChatSocketReadUpdatedDTO.self, from: data)
        return .readUpdated(roomID: dto.roomID, lastReadSeq: dto.lastReadSeq, version: dto.version)
      case "chat.unread.updated":
        let dto = try decoder.decode(ChatSocketUnreadUpdatedDTO.self, from: data)
        return .unreadUpdated(roomID: dto.roomID, unreadCount: dto.unreadCount, totalUnreadCount: dto.totalUnreadCount)
      default:
        // ping(30초마다) · 아직 모르는 이벤트
        return nil
      }
    } catch {
      chatSocketLogger.warning("채팅 WebSocket 이벤트 해석 실패: type=\(envelope.type) \(error)")
      return nil
    }
  }
}
