//
//  Offer.swift
//  Kkobungdan
//
//  Created by 김가희 on 4/22/26.
//

import Foundation

struct Offer: Equatable, Identifiable {
  let id: Int64
  let proposalID: Int64
  let runnerID: String
  let runnerName: String
  let runnerLevel: Int
  let status: OfferStatus
  let createdAt: Date
  /// 이 지원의 대화방 ID (지원 ID 와 다르다). 서버가 null 을 주면 nil — 대화방으로 갈 수 없다.
  let chatRoomID: Int64?
}
