//
//  ChatAPIConstants.swift
//  Kkobungdan
//

import Foundation

enum ChatAPIConstants {
  /// 채팅 목록 한 페이지 크기. 서버 최대값(50) — 관련 대화를 목록에서 거르는 동안 누락을 줄인다.
  static let roomPageSize = 50
  /// 최근 · 이전 메시지 한 페이지 크기 (서버 고정값).
  static let messagePageSize = 30
  /// afterSeq 조회가 한 번에 주는 최대 개수 (서버 고정값). 이만큼 오면 이어서 부른다.
  static let afterPageSize = 100

  // MARK: - WebSocket (docs/API/chat-websocket.md)

  /// 실시간 연결 경로. 호스트는 REST 와 같고 scheme 만 ws(s) 다.
  static let socketPath = "/v1/chat/ws"
  /// 다시 연결 간격의 최댓값. 1 → 2 → 4 … 초로 늘리다 여기서 멈춘다.
  static let socketMaxBackoff: TimeInterval = 30
  /// 이 시간 동안 아무 프레임도 없으면 끊긴 것으로 본다. 서버 ping 이 30초마다 오므로 두 번 놓친 뒤다.
  static let socketIdleTimeout: TimeInterval = 70
  /// 연결 중 토큰이 만료되면 서버가 닫는 close code.
  static let socketUnauthorizedCloseCode = 4401
  /// 연결할 때 토큰이 없거나 만료 · 잘못되면 핸드셰이크가 받는 HTTP 상태.
  static let socketUnauthorizedStatusCode = 403
}
