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
        lastMessage: String? = #"{"id": 301, "seq": 7, "type": "USER", "senderId": "u-2", "content": "안녕하세요", "createdAt": "2026-06-12T18:00:00+09:00"}"#,
        lastMessageAt: String? = #""2026-06-12T18:00:00+09:00""#
    ) -> String {
        """
        {"id": \(id), "proposalId": \(proposalID), "offerId": \(offerID), "proposalTitle": "약 수령",
         "myRole": "ORDERER", "partnerId": "u-2", "partnerName": "카야잼",
         "lastMessage": \(lastMessage ?? "null"), "lastMessageAt": \(lastMessageAt ?? "null"),
         "unreadCount": 3, "status": "\(status)", "statusReason": null,
         "proposalStatus": "OFFERED", "offerStatus": "\(offerStatus)", "blockStatus": "NONE",
         "createdAt": "2026-06-12T17:00:00+09:00"}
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

        _ = try await makeRepository().fetchChatRooms()

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/v1/chat-room")
        let size = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "size" }?.value
        XCTAssertEqual(size, "\(ChatAPIConstants.roomPageSize)")
    }

    func test_채팅_목록_항목을_대화방_ID와_지원_ID를_나눠_엔티티로_바꾼다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(roomJSON())], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms()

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

    func test_마지막_채팅이_없는_대화방은_마지막_메시지가_nil_이다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(roomJSON(lastMessage: nil, lastMessageAt: nil))], "nextCursor": null}"#
        )

        let room = try await XCTUnwrapAsync(await makeRepository().fetchChatRooms().first)

        XCTAssertNil(room.lastMessage)
        XCTAssertNil(room.lastMessageAt)
    }

    func test_모르는_상태값이_와도_목록이_깨지지_않고_전송_불가로_본다() async throws {
        StubURLProtocol.enqueueSuccess(
            data: #"{"content": [\#(roomJSON(status: "ARCHIVED"))], "nextCursor": null}"#
        )

        let rooms = try await makeRepository().fetchChatRooms()

        XCTAssertEqual(rooms.count, 1)
        XCTAssertEqual(rooms.first?.status, .closed)
    }

    func test_관련_대화는_목록에서_같은_요청의_대화방만_서버_순서대로_돌려준다() async throws {
        let content = [
            roomJSON(id: 3, proposalID: 10, offerID: 30, status: "CLOSED"),
            roomJSON(id: 2, proposalID: 99, offerID: 20),
            roomJSON(id: 1, proposalID: 10, offerID: 10)
        ].joined(separator: ",")
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(content)], "nextCursor": null}"#)

        let rooms = try await makeRepository().fetchChatRooms(proposalID: 10)

        XCTAssertEqual(rooms.map(\.id), [3, 1])
    }

    // MARK: - 상세

    func test_대화방_상세는_GET_chat_room_id_로_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: """
        {"id": 25, "proposalId": 10, "offerId": 45, "proposalTitle": "약 수령", "myRole": "RUNNER",
         "partnerId": "u-2", "partnerName": "성수동 행님", "status": "INACTIVE",
         "statusReason": "ORDERER_DISPUTED", "proposalStatus": "DISPUTED", "offerStatus": "DISPUTED",
         "lastSeq": 7, "myLastReadSeq": 7, "partnerLastReadSeq": 5, "version": 3,
         "createdAt": "2026-06-12T17:00:00+09:00"}
        """)

        let detail = try await makeRepository().fetchChatRoom(roomID: 25)

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/v1/chat-room/25")
        XCTAssertEqual(detail.id, 25)
        XCTAssertEqual(detail.offerID, 45)
        XCTAssertEqual(detail.myRole, .runner)
        XCTAssertEqual(detail.partnerName, "성수동 행님")
        XCTAssertEqual(detail.status, .inactive)
        XCTAssertEqual(detail.proposalStatus, .disputed)
        XCTAssertEqual(detail.offerStatus, .disputed)
    }

    // MARK: - 메시지

    func test_메시지_조회는_GET_messages_로_부르고_보낸_사람을_구분한다() async throws {
        let content = [
            messageJSON(id: 1, type: "SYSTEM", senderID: nil, content: "지원으로 채팅이 시작되었어요."),
            messageJSON(id: 2, senderID: "u-2", content: "안녕하세요"),
            messageJSON(id: 3, senderID: myUserID, content: "네 반가워요")
        ].joined(separator: ",")
        StubURLProtocol.enqueueSuccess(data: #"{"content": [\#(content)], "hasPrevious": false}"#)

        let messages = try await makeRepository().fetchMessages(roomID: 25)

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/v1/chat-room/25/messages")
        XCTAssertEqual(messages.map(\.sender), [.system, .counterpart, .me])
        XCTAssertEqual(messages.map(\.text), ["지원으로 채팅이 시작되었어요.", "안녕하세요", "네 반가워요"])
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

    func test_전체_읽음은_POST_read_all_로_부른다() async throws {
        StubURLProtocol.enqueueSuccess(data: #"{"totalUnreadCount": 0}"#)

        try await makeRepository().markAllAsRead()

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/chat-room/read-all")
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
