//
//  FakeSettlementRepository.swift
//  KkobungdanTests
//
//  정산 계좌 조회 결과(있음 · 없음 · 실패)를 테스트가 정하는 가짜 저장소.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

final class FakeSettlementRepository: SettlementRepositoryProtocol, @unchecked Sendable {
    var account: SettlementAccount?
    var fetchError: Error?

    func fetchAccount() async throws -> SettlementAccount? {
        if let fetchError { throw fetchError }
        return account
    }

    func fetchBankNames() async throws -> [String] { [] }

    func saveAccount(bankName: String, accountNumber: String, accountHolder: String) async throws -> SettlementAccount {
        let saved = SettlementAccount(
            bankName: bankName, maskedAccountNumber: accountNumber, accountHolder: accountHolder, updatedAt: Date()
        )
        account = saved
        return saved
    }
}
