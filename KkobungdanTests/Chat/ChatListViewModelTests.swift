//
//  ChatListViewModelTests.swift
//  KkobungdanTests
//
//  채팅 목록은 서버가 준 순서를 그대로 쓰고, 필터(전체 · 안 읽음 · 진행중)만 고른다.
//  '진행중' = 대화방 status ACTIVE (decisions/0001-chat-display-state.md).
//  다음 페이지는 nextCursor 로 이어 붙이고, 헤더 · 탭 배지는 서버 안읽음 합계(unread-count)다.
//  실시간 사건(WebSocket): 새 메시지는 그 방만 바꿔 맨 위로(서버 정렬 '마지막 채팅 최신순'과 같다), 목록에 없는 방이면
//  첫 페이지를 다시 받는다. 안읽음 · 방 상태는 서버 값을 그대로 넣고, 연결되면 놓친 것을 REST 로 다시 받는다.
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ChatListViewModelTests: XCTestCase {
    private func room(id: Int64, status: ChatRoomStatus, unread: Int = 0, isPinned: Bool = false) -> ChatRoom {
        ChatRoom(
            id: id, proposalID: 1, offerID: id + 100, proposalTitle: "요청 \(id)", myRole: .runner,
            partnerName: "상대", lastMessage: nil, lastMessageAt: nil, unreadCount: unread,
            status: status, proposalStatus: .matched, offerStatus: .accepted,
            isPinned: isPinned, isMuted: false
        )
    }

    private var repository: FakeChatRepository!
    private var realtime: FakeChatRealtimeRepository!

    override func setUp() {
        super.setUp()
        repository = FakeChatRepository()
        realtime = FakeChatRealtimeRepository()
    }

    override func tearDown() {
        repository = nil
        realtime = nil
        super.tearDown()
    }

    private func makeViewModel() -> ChatListViewModel {
        ChatListViewModel(
            fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: repository),
            fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase(repository: repository),
            markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: repository),
            observeChatEventsUseCase: ObserveChatEventsUseCase(repository: realtime),
            startChatRealtimeUseCase: StartChatRealtimeUseCase(repository: realtime),
            stopChatRealtimeUseCase: StopChatRealtimeUseCase(repository: realtime)
        )
    }

    private func message(_ id: Int64, _ text: String) -> ChatMessage {
        ChatMessage(id: id, seq: id, sender: .counterpart, text: text, sentAt: Date(timeIntervalSince1970: Double(id)))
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

    // MARK: - 실시간

    func test_새_메시지가_오면_그_방의_마지막_메시지와_시각을_바꾸고_맨_위로_올린다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active), room(id: 2, status: .active)])

        await viewModel.handle(.messageCreated(roomID: 2, message: message(9, "도착했어요")))

        XCTAssertEqual(viewModel.rooms.map(\.id), [2, 1])
        XCTAssertEqual(viewModel.rooms.first?.lastMessage, "도착했어요")
        XCTAssertEqual(viewModel.rooms.first?.lastMessageAt, Date(timeIntervalSince1970: 9))
        XCTAssertEqual(repository.requestedCursors, [nil], "목록에 있는 방이면 다시 받지 않는다")
    }

    func test_고정_안_한_방에_새_메시지가_오면_고정한_방들_바로_아래로_올린다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 1, status: .active, isPinned: true),
            room(id: 2, status: .active, isPinned: true),
            room(id: 3, status: .active),
            room(id: 4, status: .active)
        ])

        await viewModel.handle(.messageCreated(roomID: 4, message: message(9, "도착했어요")))

        XCTAssertEqual(viewModel.rooms.map(\.id), [1, 2, 4, 3])
    }

    func test_고정한_방에_새_메시지가_오면_맨_위로_올린다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 1, status: .active, isPinned: true),
            room(id: 2, status: .active, isPinned: true),
            room(id: 3, status: .active)
        ])

        await viewModel.handle(.messageCreated(roomID: 2, message: message(9, "도착했어요")))

        XCTAssertEqual(viewModel.rooms.map(\.id), [2, 1, 3])
    }

    func test_목록에_없는_방의_새_메시지면_첫_페이지를_다시_받는다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active)])
        repository.rooms = [room(id: 3, status: .active), room(id: 1, status: .active)]

        await viewModel.handle(.messageCreated(roomID: 3, message: message(1, "안녕하세요")))

        XCTAssertEqual(repository.requestedCursors, [nil, nil])
        XCTAssertEqual(viewModel.rooms.map(\.id), [3, 1])
    }

    func test_안읽음_사건이면_그_방_안읽음과_전체_합계를_바꾼다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active, unread: 0)])

        await viewModel.handle(.unreadUpdated(roomID: 1, unreadCount: 3, totalUnreadCount: 7))

        XCTAssertEqual(viewModel.rooms.first?.unreadCount, 3)
        XCTAssertEqual(viewModel.unreadCount, 7)
        XCTAssertEqual(viewModel.loadedUnreadCount, 7)
    }

    func test_방_상태_사건이면_그_방의_전송_가능_여부와_의뢰_지원_상태를_바꾼다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active)])

        await viewModel.handle(.roomUpdated(ChatRoomStateUpdate(
            roomID: 1, status: .closed, proposalStatus: .allCompleted, offerStatus: .allCompleted, blockStatus: .none, version: 3
        )))

        XCTAssertEqual(viewModel.rooms.first?.status, .closed)
        XCTAssertEqual(viewModel.rooms.first?.proposalStatus, .allCompleted)
        XCTAssertEqual(viewModel.rooms.first?.offerStatus, .allCompleted)
    }

    func test_연결되면_목록과_안읽음을_다시_받는다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active)])
        repository.unreadTotal = 4

        await viewModel.handle(.connected)

        XCTAssertEqual(repository.requestedCursors, [nil, nil])
        XCTAssertEqual(viewModel.unreadCount, 4)
    }

    func test_구독하면_실시간_사건을_받아_반영한다() async {
        let viewModel = await loadedViewModel(rooms: [room(id: 1, status: .active)])
        let observing = Task { await viewModel.observeEvents() }
        for _ in 0 ..< 1000 where realtime.subscriberCount == 0 {
            await Task.yield()
        }

        realtime.send(.unreadUpdated(roomID: 1, unreadCount: 2, totalUnreadCount: 2))
        realtime.finish()
        await observing.value

        XCTAssertEqual(viewModel.unreadCount, 2)
    }

    func test_실시간_연결을_열고_닫는다() async {
        let viewModel = makeViewModel()

        await viewModel.startRealtime()
        await viewModel.stopRealtime()

        XCTAssertEqual(realtime.startCount, 1)
        XCTAssertEqual(realtime.stopCount, 1)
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

    func test_안읽음_필터는_안읽은_메시지가_있는_대화방만_보여준다() async {
        let viewModel = await loadedViewModel(rooms: [
            room(id: 1, status: .closed, unread: 2), room(id: 2, status: .active), room(id: 3, status: .active, unread: 1)
        ])

        viewModel.filter = .unread

        XCTAssertEqual(viewModel.filteredRooms.map(\.id), [1, 3])
    }
}
