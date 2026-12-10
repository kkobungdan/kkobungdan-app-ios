//
//  ChatRoomListItemResponseDTO.swift
//  Kkobungdan
//
//  채팅 목록의 대화방 한 개. (서버: `ChatRoomListItemResponse`)
//

import Foundation

struct ChatRoomListItemResponseDTO: Decodable {
  let id: Int64
  let proposalID: Int64
  let offerID: Int64
  let proposalTitle: String
  /// `ChatRole` raw 값
  let myRole: String
  let partnerID: String
  let partnerName: String
  let lastMessage: ChatLastMessageResponseDTO?
  let lastMessageAt: String?
  let unreadCount: Int
  /// `ChatRoomStatus` raw 값
  let status: String
  /// `ChatRoomStatusReason` raw 값
  let statusReason: String?
  /// `ProposalStatus` raw 값
  let proposalStatus: String
  /// `OfferStatus` raw 값
  let offerStatus: String
  /// `BlockStatus` raw 값
  let blockStatus: String
  let isPinned: Bool
  let isMuted: Bool
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case proposalID = "proposalId"
    case offerID = "offerId"
    case proposalTitle
    case myRole
    case partnerID = "partnerId"
    case partnerName
    case lastMessage
    case lastMessageAt
    case unreadCount
    case status
    case statusReason
    case proposalStatus
    case offerStatus
    case blockStatus
    case isPinned
    case isMuted
    case createdAt
  }
}

extension ChatRoomListItemResponseDTO {
  /// 모르는 enum 값 하나로 목록 전체가 깨지지 않게 기본값으로 받는다 (대화방 상태는 전송 불가 쪽).
  func toDomain() -> ChatRoom {
    // TODO: partnerID, statusReason, blockStatus, createdAt, lastMessage.id · seq · type · senderID — UI 반영 시 엔티티에 추가
    ChatRoom(
      id: id,
      proposalID: proposalID,
      offerID: offerID,
      proposalTitle: proposalTitle,
      myRole: ChatRole(rawValue: myRole) ?? .runner,
      partnerName: partnerName,
      lastMessage: lastMessage?.content,
      lastMessageAt: lastMessageAt.map(DateFormatters.parse),
      unreadCount: unreadCount,
      status: ChatRoomStatus(rawValue: status) ?? .closed,
      proposalStatus: ProposalStatus(rawValue: proposalStatus) ?? .cancelled,
      offerStatus: OfferStatus(rawValue: offerStatus) ?? .cancelled,
      isPinned: isPinned,
      isMuted: isMuted
    )
  }
}
