//
//  ChatSocketEventDTO.swift
//  Kkobungdan
//
//  채팅 WebSocket(`/v1/chat/ws`) 이벤트 DTO. 서버: `ChatRealtimeEvent` (oneOf, `type` 으로 구분).
//  필드는 `OpenAPIContractTests` 가, type 분기 · 도메인 변환은 `ChatSocketEventDecodingTests` 가 고정한다.
//

import Foundation
import OSLog

private let chatSocketLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Chat")

/// `type` 으로 이벤트 종류를 고른다. 나머지 필드는 종류마다 다르다. `ping` 은 `type` 만 있다. (서버: `ChatRealtimeEvent` · `ChatPingEvent`)
struct ChatRealtimeEventEnvelopeDTO: Decodable {
  let type: String
}

/// `chat.message.created`. `message` 는 채팅 조회 응답과 같은 형식이다. (서버: `ChatMessageCreatedEvent`)
struct ChatMessageCreatedEventDTO: Decodable {
  let roomID: Int64
  let message: ChatMessageResponseDTO

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case message
  }
}

/// `chat.room.updated` (서버: `ChatRoomUpdatedEvent`)
struct ChatRoomUpdatedEventDTO: Decodable {
  let roomID: Int64
  /// `ChatRoomStatus` raw 값
  let status: String
  /// `ChatRoomStatusReason` raw 값
  let statusReason: String?
  /// `ProposalStatus` raw 값
  let proposalStatus: String
  /// `OfferStatus` raw 값
  let offerStatus: String
  /// `BlockStatus` raw 값 (받는 사람 기준)
  let blockStatus: String
  let version: Int64

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case status
    case statusReason
    case proposalStatus
    case offerStatus
    case blockStatus
    case version
  }
}

/// `chat.read.updated` — 상대가 읽은 위치 (서버: `ChatReadUpdatedEvent`)
struct ChatReadUpdatedEventDTO: Decodable {
  let roomID: Int64
  let lastReadSeq: Int64
  let version: Int64

  enum CodingKeys: String, CodingKey {
    case roomID = "roomId"
    case lastReadSeq
    case version
  }
}

/// `chat.unread.updated` — 내 안읽음 수 (서버: `ChatUnreadUpdatedEvent`)
struct ChatUnreadUpdatedEventDTO: Decodable {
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
    guard let envelope = try? decoder.decode(ChatRealtimeEventEnvelopeDTO.self, from: data) else {
      return nil
    }
    do {
      switch envelope.type {
      case "chat.message.created":
        let dto = try decoder.decode(ChatMessageCreatedEventDTO.self, from: data)
        return .messageCreated(roomID: dto.roomID, message: dto.message.toDomain(myUserID: myUserID))
      case "chat.room.updated":
        let dto = try decoder.decode(ChatRoomUpdatedEventDTO.self, from: data)
        // TODO: statusReason — UI 반영 시 엔티티에 추가 (REST 와 같음)
        return .roomUpdated(ChatRoomStateUpdate(
          roomID: dto.roomID,
          status: ChatRoomStatus(rawValue: dto.status) ?? .closed,
          proposalStatus: ProposalStatus(rawValue: dto.proposalStatus) ?? .cancelled,
          offerStatus: OfferStatus(rawValue: dto.offerStatus) ?? .cancelled,
          blockStatus: BlockStatus(rawValue: dto.blockStatus) ?? .blockedByPartner,
          version: dto.version
        ))
      case "chat.read.updated":
        let dto = try decoder.decode(ChatReadUpdatedEventDTO.self, from: data)
        return .readUpdated(roomID: dto.roomID, lastReadSeq: dto.lastReadSeq, version: dto.version)
      case "chat.unread.updated":
        let dto = try decoder.decode(ChatUnreadUpdatedEventDTO.self, from: data)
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
