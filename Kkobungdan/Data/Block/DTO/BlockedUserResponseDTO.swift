//
//  BlockedUserResponseDTO.swift
//  Kkobungdan
//
//  내가 차단한 사용자. `POST /v1/user/{user_id}/block` 응답 (차단 목록 `GET /v1/user/blocks` 의 항목과 같다).
//  앱은 아직 성공 여부만 본다 — 차단 목록 화면은 docs/TechDebt.md. (서버: `BlockedUserResponse`)
//

import Foundation

struct BlockedUserResponseDTO: Decodable {
  let userID: String
  /// 탈퇴했으면 "탈퇴한 사용자"
  let name: String
  /// 처음 차단한 시각. 다시 차단해도 바뀌지 않는다.
  let blockedAt: String

  enum CodingKeys: String, CodingKey {
    case userID = "userId"
    case name
    case blockedAt
  }
}
