//
//  CreateOfferBody.swift
//  Kkobungdan
//
//  Created by 김가희 on 6/19/26.
//
//  `POST /v1/offer` (러너 제안 등록) 요청 바디. (서버: `OfferCreate`)
//

import Foundation

struct CreateOfferBody: Encodable {
  let proposalID: Int64
  /// 꼬붕의 첫 인사. 서버가 대화방에 꼬붕의 일반 채팅으로 저장한다. 공백만 불가 · 화면 글자 기준 500자 이하.
  let greeting: String

  enum CodingKeys: String, CodingKey {
    case proposalID = "proposalId"
    case greeting
  }
}
