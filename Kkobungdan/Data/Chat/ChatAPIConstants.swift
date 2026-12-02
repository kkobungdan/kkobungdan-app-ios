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
}
