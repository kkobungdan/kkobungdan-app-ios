//
//  OfferDetailResponseDTO.swift
//  Kkobungdan
//
//  Created by 김가희 on 5/19/26.
//
//  `GET /v1/offer/{id}` (제안 상세) 응답 DTO. (서버: `OfferDetailResponse`)
//  목록(`OfferSummaryResponse`)·액션(`OfferResponse`)과 스키마가 달라 별도 타입으로 분리한다.
//

import Foundation

struct OfferDetailResponseDTO: Decodable {
  let id: Int64
  let proposalID: Int64
  let ordererID: String
  let ordererName: String
  let ordererLevel: Int
  let runnerID: String
  let runnerName: String
  let runnerLevel: Int
  let status: String
  let acceptedAt: String?
  let runnerConfirmedAt: String?
  let ordererConfirmedAt: String?
  let disputedAt: String?
  let resolvedAt: String?
  let openChatURL: String?
  let createdAt: String
  /// 이 지원의 대화방 ID. 지원할 때 만들어져 항상 있지만, 서버 스펙상 데이터 이상이면 null.
  let chatRoomID: Int64?

  enum CodingKeys: String, CodingKey {
    case id
    case proposalID = "proposalId"
    case ordererID = "ordererId"
    case ordererName
    case ordererLevel
    case runnerID = "runnerId"
    case runnerName
    case runnerLevel
    case status
    case acceptedAt
    case runnerConfirmedAt
    case ordererConfirmedAt
    case disputedAt
    case resolvedAt
    case openChatURL = "openChatUrl"
    case createdAt
    case chatRoomID = "chatRoomId"
  }
}

extension OfferDetailResponseDTO {
  func toDomain() -> OfferDetail {
    // TODO: ordererID, ordererName, ordererLevel, runnerLevel, acceptedAt, runnerConfirmedAt, ordererConfirmedAt, disputedAt, resolvedAt, chatRoomID — UI 반영 시 OfferDetail 엔티티에 추가
    // openChatURL: 카카오 오픈채팅 대신 앱 채팅을 쓰므로 매핑하지 않는다 (서버 필드 제거 시 DTO 에서도 삭제)
    OfferDetail(
      id: id,
      proposalID: proposalID,
      runnerID: runnerID,
      runnerName: runnerName,
      status: OfferStatus(rawValue: status) ?? .waiting,
      createdAt: DateFormatters.parse(createdAt)
    )
  }
}
