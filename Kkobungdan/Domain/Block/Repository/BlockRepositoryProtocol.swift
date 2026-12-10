//
//  BlockRepositoryProtocol.swift
//  Kkobungdan
//

import Foundation

/// 사용자 차단. 한쪽이라도 차단하면 두 사람 사이의 모든 대화방에서 양쪽 모두 채팅을 보낼 수 없고,
/// 새 지원 · 대기 지원 매칭이 거부된다. 대화방 · 요청 · 지원은 숨기지 않는다. 상대에게 알리지 않는다.
protocol BlockRepositoryProtocol: Sendable {
  /// 차단. 이미 차단했어도 성공한다. `POST /v1/user/{user_id}/block`
  func block(userID: String) async throws
  /// 내가 한 차단 해제. 상대가 나를 차단했다면 그 차단은 그대로다. `DELETE /v1/user/{user_id}/block`
  func unblock(userID: String) async throws
}
