//
//  ChatRepositoryTests.swift
//  KkobungdanTests
//
//  실 API ChatRepository 가 서버 채팅 API 를 올바른 경로 · 쿼리 · 바디로 부르고,
//  응답을 엔티티로 바꾸는지 고정한다. (서버 스펙: KkobungdanTests/Contract/openapi.json)
//   - 대화방 ID 와 지원 ID 는 다르다
//   - 모르는 enum 값 하나로 목록이 깨지지 않는다
//   - 메시지 보낸 사람: senderId == 내 userID → me, 시스템 · senderId 없음 → system, 그 외 → counterpart
//

@testable import Kkobungdan
import XCTest

final class ChatRepositoryTests: XCTestCase {
    private let myUserID = "me-1"

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeRepository() -> ChatRepository {
        let myUserID = myUserID
        return ChatRepository(client: StubURLProtocol.makeClient(), myUserID: { myUserID })
    }

    private func roomJSON(
        id: Int64 = 25,
        proposalID: Int64 = 10,
        offerID: Int64 = 45,
        status: String = "ACTIVE",
        offerStatus: String = "WAITING",
        isPinned: Bool = false,
        isMuted: Bool = false,
        lastMessage: String? = #"{"id": 301, "seq": 7, "type": "USER", "senderId": "u-2", "content": "안녕하세요", "createdAt": "2026-06-12T18:00:00+09:00"}"#,
        lastMessageAt: String? = #""2026-06-12T18:00:00+09:00""#
    ) -> String {
        """
        {"id": \(id), "proposalId": \(proposalID), "offerId": \(offerID), "proposalTitle": "약 수령",
         "myRole": "ORDERER", "partnerId": "u-2", "partnerName": "카야잼",
         "lastMessage": \(lastMessage ?? "null"), "lastMessageAt": \(lastMessageAt ?? "null"),
         "unreadCount": 3, "status": "\(status)", "statusReason": null,
         "proposalStatus": "OFFERED", "offerStatus": "\(offerStatus)", "blockStatus": "NONE",
         "isPinned": \(isPinned), "isMuted": \(isMuted), "createdAt": "2026-06-12T17:00:00+09:00"}
        """
    }

    private func messageJSON(id: Int64, type: String = "USER", senderID: String?, content: String) -> String {
        let sender = senderID.map { "\"\($0)\"" } ?? "null"
        return """
        {"id": \(id), "roomId": 25, "seq": \(id), "type": "\(type)", "senderId": \(sender),
         "content": "\(content)", "systemTitle": null, "systemEvent": null,
         "createdAt": "2026-06-12T18:00:00+09:00"}
        """
    }

    // MARK: - 목록

    func test_채팅_목록은_GET_chat_room_을_정한_페이지_크기로_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [], "nextCursor": null}"#)

        _ = try await makeRepository().fetchChatRooms(cursor: nil)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/v1/chat-room")
        let size = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "size" }?.value
        XCTAssertEqual(size, "\(ChatAPIConstants.roomPageSize)")
        XCTAssertNil(query(request, "cursor"), "첫 페이지는 cursor 를 보내지 않는다")
    }

    func test_채팅_목록은_cursor_를_넘기고_nextCursor_를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON())], "nextCursor": "c-2"}"#)

        let page = try await makeRepository().fetchChatRooms(cursor: "c-1")

        XCTAssertEqual(query(try XCTUnwrap(StubURLProtocol.requests.first), "cursor"), "c-1")
        XCTAssertEqual(page.rooms.map(\.id), [25])
        XCTAssertEqual(page.nextCursor, "c-2")
    }

    func test_채팅_목록_항목을_대화방_ID와_지원_ID를_나눠_엔티티로_바꾼다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON())], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms(cursor: nil).rooms

        let room = try XCTUnwrap(rooms.first)
        XCTAssertEqual(room.id, 25)
        XCTAssertEqual(room.offerID, 45)
        XCTAssertEqual(room.proposalID, 10)
        XCTAssertEqual(room.proposalTitle, "약 수령")
        XCTAssertEqual(room.partnerName, "카야잼")
        XCTAssertEqual(room.myRole, .orderer)
        XCTAssertEqual(room.lastMessage, "안녕하세요")
        XCTAssertNotNil(room.lastMessageAt)
        XCTAssertEqual(room.unreadCount, 3)
        XCTAssertEqual(room.status, .active)
        XCTAssertEqual(room.proposalStatus, .offered)
        XCTAssertEqual(room.offerStatus, .waiting)
    }

    func test_채팅_목록_항목의_고정_알림끄기_여부를_엔티티로_바꾼다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(roomJSON(id: 1, isPinned: true)), \#(roomJSON(id: 2, isMuted: true))], "nextCursor": null}"#
        )

        let rooms = try await makeRepository().fetchChatRooms(cursor: nil).rooms

        XCTAssertEqual(rooms.map(\.isPinned), [true, false])
        XCTAssertEqual(rooms.map(\.isMuted), [false, true])
    }

    func test_마지막_채팅이_없는_대화방은_마지막_메시지가_nil_이다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(roomJSON(lastMessage: nil, lastMessageAt: nil))], "nextCursor": null}"#
        )

        let room = try await XCTUnwrapAsync(await makeRepository().fetchChatRooms(cursor: nil).rooms.first)

        XCTAssertNil(room.lastMessage)
        XCTAssertNil(room.lastMessageAt)
    }

    func test_모르는_상태값이_와도_목록이_깨지지_않고_전송_불가로_본다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(roomJSON(status: "ARCHIVED"))], "nextCursor": null}"#
        )

        let rooms = try await makeRepository().fetchChatRooms(cursor: nil).rooms

        XCTAssertEqual(rooms.count, 1)
        XCTAssertEqual(rooms.first?.status, .closed)
    }

    func test_관련_대화는_proposalId_로_서버에서_거른_목록을_다시_거르지_않고_순서대로_돌려준다() async throws {
        let content = [
            roomJSON(id: 3, proposalID: 10, offerID: 30, status: "CLOSED"),
            roomJSON(id: 1, proposalID: 10, offerID: 10)
        ].joined(separator: ",")
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(content)], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms(proposalID: 10)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.path, "/v1/chat-room")
        XCTAssertEqual(query(request, "proposalId"), "10")
        XCTAssertEqual(query(request, "size"), "\(ChatAPIConstants.roomPageSize)")
        XCTAssertNil(query(request, "cursor"))
        XCTAssertEqual(rooms.map(\.id), [3, 1])
    }

    func test_관련_대화는_nextCursor_가_있으면_끝까지_이어_받아_순서대로_합친다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 3))], "nextCursor": "c-2"}"#)
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 1))], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms(proposalID: 10)

        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        let second = try XCTUnwrap(StubURLProtocol.requests.dropFirst().first)
        XCTAssertEqual(query(second, "proposalId"), "10")
        XCTAssertEqual(query(second, "cursor"), "c-2")
        XCTAssertEqual(rooms.map(\.id), [3, 1])
    }

    func test_관련_대화는_같은_cursor_가_다시_오면_멈춘다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 3))], "nextCursor": "c-2"}"#)
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 1))], "nextCursor": "c-2"}"#)

        let rooms = try await makeRepository().fetchChatRooms(proposalID: 10)

        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        XCTAssertEqual(rooms.map(\.id), [3, 1])
    }

    func test_관련_대화는_빈_페이지가_오면_cursor_가_있어도_멈춘다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 3))], "nextCursor": "c-2"}"#)
        StubURLProtocol.enqueueSuccess(data: #"{"content": [], "nextCursor": "c-3"}"#)
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON(id: 1))], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms(proposalID: 10)

        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        XCTAssertEqual(rooms.map(\.id), [3])
    }

    func test_페이지_크기는_서버_값과_같다() {
        // 서버 고정값 (openapi: 목록 size 최대 50 · 최근/이전 30 · afterSeq 100)
        XCTAssertEqual(ChatAPIConstants.roomPageSize, 50)
        XCTAssertEqual(ChatAPIConstants.messagePageSize, 30)
        XCTAssertEqual(ChatAPIConstants.afterPageSize, 100)
    }

    // MARK: - 상세

    func test_대화방_상세는_GET_chat_room_id_로_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: """
        {"id": 25, "proposalId": 10, "offerId": 45, "proposalTitle": "약 수령", "myRole": "RUNNER",
         "partnerId": "u-2", "partnerName": "성수동 행님", "status": "INACTIVE",
         "statusReason": "ORDERER_DISPUTED", "proposalStatus": "DISPUTED", "offerStatus": "DISPUTED",
         "lastSeq": 7, "myLastReadSeq": 7, "partnerLastReadSeq": 5, "version": 3,
         "isPinned": true, "isMuted": true, "blockStatus": "BLOCKED_BY_ME",
         "createdAt": "2026-06-12T17:00:00+09:00", "errandFee": 5000, "deadline": "2026-06-02T12:00:00+09:00"}
        """)

        let detail = try await makeRepository().fetchChatRoom(roomID: 25)

        XCTAssertEqual(detail.errandFee, 5000)
        XCTAssertEqual(detail.deadline, Date(timeIntervalSince1970: 1_780_369_200), "2026-06-02 12:00 KST")

        XCTAssertEqual(detail.myLastReadSeq, 7)

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/v1/chat-room/25")
        XCTAssertEqual(detail.id, 25)
        XCTAssertEqual(detail.offerID, 45)
        XCTAssertEqual(detail.myRole, .runner)
        XCTAssertEqual(detail.partnerName, "성수동 행님")
        XCTAssertEqual(detail.status, .inactive)
        XCTAssertEqual(detail.proposalStatus, .disputed)
        XCTAssertEqual(detail.offerStatus, .disputed)
        XCTAssertEqual(detail.partnerID, "u-2")
        XCTAssertTrue(detail.isPinned)
        XCTAssertTrue(detail.isMuted)
        XCTAssertEqual(detail.blockStatus, .blockedByMe)
    }

    func test_대화방_상세의_모르는_차단값은_전송_불가_쪽으로_본다() async throws {
        StubURLProtocol.enqueueSuccess(data: """
        {"id": 25, "proposalId": 10, "offerId": 45, "proposalTitle": "약 수령", "myRole": "RUNNER",
         "partnerId": "u-2", "partnerName": "성수동 행님", "status": "ACTIVE",
         "statusReason": null, "proposalStatus": "OFFERED", "offerStatus": "WAITING",
         "lastSeq": 7, "myLastReadSeq": 7, "partnerLastReadSeq": 5, "version": 3,
         "isPinned": false, "isMuted": false, "blockStatus": "BLOCKED_SOMEHOW",
         "createdAt": "2026-06-12T17:00:00+09:00", "errandFee": 5000, "deadline": "2026-06-02T12:00:00+09:00"}
        """)

        let detail = try await makeRepository().fetchChatRoom(roomID: 25)

        XCTAssertEqual(detail.blockStatus, .blockedByPartner)
        XCTAssertFalse(detail.canSendMessage)
    }

    // MARK: - 고정 · 알림 끄기

    private let preferenceJSON = #"{"roomId": 25, "isPinned": true, "isMuted": false}"#

    func test_고정은_PUT_pin_해제는_DELETE_pin_을_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: preferenceJSON)
        StubURLProtocol.enqueueSuccess(data: preferenceJSON)

        try await makeRepository().setPinned(roomID: 25, isPinned: true)
        try await makeRepository().setPinned(roomID: 25, isPinned: false)

        XCTAssertEqual(StubURLProtocol.requests.map(\.httpMethod), ["PUT", "DELETE"])
        XCTAssertEqual(StubURLProtocol.requests.map(\.url?.path), ["/v1/chat-room/25/pin", "/v1/chat-room/25/pin"])
    }

    func test_알림_끄기는_PUT_mute_켜기는_DELETE_mute_를_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: preferenceJSON)
        StubURLProtocol.enqueueSuccess(data: preferenceJSON)

        try await makeRepository().setMuted(roomID: 25, isMuted: true)
        try await makeRepository().setMuted(roomID: 25, isMuted: false)

        XCTAssertEqual(StubURLProtocol.requests.map(\.httpMethod), ["PUT", "DELETE"])
        XCTAssertEqual(StubURLProtocol.requests.map(\.url?.path), ["/v1/chat-room/25/mute", "/v1/chat-room/25/mute"])
    }

    // MARK: - 메시지

    func test_메시지_조회는_GET_messages_로_부르고_보낸_사람을_구분한다() async throws {
        let content = [
            messageJSON(id: 1, type: "SYSTEM", senderID: nil, content: "지원으로 채팅이 시작되었어요."),
            messageJSON(id: 2, senderID: "u-2", content: "안녕하세요"),
            messageJSON(id: 3, senderID: myUserID, content: "네 반가워요")
        ].joined(separator: ",")
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(content)], "hasPrevious": false}"#)

        let page = try await makeRepository().fetchMessages(roomID: 25, query: .latest)
        let messages = page.messages

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.path, "/v1/chat-room/25/messages")
        XCTAssertNil(request.url?.query, "최근 메시지는 쿼리 없이 부른다")
        XCTAssertEqual(messages.map(\.seq), [1, 2, 3])
        XCTAssertFalse(page.hasPrevious)
        XCTAssertEqual(messages.map(\.sender), [.system, .counterpart, .me])
        XCTAssertEqual(messages.map(\.text), ["지원으로 채팅이 시작되었어요.", "안녕하세요", "네 반가워요"])
    }

    func test_이전_메시지는_beforeSeq_로_부르고_hasPrevious_를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(messageJSON(id: 4, senderID: "u-2", content: "이전"))], "hasPrevious": true}"#
        )

        let page = try await makeRepository().fetchMessages(roomID: 25, query: .before(seq: 5))

        XCTAssertEqual(query(try XCTUnwrap(StubURLProtocol.requests.first), "beforeSeq"), "5")
        XCTAssertEqual(page.messages.map(\.seq), [4])
        XCTAssertTrue(page.hasPrevious)
    }

    func test_afterSeq_결과가_한_번에_받는_최대_개수면_이어서_부른다() async throws {
        let full = (1 ... Int64(ChatAPIConstants.afterPageSize))
            .map { messageJSON(id: 10 + $0, senderID: "u-2", content: "m\($0)") }
            .joined(separator: ",")
        let lastSeq = 10 + Int64(ChatAPIConstants.afterPageSize)
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(full)], "hasPrevious": true}"#)
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(messageJSON(id: lastSeq + 1, senderID: "u-2", content: "끝"))], "hasPrevious": true}"#
        )

        let page = try await makeRepository().fetchMessages(roomID: 25, query: .after(seq: 10))

        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        XCTAssertEqual(query(StubURLProtocol.requests[0], "afterSeq"), "10")
        XCTAssertEqual(query(StubURLProtocol.requests[1], "afterSeq"), "\(lastSeq)")
        XCTAssertEqual(page.messages.count, ChatAPIConstants.afterPageSize + 1)
    }

    func test_메시지_전송은_전송_ID와_내용을_POST_하고_보낸_메시지를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: messageJSON(id: 8, senderID: myUserID, content: "지금 어디세요?"))

        let message = try await makeRepository()
            .sendMessage(roomID: 25, clientMessageID: "client-1", text: "지금 어디세요?")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/chat-room/25/messages")
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(json, ["clientMessageId": "client-1", "content": "지금 어디세요?"])
        XCTAssertEqual(message.id, 8)
        XCTAssertEqual(message.sender, .me)
    }

    // MARK: - 읽음

    func test_전체_읽음은_POST_read_all_로_부르고_응답의_합계를_돌려준다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"totalUnreadCount": 4}"#)

        let total = try await makeRepository().markAllAsRead()

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/chat-room/read-all")
        XCTAssertEqual(total, 4)
    }

    func test_읽음은_POST_read_에_seq_를_보낸다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"roomId": 25, "lastReadSeq": 9, "unreadCount": 0}"#)

        try await makeRepository().markRead(roomID: 25, seq: 9)

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/chat-room/25/read")
        let body = try XCTUnwrap(StubURLProtocol.body(of: request))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: body) as? [String: Int], ["seq": 9])
    }

    func test_안읽음_수는_GET_unread_count_의_합계다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"totalUnreadCount": 5, "rooms": [{"roomId": 25, "unreadCount": 5}]}"#
        )

        let total = try await makeRepository().fetchUnreadCount()

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/v1/chat-room/unread-count")
        XCTAssertEqual(total, 5)
    }

    private func query(_ request: URLRequest, _ name: String) -> String? {
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

/// `XCTUnwrap` 은 async 식을 받지 않아 한 번 감싼다.
private func XCTUnwrapAsync<T>(
    _ value: @autoclosure () async throws -> T?,
    file: StaticString = #filePath,
    line: UInt = #line
) async throws -> T {
    let result = try await value()
    return try XCTUnwrap(result, file: file, line: line)
}
