//
//  FakeBlockRepository.swift
//  KkobungdanTests
//
//  차단 VM 테스트용 가짜 저장소. 받은 호출을 기록하고, 정한 오류로 실패한다.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

final class FakeBlockRepository: BlockRepositoryProtocol, @unchecked Sendable {
    var error: Error?
    private(set) var blockedUserIDs: [String] = []
    private(set) var unblockedUserIDs: [String] = []

    func block(userID: String) async throws {
        blockedUserIDs.append(userID)
        if let error { throw error }
    }

    func unblock(userID: String) async throws {
        unblockedUserIDs.append(userID)
        if let error { throw error }
    }
}
