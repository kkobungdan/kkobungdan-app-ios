//
//  ChatRoomViewModelTests.swift
//  KkobungdanTests
//
//  채팅방 하단 안내 · 버튼 · 입력창 규칙(decisions/0001-chat-display-state.md)과
//  대화방 ID ≠ 지원 ID (액션은 offerID 로 호출) · 요약(수행비 · 마감)은 대화방 상세 값을 고정한다.
//  메시지: 이전 페이지(beforeSeq) · 새 메시지(afterSeq) 병합, 읽음(뒤로만 · 중복 없음),
//  전송 멱등(실패 메시지는 같은 전송 ID 로 재시도) · 500자 제한.
//  실시간(WebSocket, docs/API/chat-websocket.md): 이 방의 새 메시지는 다음 seq 면 붙이고 건너뛰면 재조회,
//  방 상태 · 상대 읽음은 version 이 대화방 상세보다 작으면 버린다, 다시 연결되면 상세 · 새 메시지를 다시 받는다.
//  메뉴: 상단 고정 · 알림 끄기(실패하면 값 유지), 차단 · 해제(상대 사용자 ID 로 부르고 상세를 다시 받는다),
//  차단 상태면 입력을 막는다 (실시간 chat.room.updated 의 blockStatus 포함).
//

@testable import Kkobungdan
import XCTest

// 시나리오가 쌓여 클래스 본문이 길다. 길이 제한 때문에 extension 으로 쪼개지 않으려고 이 클래스만 끈다.
@MainActor
// swiftlint:disable:next type_body_length
final class ChatRoomViewModelTests: XCTestCase {
    private var chat: FakeChatRepository!
    private var offer: FakeOfferRepository!
    private var proposal: FakeProposalRepository!
    private var realtime: FakeChatRealtimeRepository!
    private var block: FakeBlockRepository!

    override func setUp() {
        super.setUp()
        block = FakeBlockRepository()
        chat = FakeChatRepository()
        offer = FakeOfferRepository()
        proposal = FakeProposalRepository()
        realtime = FakeChatRealtimeRepository()
    }

    override func tearDown() {
        chat = nil
        offer = nil
        proposal = nil
        realtime = nil
        block = nil
        super.tearDown()
    }

    private func detail(
        myRole: ChatRole,
        status: ChatRoomStatus = .active,
        proposalStatus: ProposalStatus = .matched,
        offerStatus: OfferStatus,
        myLastReadSeq: Int64 = 0,
        partnerLastReadSeq: Int64 = 0,
        version: Int64 = 0,
        isPinned: Bool = false,
        isMuted: Bool = false,
        blockStatus: BlockStatus = .none,
        errandFee: Int = 5000,
        deadline: Date = Date(timeIntervalSince1970: 1_800_000_000)
    ) -> ChatRoomDetail {
        ChatRoomDetail(
            id: 25, proposalID: 10, offerID: 45, proposalTitle: "약 수령", myRole: myRole,
            partnerID: "u-2", partnerName: "카야잼", status: status, proposalStatus: proposalStatus,
            offerStatus: offerStatus, myLastReadSeq: myLastReadSeq, partnerLastReadSeq: partnerLastReadSeq,
            version: version, isPinned: isPinned, isMuted: isMuted, blockStatus: blockStatus,
            errandFee: errandFee, deadline: deadline
        )
    }

    private func message(_ seq: Int64, _ sender: ChatMessageSender = .counterpart) -> ChatMessage {
        ChatMessage(id: seq, seq: seq, sender: sender, text: "메시지 \(seq)", sentAt: Date(timeIntervalSince1970: Double(seq)))
    }

    private func messages(_ seqs: ClosedRange<Int64>) -> [ChatMessage] {
        seqs.map { message($0) }
    }

    private var active: ChatRoomDetail {
        detail(myRole: .runner, offerStatus: .accepted)
    }

    private func makeViewModel(roomID: Int64) -> ChatRoomViewModel {
        ChatRoomViewModel(
            roomID: roomID,
            fetchChatRoomDetailUseCase: FetchChatRoomDetailUseCase(repository: chat),
            fetchChatMessagesUseCase: FetchChatMessagesUseCase(repository: chat),
            sendChatMessageUseCase: SendChatMessageUseCase(repository: chat),
            markChatRoomReadUseCase: MarkChatRoomReadUseCase(repository: chat),
            cancelOfferUseCase: CancelOfferUseCase(repository: offer),
            acceptOfferUseCase: AcceptOfferUseCase(repository: offer),
            completeDeliveryUseCase: CompleteDeliveryUseCase(repository: offer),
            confirmReceivedUseCase: ConfirmReceivedUseCase(repository: proposal),
            observeChatEventsUseCase: ObserveChatEventsUseCase(repository: realtime),
            setChatRoomPinnedUseCase: SetChatRoomPinnedUseCase(repository: chat),
            setChatRoomMutedUseCase: SetChatRoomMutedUseCase(repository: chat),
            blockUserUseCase: BlockUserUseCase(repository: block),
            unblockUserUseCase: UnblockUserUseCase(repository: block)
        )
    }

    private func loadedViewModel(_ detail: ChatRoomDetail) async -> ChatRoomViewModel {
        chat.detail = detail
        let viewModel = makeViewModel(roomID: detail.id)
        await viewModel.load()
        return viewModel
    }

    // MARK: - 하단 안내 · 버튼

    func test_대기중_꼬붕은_지원_취소_행님은_매칭_버튼을_본다() async {
        let runner = await loadedViewModel(detail(myRole: .runner, proposalStatus: .offered, offerStatus: .waiting))
        let orderer = await loadedViewModel(detail(myRole: .orderer, proposalStatus: .offered, offerStatus: .waiting))

        XCTAssertEqual(runner.bottomAction, .cancelOffer)
        XCTAssertEqual(orderer.bottomAction, .acceptOffer)
    }

    func test_임무_진행_중_내가_완료하기_전이면_임무_수행_완료_버튼을_본다() async {
        let runner = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted))
        let orderer = await loadedViewModel(detail(myRole: .orderer, offerStatus: .accepted))

        XCTAssertEqual(runner.bottomAction, .completeMission)
        XCTAssertEqual(orderer.bottomAction, .completeMission)
    }

    func test_꼬붕만_완료했으면_꼬붕은_버튼이_없고_행님은_완료_버튼을_유지한다() async {
        let runner = await loadedViewModel(detail(myRole: .runner, offerStatus: .runnerCompleted))
        let orderer = await loadedViewModel(detail(myRole: .orderer, offerStatus: .runnerCompleted))

        XCTAssertNil(runner.bottomAction)
        XCTAssertEqual(orderer.bottomAction, .completeMission)
    }

    func test_행님만_완료했으면_행님은_버튼이_없고_꼬붕은_완료_버튼을_유지한다() async {
        let orderer = await loadedViewModel(
            detail(myRole: .orderer, proposalStatus: .orderCompleted, offerStatus: .accepted)
        )
        let runner = await loadedViewModel(
            detail(myRole: .runner, proposalStatus: .orderCompleted, offerStatus: .accepted)
        )

        XCTAssertNil(orderer.bottomAction)
        XCTAssertEqual(runner.bottomAction, .completeMission)
    }

    func test_양쪽_완료면_임무_보기_버튼을_본다() async {
        let viewModel = await loadedViewModel(
            detail(myRole: .runner, status: .closed, proposalStatus: .allCompleted, offerStatus: .allCompleted)
        )

        XCTAssertEqual(viewModel.bottomAction, .viewMission)
    }

    func test_취소_미선정_분쟁이면_버튼이_없다() async {
        for offerStatus in [OfferStatus.cancelled, .rejected, .disputed] {
            let viewModel = await loadedViewModel(detail(myRole: .runner, status: .closed, offerStatus: offerStatus))
            XCTAssertNil(viewModel.bottomAction, "\(offerStatus)")
        }
    }

    // MARK: - 입력창

    func test_대화방이_ACTIVE_일_때만_채팅을_보낼_수_있다() async {
        let active = await loadedViewModel(detail(myRole: .runner, status: .active, offerStatus: .runnerCompleted))
        let inactive = await loadedViewModel(detail(myRole: .runner, status: .inactive, offerStatus: .disputed))
        let closed = await loadedViewModel(detail(myRole: .runner, status: .closed, offerStatus: .cancelled))

        XCTAssertTrue(active.canSendMessage)
        XCTAssertFalse(inactive.canSendMessage)
        XCTAssertFalse(closed.canSendMessage)
    }

    // MARK: - 대화방 ID ≠ 지원 ID

    func test_지원_취소_매칭_꼬붕_완료는_대화방_ID가_아니라_지원_ID로_호출한다() async {
        let runnerWaiting = await loadedViewModel(detail(myRole: .runner, proposalStatus: .offered, offerStatus: .waiting))
        await runnerWaiting.cancelOffer()
        let ordererWaiting = await loadedViewModel(detail(myRole: .orderer, proposalStatus: .offered, offerStatus: .waiting))
        await ordererWaiting.acceptOffer()
        let runnerMatched = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted))
        await runnerMatched.completeMission()

        XCTAssertEqual(offer.cancelledOfferIDs, [45])
        XCTAssertEqual(offer.acceptedOfferIDs, [45])
        XCTAssertEqual(offer.completedOfferIDs, [45])
    }

    func test_행님_완료는_요청_ID로_수령_확인을_부른다() async {
        let viewModel = await loadedViewModel(detail(myRole: .orderer, offerStatus: .accepted))

        await viewModel.completeMission()

        XCTAssertEqual(proposal.confirmedProposalIDs, [10])
    }

    // MARK: - 요약 (수행비 · 마감)

    func test_요약은_대화방_상세의_수행비와_마감을_쓴다() async {
        let deadline = Date(timeIntervalSince1970: 1_900_000_000)

        let viewModel = await loadedViewModel(
            detail(myRole: .runner, offerStatus: .accepted, errandFee: 7000, deadline: deadline)
        )

        XCTAssertEqual(viewModel.room?.errandFee, 7000)
        XCTAssertEqual(viewModel.room?.deadline, deadline)
    }

    // MARK: - 전송

    func test_메시지마다_새_전송_ID를_만들어_보낸다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted))

        viewModel.draft = "첫 번째"
        await viewModel.send()
        viewModel.draft = "두 번째"
        await viewModel.send()

        XCTAssertEqual(chat.sentClientMessageIDs.count, 2)
        XCTAssertFalse(chat.sentClientMessageIDs.contains(""))
        XCTAssertNotEqual(chat.sentClientMessageIDs[0], chat.sentClientMessageIDs[1])
    }

    // MARK: - 읽음

    func test_진입하면_마지막_seq_로_읽음_처리한다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)

        _ = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, myLastReadSeq: 1))

        XCTAssertEqual(chat.readSeqs, [3])
    }

    func test_이미_읽은_seq_이하면_읽음_요청을_보내지_않는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)

        _ = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, myLastReadSeq: 3))

        XCTAssertEqual(chat.readSeqs, [])
    }

    func test_새_메시지_재조회가_겹쳐도_한_번만_부르고_더_큰_seq_만_읽는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, myLastReadSeq: 3))
        chat.afterMessages = messages(4 ... 5)

        async let first: Void = viewModel.refreshNewMessages()
        async let second: Void = viewModel.refreshNewMessages()
        _ = await (first, second)

        XCTAssertEqual(chat.queries.filter { $0 == .after(seq: 3) }.count, 1)
        XCTAssertEqual(chat.readSeqs, [5])
    }

    func test_읽음_요청이_실패하면_다음_기회에_같은_seq_로_다시_보낸다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        chat.readErrors = [RepositoryError.network]
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, myLastReadSeq: 1))

        await viewModel.refreshNewMessages()

        XCTAssertEqual(chat.readSeqs, [3, 3])
    }

    // MARK: - 푸시

    func test_보고_있는_방의_푸시를_받으면_새_메시지를_받는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        chat.afterMessages = messages(4 ... 4)

        await viewModel.handlePush(messageID: 4, seq: 4)

        XCTAssertEqual(chat.queries.last, .after(seq: 3))
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
    }

    func test_첫_로딩_전에_온_푸시는_무시한다() async {
        let viewModel = makeViewModel(roomID: 25)

        await viewModel.handlePush(messageID: 99, seq: 99)

        XCTAssertEqual(chat.queries, [], "진행 중인 첫 로딩이 최신 페이지를 받는다 — 가장 오래된 페이지(after 0)를 받지 않는다")
    }

    func test_푸시_메시지를_이미_가지고_있으면_다시_받지_않는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.handlePush(messageID: 3, seq: 3)

        XCTAssertEqual(chat.queries, [.latest])
    }

    // MARK: - 실시간

    func test_이_방의_다음_seq_새_메시지면_바로_붙이고_읽음_처리한다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.handle(.messageCreated(roomID: 25, message: message(4)))

        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
        XCTAssertEqual(chat.queries, [.latest], "재조회 없이 붙인다")
        XCTAssertEqual(chat.readSeqs, [3, 4])
    }

    func test_새_메시지_seq_가_건너뛰면_빠진_메시지를_다시_받는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        chat.afterMessages = messages(4 ... 6)

        await viewModel.handle(.messageCreated(roomID: 25, message: message(6)))

        XCTAssertEqual(chat.queries.last, .after(seq: 3))
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4, 5, 6])
    }

    func test_다른_방_메시지_이미_가진_메시지_첫_로딩_전_메시지는_무시한다() async {
        let notLoaded = makeViewModel(roomID: 25)
        await notLoaded.handle(.messageCreated(roomID: 25, message: message(9)))
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.handle(.messageCreated(roomID: 99, message: message(4)))
        await viewModel.handle(.messageCreated(roomID: 25, message: message(3)))

        XCTAssertEqual(notLoaded.messages, [])
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3])
        XCTAssertEqual(chat.queries, [.latest], "첫 로딩 전 · 다른 방 · 중복은 재조회하지 않는다")
    }

    func test_내가_보낸_메시지가_오면_붙이되_읽음_요청은_보내지_않는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.handle(.messageCreated(roomID: 25, message: message(4, .me)))

        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
        XCTAssertEqual(chat.readSeqs, [3], "서버는 보낸 채팅까지 읽음으로 본다")
    }

    func test_방_상태_사건은_version_이_상세보다_작지_않을_때만_반영한다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, version: 5))

        await viewModel.handle(.roomUpdated(ChatRoomStateUpdate(
            roomID: 25, status: .closed, proposalStatus: .cancelled, offerStatus: .cancelled, blockStatus: .none, version: 4
        )))
        XCTAssertEqual(viewModel.bottomAction, .completeMission, "옛 version 은 버린다")

        await viewModel.handle(.roomUpdated(ChatRoomStateUpdate(
            roomID: 25, status: .active, proposalStatus: .allCompleted, offerStatus: .allCompleted, blockStatus: .none, version: 6
        )))
        XCTAssertEqual(viewModel.bottomAction, .viewMission)
        XCTAssertEqual(viewModel.room?.version, 6)
    }

    func test_상대가_읽지_않은_내_메시지만_안읽음으로_보고_읽음_사건이_오면_지운다() async {
        chat.latestPage = ChatMessagePage(
            messages: [message(1, .counterpart), message(2, .me), message(3, .me)], hasPrevious: false
        )
        let viewModel = await loadedViewModel(
            detail(myRole: .runner, offerStatus: .accepted, partnerLastReadSeq: 2, version: 5)
        )
        let messages = viewModel.messages

        XCTAssertEqual(messages.map(viewModel.isUnreadByPartner), [false, false, true])

        await viewModel.handle(.readUpdated(roomID: 25, lastReadSeq: 3, version: 4))
        XCTAssertTrue(viewModel.isUnreadByPartner(messages[2]), "옛 version 은 버린다")

        await viewModel.handle(.readUpdated(roomID: 25, lastReadSeq: 3, version: 6))
        XCTAssertEqual(messages.map(viewModel.isUnreadByPartner), [false, false, false])
    }

    func test_다시_연결되면_대화방_상세와_새_메시지를_다시_받는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        let detailCount = chat.fetchDetailCount
        chat.afterMessages = messages(4 ... 4)

        await viewModel.handle(.connected)

        XCTAssertEqual(chat.fetchDetailCount, detailCount + 1)
        XCTAssertEqual(chat.queries.last, .after(seq: 3))
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
    }

    func test_메시지가_없는_방에서도_첫_실시간_메시지를_붙인다() async {
        let viewModel = await loadedViewModel(active)

        await viewModel.handle(.messageCreated(roomID: 25, message: message(1)))

        XCTAssertEqual(viewModel.messages.map(\.seq), [1])
        XCTAssertEqual(chat.queries, [.latest])
    }

    func test_메시지가_없는_방도_다시_연결되면_새_메시지를_다시_받는다() async {
        let viewModel = await loadedViewModel(active)
        chat.afterMessages = messages(1 ... 2)

        await viewModel.handle(.connected)

        XCTAssertEqual(chat.queries.last, .after(seq: 0))
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2])
    }

    func test_다시_받은_상세의_version_이_지금보다_작으면_덮어쓰지_않는다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, version: 5))
        await viewModel.handle(.roomUpdated(ChatRoomStateUpdate(
            roomID: 25, status: .active, proposalStatus: .allCompleted, offerStatus: .allCompleted, blockStatus: .none, version: 7
        )))
        chat.detail = detail(myRole: .runner, offerStatus: .accepted, version: 6)

        await viewModel.handle(.connected)

        XCTAssertEqual(viewModel.bottomAction, .viewMission)
        XCTAssertEqual(viewModel.room?.version, 7)
    }

    func test_구독하면_실시간_사건을_받아_반영한다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        let observing = Task { await viewModel.observeEvents() }
        for _ in 0 ..< 1000 where realtime.subscriberCount == 0 {
            await Task.yield()
        }

        realtime.send(.messageCreated(roomID: 25, message: message(4)))
        realtime.finish()
        await observing.value

        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
    }

    // MARK: - 페이지

    func test_위로_스크롤하면_가장_앞_seq_로_이전_메시지를_앞에_붙인다() async {
        chat.latestPage = ChatMessagePage(messages: messages(31 ... 60), hasPrevious: true)
        chat.beforePages[31] = ChatMessagePage(messages: messages(1 ... 30), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.loadPreviousIfNeeded()

        XCTAssertEqual(viewModel.messages.map(\.seq), Array(1 ... 60))
        XCTAssertFalse(viewModel.hasPrevious)
    }

    func test_액션_뒤에는_불러온_기록을_유지하고_새_메시지만_붙인다() async {
        chat.latestPage = ChatMessagePage(messages: messages(31 ... 60), hasPrevious: true)
        chat.beforePages[31] = ChatMessagePage(messages: messages(1 ... 30), hasPrevious: false)
        let viewModel = await loadedViewModel(detail(myRole: .runner, proposalStatus: .offered, offerStatus: .waiting))
        await viewModel.loadPreviousIfNeeded()
        chat.afterMessages = [message(61, .system)]

        await viewModel.cancelOffer()

        XCTAssertEqual(viewModel.messages.map(\.seq), Array(1 ... 61))
        XCTAssertFalse(viewModel.hasPrevious)
        XCTAssertEqual(chat.queries.filter { $0 == .latest }.count, 1, "액션 뒤에 최근 페이지로 갈아 끼우지 않는다")
        XCTAssertEqual(chat.queries.last, .after(seq: 60))
    }

    func test_hasPrevious_가_false_면_이전_메시지를_부르지_않는다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)

        await viewModel.loadPreviousIfNeeded()

        XCTAssertEqual(chat.queries, [.latest])
    }

    func test_포그라운드로_오면_마지막_seq_뒤를_불러_중복없이_붙인다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        chat.afterMessages = messages(3 ... 4)

        await viewModel.refreshNewMessages()

        XCTAssertEqual(chat.queries.last, .after(seq: 3))
        XCTAssertEqual(viewModel.messages.map(\.seq), [1, 2, 3, 4])
    }

    // MARK: - 전송 멱등

    func test_전송이_실패하면_failed_로_남고_재시도는_같은_ID_로_보낸다() async throws {
        let viewModel = await loadedViewModel(active)
        chat.sendErrors = [RepositoryError.network]

        viewModel.draft = "안녕"
        await viewModel.send()
        let failed = try XCTUnwrap(viewModel.pendingMessages.first)
        XCTAssertEqual(failed.state, .failed)
        XCTAssertEqual(viewModel.draft, "")

        await viewModel.retry(clientMessageID: failed.clientMessageID)

        XCTAssertEqual(chat.sentClientMessageIDs, [failed.clientMessageID, failed.clientMessageID])
        XCTAssertTrue(viewModel.pendingMessages.isEmpty)
        XCTAssertEqual(viewModel.messages.last?.text, "안녕")
    }

    func test_재시도를_연타해도_한_번만_보낸다() async throws {
        let viewModel = await loadedViewModel(active)
        chat.sendErrors = [RepositoryError.network]
        viewModel.draft = "안녕"
        await viewModel.send()
        let id = try XCTUnwrap(viewModel.pendingMessages.first?.clientMessageID)

        async let first: Void = viewModel.retry(clientMessageID: id)
        async let second: Void = viewModel.retry(clientMessageID: id)
        _ = await (first, second)

        XCTAssertEqual(chat.sentClientMessageIDs.count, 2, "실패 1번 + 재시도 1번")
    }

    func test_실패한_메시지는_지울_수_있다() async throws {
        let viewModel = await loadedViewModel(active)
        chat.sendErrors = [RepositoryError.network]
        viewModel.draft = "안녕"
        await viewModel.send()
        let id = try XCTUnwrap(viewModel.pendingMessages.first?.clientMessageID)

        viewModel.deletePending(clientMessageID: id)

        XCTAssertTrue(viewModel.pendingMessages.isEmpty)
    }

    func test_전송_응답과_재조회가_겹쳐도_메시지는_한_번만_보인다() async {
        chat.latestPage = ChatMessagePage(messages: messages(1 ... 3), hasPrevious: false)
        let viewModel = await loadedViewModel(active)
        let sent = ChatMessage(id: 4, seq: 4, sender: .me, text: "안녕", sentAt: Date())
        chat.sendResponse = sent
        chat.afterMessages = [sent]

        viewModel.draft = "안녕"
        await viewModel.send()

        XCTAssertEqual(viewModel.messages.filter { $0.id == 4 }.count, 1)
        XCTAssertTrue(viewModel.pendingMessages.isEmpty)
    }

    func test_보낼_수_없는_대화방이면_대화방을_다시_불러와_입력을_막는다() async {
        let viewModel = await loadedViewModel(active)
        chat.sendErrors = [RepositoryError.server(code: .chatRoomNotSendable, message: "채팅을 보낼 수 없는 채팅방입니다.")]
        chat.detail = detail(myRole: .runner, status: .inactive, offerStatus: .disputed)

        viewModel.draft = "안녕"
        await viewModel.send()

        XCTAssertTrue(viewModel.pendingMessages.isEmpty)
        XCTAssertFalse(viewModel.canSendMessage)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_ID_충돌이면_새_ID_로_바꿔_failed_로_둔다() async throws {
        let viewModel = await loadedViewModel(active)
        chat.sendErrors = [RepositoryError.server(code: .chatMessageIDConflict, message: "이미 다른 내용으로 보낸 채팅입니다.")]

        viewModel.draft = "안녕"
        await viewModel.send()

        let pending = try XCTUnwrap(viewModel.pendingMessages.first)
        XCTAssertEqual(pending.state, .failed)
        XCTAssertNotEqual(pending.clientMessageID, chat.sentClientMessageIDs.first)
    }

    // MARK: - 입력 제한

    func test_500자를_넘거나_공백뿐이면_보낼_수_없다() async {
        let viewModel = await loadedViewModel(active)

        viewModel.draft = String(repeating: "가", count: ChatRoomViewModel.maxMessageLength)
        XCTAssertTrue(viewModel.canSubmitDraft)
        viewModel.draft = String(repeating: "가", count: ChatRoomViewModel.maxMessageLength + 1)
        XCTAssertFalse(viewModel.canSubmitDraft)
        viewModel.draft = "  \n "
        XCTAssertFalse(viewModel.canSubmitDraft)
    }

    // MARK: - 메뉴: 고정 · 알림 끄기 · 차단

    func test_상단_고정을_누르면_서버에_고정하고_다시_누르면_해제한다() async {
        let viewModel = await loadedViewModel(active)

        await viewModel.togglePinned()
        XCTAssertEqual(viewModel.room?.isPinned, true)
        await viewModel.togglePinned()
        XCTAssertEqual(viewModel.room?.isPinned, false)

        XCTAssertEqual(chat.pinnedRequests.map(\.roomID), [25, 25])
        XCTAssertEqual(chat.pinnedRequests.map(\.isPinned), [true, false])
    }

    func test_알림_끄기를_누르면_서버에_끄고_다시_누르면_켠다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, isMuted: true))

        await viewModel.toggleMuted()
        XCTAssertEqual(viewModel.room?.isMuted, false)

        XCTAssertEqual(chat.mutedRequests.map(\.isMuted), [false])
    }

    func test_고정_알림_설정이_실패하면_값을_그대로_두고_오류를_보여준다() async {
        let viewModel = await loadedViewModel(active)
        chat.preferenceError = RepositoryError.network

        await viewModel.togglePinned()
        await viewModel.toggleMuted()

        XCTAssertEqual(viewModel.room?.isPinned, false)
        XCTAssertEqual(viewModel.room?.isMuted, false)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_차단하면_상대_사용자_ID_로_부르고_상세를_다시_받아_입력을_막는다() async {
        let viewModel = await loadedViewModel(active)
        chat.detail = detail(myRole: .runner, offerStatus: .accepted, version: 1, blockStatus: .blockedByMe)

        await viewModel.blockPartner()

        XCTAssertEqual(block.blockedUserIDs, ["u-2"])
        XCTAssertEqual(viewModel.room?.blockStatus, .blockedByMe)
        XCTAssertFalse(viewModel.canSendMessage)
    }

    func test_차단_해제하면_상대_사용자_ID_로_부르고_상세를_다시_받는다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, blockStatus: .blockedByMe))
        chat.detail = detail(myRole: .runner, offerStatus: .accepted, version: 1, blockStatus: .none)

        await viewModel.unblockPartner()

        XCTAssertEqual(block.unblockedUserIDs, ["u-2"])
        XCTAssertEqual(viewModel.room?.blockStatus, BlockStatus.none)
        XCTAssertTrue(viewModel.canSendMessage)
    }

    func test_차단이_실패하면_오류를_보여주고_상태를_그대로_둔다() async {
        let viewModel = await loadedViewModel(active)
        block.error = RepositoryError.network

        await viewModel.blockPartner()

        XCTAssertEqual(viewModel.room?.blockStatus, BlockStatus.none)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_상대가_차단했으면_ACTIVE_여도_입력을_막는다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, blockStatus: .blockedByPartner))

        XCTAssertFalse(viewModel.canSendMessage)
    }

    func test_실시간_대화방_상태_사건의_차단_상태를_반영한다() async {
        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, version: 2))

        await viewModel.handle(.roomUpdated(ChatRoomStateUpdate(
            roomID: 25, status: .active, proposalStatus: .matched, offerStatus: .accepted,
            blockStatus: .blockedByPartner, version: 3
        )))

        XCTAssertEqual(viewModel.room?.blockStatus, .blockedByPartner)
        XCTAssertFalse(viewModel.canSendMessage)
    }

    func test_입력창_자리_안내는_종료가_먼저이고_진행중이면_차단한_쪽에_따라_다르다() async {
        let closed = await loadedViewModel(detail(myRole: .runner, status: .closed, offerStatus: .cancelled, blockStatus: .blockedByMe))
        let blockedByMe = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, blockStatus: .blockedByMe))
        let blockedByPartner = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted, blockStatus: .blockedByPartner))

        XCTAssertEqual(closed.closedNotice, "채팅이 종료되었습니다. 이전 메시지는 계속 볼 수 있어요.")
        XCTAssertEqual(blockedByMe.closedNotice, "차단한 사용자예요. 차단을 해제하면 대화할 수 있어요.")
        XCTAssertEqual(blockedByPartner.closedNotice, "지금은 메시지를 보낼 수 없어요.")
    }

    func test_고정_해제_알림_끄기_켜기가_성공하면_각각_안내를_띄운다() async {
        let viewModel = await loadedViewModel(active)

        await viewModel.togglePinned()
        XCTAssertEqual(viewModel.noticeMessage, "상단에 고정했어요.")
        await viewModel.togglePinned()
        XCTAssertEqual(viewModel.noticeMessage, "고정을 해제했어요.")
        await viewModel.toggleMuted()
        XCTAssertEqual(viewModel.noticeMessage, "알림을 껐어요.")
        await viewModel.toggleMuted()
        XCTAssertEqual(viewModel.noticeMessage, "알림을 켰어요.")
    }

    func test_고정_알림_설정이_실패하면_성공_안내를_띄우지_않는다() async {
        let viewModel = await loadedViewModel(active)
        chat.preferenceError = RepositoryError.network

        await viewModel.togglePinned()

        XCTAssertNil(viewModel.noticeMessage)
    }

    func test_차단_차단_해제가_성공하면_각각_안내를_띄우고_실패하면_띄우지_않는다() async {
        let viewModel = await loadedViewModel(active)

        await viewModel.blockPartner()
        XCTAssertEqual(viewModel.noticeMessage, "차단했어요.")
        await viewModel.unblockPartner()
        XCTAssertEqual(viewModel.noticeMessage, "차단을 해제했어요.")

        viewModel.noticeMessage = nil
        block.error = RepositoryError.network
        await viewModel.blockPartner()
        XCTAssertNil(viewModel.noticeMessage)
    }

    func test_새_동작을_시작하면_이전_성공_안내를_지워_오류_토스트와_겹치지_않는다() async {
        let viewModel = await loadedViewModel(active)
        await viewModel.togglePinned()
        XCTAssertNotNil(viewModel.noticeMessage)

        chat.preferenceError = RepositoryError.network
        await viewModel.toggleMuted()

        XCTAssertNil(viewModel.noticeMessage)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func test_차단을_시작하면_이전_성공_안내를_지운다() async {
        let viewModel = await loadedViewModel(active)
        await viewModel.togglePinned()
        block.error = RepositoryError.network

        await viewModel.blockPartner()

        XCTAssertNil(viewModel.noticeMessage)
        XCTAssertNotNil(viewModel.errorMessage)
    }
}
