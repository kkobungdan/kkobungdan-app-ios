//
//  ActivityStatusBadgeTests.swift
//  KkobungdanTests
//
//  요청 · 지원 상태 → 배지 규칙을 고정한다. 요청 목록 · 상세 · 활동 탭 · 채팅이 모두 이 규칙을 쓴다.
//   - 요청 상태: 미입금 · 대기중 · (지원 도착 시) 대기중 + 새로운 지원 도착 · 진행중 · 완료 · 분쟁중 · 취소
//   - 지원 상태: 대기중 · 진행중 · 완료 · 분쟁중 · 취소 (지원 상태가 있으면 요청 상태보다 우선)
//

@testable import Kkobungdan
import XCTest

final class ActivityStatusBadgeTests: XCTestCase {
    private let proposalCases: [(ProposalStatus, [String])] = [
        (.holding, ["미입금"]),
        (.posted, ["대기중"]),
        (.offered, ["대기중", "새로운 지원 도착"]),
        (.matched, ["진행중"]),
        (.orderCompleted, ["진행중"]),
        (.allCompleted, ["완료"]),
        (.disputed, ["분쟁중"]),
        (.cancelled, ["취소"]),
        (.refundPending, ["취소"]),
        (.refunded, ["취소"]),
        (.reported, ["취소"])
    ]

    private let offerCases: [(OfferStatus, String)] = [
        (.waiting, "대기중"),
        (.accepted, "진행중"),
        (.runnerCompleted, "진행중"),
        (.allCompleted, "완료"),
        (.disputed, "분쟁중"),
        (.rejected, "취소"),
        (.cancelled, "취소")
    ]

    func test_모든_요청_상태를_케이스로_다룬다() {
        XCTAssertEqual(Set(proposalCases.map(\.0.rawValue)), Set(ProposalStatus.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(offerCases.map(\.0.rawValue)), Set(OfferStatus.allCases.map(\.rawValue)))
    }

    func test_요청_상태로_배지를_정한다() {
        for (status, expected) in proposalCases {
            XCTAssertEqual(ActivityStatusBadge.badges(proposalStatus: status).map(\.text), expected, "\(status)")
        }
    }

    func test_지원_상태로_배지를_정한다() {
        for (status, expected) in offerCases {
            XCTAssertEqual(ActivityStatusBadge.badge(offerStatus: status).text, expected, "\(status)")
        }
    }

    func test_채팅은_요청_상태와_관계없이_지원_상태로_배지를_정한다() {
        for (status, expected) in offerCases {
            for proposalStatus in [ProposalStatus.offered, .matched, .refunded] {
                let room = ChatRoom(
                    id: 1, proposalID: 1, offerID: 1, proposalTitle: "", myRole: .runner, partnerName: "",
                    lastMessage: nil, lastMessageAt: nil, unreadCount: 0, status: .active,
                    proposalStatus: proposalStatus, offerStatus: status, isPinned: false, isMuted: false
                )
                XCTAssertEqual(room.badge.text, expected, "\(proposalStatus) · \(status)")
            }
        }
    }
}
