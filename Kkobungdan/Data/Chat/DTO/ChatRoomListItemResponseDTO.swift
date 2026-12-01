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
    case createdAt
  }
}
