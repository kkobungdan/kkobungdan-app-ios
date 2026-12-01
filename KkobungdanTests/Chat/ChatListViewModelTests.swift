//
//  ChatListViewModelTests.swift
//  KkobungdanTests
//
//  채팅 목록은 서버가 준 순서를 그대로 쓰고, 필터(전체 · 안 읽음 · 진행중)만 고른다.
//  '진행중' = 대화방 status ACTIVE (decisions/0001-chat-display-state.md).
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ChatListViewModelTests: XCTestCase {
    private func room(id: Int64, status: ChatRoomStatus, unread: Int = 0) -> ChatRoom {
        ChatRoom(
            id: id, proposalID: 1, offerID: id + 100, proposalTitle: "요청 \(id)", myRole: .runner,
            partnerName: "상대", lastMessage: nil, lastMessageAt: nil, unreadCount: unread,
            status: status, proposalStatus: .matched, offerStatus: .accepted
        )
    }

    private func loadedViewModel(rooms: [ChatRoom]) async -> ChatListViewModel {
        let repository = FakeChatRepository()
        repository.rooms = rooms
        let viewModel = ChatListViewModel(
            fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: repository),
            markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: repository)
        )
        await viewModel.load()
        return viewModel
    }

    func test_목록은_서버가_준_순서_그대로다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 3, status: .closed), room(id: 1, status: .active), room(id: 2, status: .inactive)
        ])

        XCTAssertEqual(viewModel.filteredRooms.map(\.id), [3, 1, 2])
    }

    func test_진행중_필터는_ACTIVE_대화방만_순서대로_보여준다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 3, status: .active), room(id: 1, status: .closed),
            room(id: 2, status: .inactive), room(id: 4, status: .active)
        ])

        viewModel.filter = .inProgress

        XCTAssertEqual(viewModel.filteredRooms.map(\.id), [3, 4])
    }

    func test_배지는_수행_기록_카드처럼_지원_상태로_정한다() {
        XCTAssertEqual(
            ActivityStatusBadge.chatBadge(proposalStatus: .offered, offerStatus: .waiting).text, "대기중"
        )
        XCTAssertEqual(
            ActivityStatusBadge.chatBadge(proposalStatus: .orderCompleted, offerStatus: .runnerCompleted).text, "진행중"
        )
        XCTAssertEqual(
            ActivityStatusBadge.chatBadge(proposalStatus: .allCompleted, offerStatus: .allCompleted).text, "완료"
        )
        XCTAssertEqual(
            ActivityStatusBadge.chatBadge(proposalStatus: .disputed, offerStatus: .disputed).text, "분쟁중"
        )
        XCTAssertEqual(
            ActivityStatusBadge.chatBadge(proposalStatus: .matched, offerStatus: .rejected).text, "취소"
        )
    }

    func test_안읽음_필터는_안읽은_메시지가_있는_대화방만_보여준다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 1, status: .closed, unread: 2), room(id: 2, status: .active), room(id: 3, status: .active, unread: 1)
        ])

        viewModel.filter = .unread

        XCTAssertEqual(viewModel.filteredRooms.map(\.id), [1, 3])
    }
}
