//
//  ChatListViewModelTests.swift
//  KkobungdanTests
//
//  채팅 목록은 서버가 준 순서를 그대로 쓰고, 필터(전체 · 안 읽음 · 진행중)만 고른다.
//  '진행중' = 대화방 status ACTIVE (decisions/0001-chat-display-state.md).
//  다음 페이지는 nextCursor 로 이어 붙이고, 헤더 · 탭 배지는 서버 안읽음 합계(unread-count)다.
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

    private var repository: FakeChatRepository!

    override func setUp() {
        super.setUp()
        repository = FakeChatRepository()
    }

    override func tearDown() {
        repository = nil
        super.tearDown()
    }

    private func makeViewModel() -> ChatListViewModel {
        ChatListViewModel(
            fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: repository),
            fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase(repository: repository),
            markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: repository)
        )
    }

    private func loadedViewModel(rooms: [ChatRoom]) async -> ChatListViewModel {
        repository.rooms = rooms
        let viewModel = makeViewModel()
        await viewModel.load()
        return viewModel
    }

    private func loadedViewModel(firstPage: [ChatRoom], nextCursor: String?) async -> ChatListViewModel {
        repository.firstRoomPage = ChatRoomPage(rooms: firstPage, nextCursor: nextCursor)
        let viewModel = makeViewModel()
        await viewModel.load()
        return viewModel
    }

    // MARK: - 페이지

    func test_마지막_방이_보이면_nextCursor_로_다음_페이지를_붙인다() async {
        repository.roomPages["c2"] = ChatRoomPage(rooms: [room(id: 3, status: .active)], nextCursor: nil)
        let viewModel = await loadedViewModel(
            firstPage: [room(id: 1, status: .active), room(id: 2, status: .closed)], nextCursor: "c2"
        )

        await viewModel.loadMoreIfNeeded(currentRoomID: 2)

        XCTAssertEqual(viewModel.rooms.map(\.id), [1, 2, 3])
        XCTAssertEqual(repository.requestedCursors, [nil, "c2"])
    }

    func test_다음_페이지에_이미_있는_방은_한_번만_보인다() async {
        repository.roomPages["c2"] = ChatRoomPage(
            rooms: [room(id: 2, status: .closed), room(id: 3, status: .active)], nextCursor: nil
        )
        let viewModel = await loadedViewModel(
            firstPage: [room(id: 1, status: .active), room(id: 2, status: .closed)], nextCursor: "c2"
        )

        await viewModel.loadMoreIfNeeded(currentRoomID: 2)

        XCTAssertEqual(viewModel.rooms.map(\.id), [1, 2, 3])
    }

    func test_nextCursor_가_없거나_마지막_방이_아니면_더_부르지_않는다() async {
        let noMore = await loadedViewModel(firstPage: [room(id: 1, status: .active)], nextCursor: nil)
        await noMore.loadMoreIfNeeded(currentRoomID: 1)
        let notLast = await loadedViewModel(
            firstPage: [room(id: 1, status: .active), room(id: 2, status: .active)], nextCursor: "c2"
        )
        await notLast.loadMoreIfNeeded(currentRoomID: 1)

        XCTAssertFalse(repository.requestedCursors.contains("c2"))
    }

    func test_다음_페이지를_불러오는_중이면_한_번만_부른다() async {
        repository.roomPages["c2"] = ChatRoomPage(rooms: [room(id: 3, status: .active)], nextCursor: nil)
        repository.holdCursor = "c2"
        let viewModel = await loadedViewModel(firstPage: [room(id: 1, status: .active)], nextCursor: "c2")

        let first = Task { await viewModel.loadMoreIfNeeded(currentRoomID: 1) }
        await waitUntilRequested("c2")
        await viewModel.loadMoreIfNeeded(currentRoomID: 1)
        repository.releaseHeldRoomPage()
        await first.value

        XCTAssertEqual(repository.requestedCursors.filter { $0 == "c2" }.count, 1)
        XCTAssertEqual(viewModel.rooms.map(\.id), [1, 3])
    }

    func test_새로고침_중에_끝난_이전_다음_페이지_결과는_버린다() async {
        repository.roomPages["c2"] = ChatRoomPage(rooms: [room(id: 3, status: .active)], nextCursor: nil)
        repository.holdCursor = "c2"
        let viewModel = await loadedViewModel(firstPage: [room(id: 1, status: .active)], nextCursor: "c2")

        let more = Task { await viewModel.loadMoreIfNeeded(currentRoomID: 1) }
        await waitUntilRequested("c2")
        repository.firstRoomPage = ChatRoomPage(rooms: [room(id: 9, status: .active)], nextCursor: nil)
        await viewModel.load()
        repository.releaseHeldRoomPage()
        await more.value

        XCTAssertEqual(viewModel.rooms.map(\.id), [9])
    }

    /// 다음 페이지 요청이 나갈 때까지 기다린다. 끝없이 기다리지 않게 횟수를 제한한다.
    private func waitUntilRequested(_ cursor: String, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 1000 where !repository.requestedCursors.contains(cursor) {
            await Task.yield()
        }
        if !repository.requestedCursors.contains(cursor) {
            XCTFail("\(cursor) 페이지 요청이 나가지 않았다", file: file, line: line)
        }
    }

    // MARK: - 안읽음

    func test_헤더_배지는_목록_합산이_아니라_unread_count_값이다() async {
        repository.unreadTotal = 7

        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active, unread: 1)])

        XCTAssertEqual(viewModel.unreadCount, 7)
    }

    func test_안읽음_수를_받기_전이나_실패하면_앱_배지용_값은_nil_이다() async {
        repository.unreadError = RepositoryError.network
        let failed = await loadedViewModel(rooms: [])
        XCTAssertNil(failed.loadedUnreadCount)

        repository.unreadError = nil
        repository.unreadTotal = 5
        await failed.refreshUnreadCount()
        XCTAssertEqual(failed.loadedUnreadCount, 5)

        repository.unreadError = RepositoryError.network
        await failed.refreshUnreadCount()
        XCTAssertEqual(failed.loadedUnreadCount, 5, "한 번 받은 뒤 실패하면 마지막으로 받은 값을 유지한다")
    }

    func test_전체_읽음_후_응답_합계로_배지를_바꾼다() async {
        repository.unreadTotal = 7
        repository.markAllResult = 2
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active, unread: 7)])

        await viewModel.markAllAsRead()

        XCTAssertEqual(repository.markAllAsReadCount, 1)
        XCTAssertEqual(viewModel.unreadCount, 2)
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
