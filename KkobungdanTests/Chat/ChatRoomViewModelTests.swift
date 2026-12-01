//
//  ChatRoomViewModelTests.swift
//  KkobungdanTests
//
//  채팅방 하단 안내 · 버튼 · 입력창 규칙(decisions/0001-chat-display-state.md)과
//  대화방 ID ≠ 지원 ID (액션은 offerID 로 호출) · 요약(수행비 · 마감) 추가 조회를 고정한다.
//

@testable import Kkobungdan
import XCTest

@MainActor
final class ChatRoomViewModelTests: XCTestCase {
    private var chat: FakeChatRepository!
    private var offer: FakeOfferRepository!
    private var proposal: FakeProposalRepository!

    override func setUp() {
        super.setUp()
        chat = FakeChatRepository()
        offer = FakeOfferRepository()
        proposal = FakeProposalRepository()
    }

    override func tearDown() {
        chat = nil
        offer = nil
        proposal = nil
        super.tearDown()
    }

    private func detail(
        myRole: ChatRole,
        status: ChatRoomStatus = .active,
        proposalStatus: ProposalStatus = .matched,
        offerStatus: OfferStatus
    ) -> ChatRoomDetail {
        ChatRoomDetail(
            id: 25, proposalID: 10, offerID: 45, proposalTitle: "약 수령", myRole: myRole,
            partnerName: "카야잼", status: status, proposalStatus: proposalStatus, offerStatus: offerStatus
        )
    }

    private func loadedViewModel(_ detail: ChatRoomDetail) async -> ChatRoomViewModel {
        chat.detail = detail
        let viewModel = ChatRoomViewModel(
            roomID: detail.id,
            fetchChatRoomDetailUseCase: FetchChatRoomDetailUseCase(repository: chat),
            fetchChatMessagesUseCase: FetchChatMessagesUseCase(repository: chat),
            sendChatMessageUseCase: SendChatMessageUseCase(repository: chat),
            fetchProposalDetailUseCase: FetchProposalDetailUseCase(repository: proposal),
            cancelOfferUseCase: CancelOfferUseCase(repository: offer),
            acceptOfferUseCase: AcceptOfferUseCase(repository: offer),
            completeDeliveryUseCase: CompleteDeliveryUseCase(repository: offer),
            confirmReceivedUseCase: ConfirmReceivedUseCase(repository: proposal)
        )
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

    func test_요약은_요청_상세를_추가로_불러와_수행비와_마감을_채운다() async {
        let deadline = Date(timeIntervalSince1970: 1_800_000_000)
        proposal.detail = ProposalDetail(
            id: 10, title: "약 수령", content: "", deadline: deadline, errandFee: 7000,
            status: .matched, ordererID: "o", ordererName: "행님", ordererLevel: 1
        )

        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted))

        XCTAssertEqual(proposal.fetchedProposalIDs, [10])
        XCTAssertEqual(viewModel.summary?.errandFee, 7000)
        XCTAssertEqual(viewModel.summary?.deadline, deadline)
    }

    func test_요약을_못_불러와도_채팅방은_보이고_오류를_띄우지_않는다() async {
        proposal.detail = nil

        let viewModel = await loadedViewModel(detail(myRole: .runner, offerStatus: .accepted))

        XCTAssertNotNil(viewModel.room)
        XCTAssertNil(viewModel.summary)
        XCTAssertNil(viewModel.errorMessage)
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
}
