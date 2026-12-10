//
//  ChatRoomDetailResponseDTO.swift
//  Kkobungdan
//
//  `GET /v1/chat-room/{room_id}` (채팅방 상세) 응답 DTO. (서버: `ChatRoomDetailResponse`)
//

import Foundation

struct ChatRoomDetailResponseDTO: Decodable {
  let id: Int64
  let proposalID: Int64
  let offerID: Int64
  let proposalTitle: String
  let errandFee: Int
  let deadline: String
  /// `ChatRole` raw 값
  let myRole: String
  let partnerID: String
  let partnerName: String
  /// `ChatRoomStatus` raw 값
  let status: String
  /// `ChatRoomStatusReason` raw 값
  let statusReason: String?
  /// `ProposalStatus` raw 값
  let proposalStatus: String
  /// `OfferStatus` raw 값
  let offerStatus: String
  let lastSeq: Int64
  let myLastReadSeq: Int64
  let partnerLastReadSeq: Int64
  let version: Int64
  let isPinned: Bool
  let isMuted: Bool
  /// `BlockStatus` raw 값
  let blockStatus: String
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case proposalID = "proposalId"
    case offerID = "offerId"
    case proposalTitle
    case errandFee
    case deadline
    case myRole
    case partnerID = "partnerId"
    case partnerName
    case status
    case statusReason
    case proposalStatus
    case offerStatus
    case lastSeq
    case myLastReadSeq
    case partnerLastReadSeq
    case version
    case isPinned
    case isMuted
    case blockStatus
    case createdAt
  }
}

extension ChatRoomDetailResponseDTO {
  func toDomain() -> ChatRoomDetail {
    // TODO: statusReason, lastSeq, createdAt — UI 반영 시 엔티티에 추가
    ChatRoomDetail(
      id: id,
      proposalID: proposalID,
      offerID: offerID,
      proposalTitle: proposalTitle,
      myRole: ChatRole(rawValue: myRole) ?? .runner,
      partnerID: partnerID,
      partnerName: partnerName,
      status: ChatRoomStatus(rawValue: status) ?? .closed,
      proposalStatus: ProposalStatus(rawValue: proposalStatus) ?? .cancelled,
      offerStatus: OfferStatus(rawValue: offerStatus) ?? .cancelled,
      myLastReadSeq: myLastReadSeq,
      partnerLastReadSeq: partnerLastReadSeq,
      version: version,
      isPinned: isPinned,
      isMuted: isMuted,
      // 모르는 차단 값은 전송 불가 쪽으로 본다 (대화방 상태의 모르는 값 → closed 와 같은 관례)
      blockStatus: BlockStatus(rawValue: blockStatus) ?? .blockedByPartner,
      errandFee: errandFee,
      deadline: DateFormatters.parse(deadline)
    )
  }
}
