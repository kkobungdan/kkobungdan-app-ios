//
//  FakeReportRepository.swift
//  KkobungdanTests
//
//  신고 VM 테스트용 가짜 저장소. 게시글 · 대화 신고 호출을 따로 기록한다.
//  테스트가 한 스레드에서 순서대로 부르므로 `@unchecked Sendable` 로 둔다 (테스트 대역 전용).
//

@testable import Kkobungdan
import Foundation

final class FakeReportRepository: ReportRepositoryProtocol, @unchecked Sendable {
    var proposalReasons: [ReportReason] = []
    var chatReasons: [ReportReason] = []
    var submitError: Error?
    private(set) var proposalReports: [(proposalID: Int64, reasonQuestionID: Int64, detailReason: String?)] = []
    private(set) var chatReports: [(roomID: Int64, reasonQuestionID: Int64, detailReason: String?)] = []

    func fetchReasons() async throws -> [ReportReason] {
        proposalReasons
    }

    func submitReport(proposalID: Int64, reasonQuestionID: Int64, detailReason: String?) async throws {
        proposalReports.append((proposalID, reasonQuestionID, detailReason))
        if let submitError { throw submitError }
    }

    func fetchChatReasons() async throws -> [ReportReason] {
        chatReasons
    }

    func submitChatReport(roomID: Int64, reasonQuestionID: Int64, detailReason: String?) async throws {
        chatReports.append((roomID, reasonQuestionID, detailReason))
        if let submitError { throw submitError }
    }
}
