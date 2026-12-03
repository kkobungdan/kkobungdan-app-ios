//
//  StubURLProtocol.swift
//  KkobungdanTests
//
//  네트워크 테스트 공용 스텁. 큐에 넣어둔 응답을 요청 순서대로 돌려주고, 나간 요청을 기록한다.
//  정적 상태라 테스트마다 setUp · tearDown 에서 `reset()` 한다.
//

@testable import Kkobungdan
import Foundation

final class StubURLProtocol: URLProtocol {
    private static var responses: [(status: Int, body: String)] = []
    private(set) static var requests: [URLRequest] = []

    static func enqueue(_ status: Int, _ body: String) {
        responses.append((status, body))
    }

    /// 성공 봉투(`{"success": true, "data": ...}`)로 감싼 200 응답을 넣는다.
    static func enqueueSuccess(data: String) {
        enqueue(200, #"{"success": true, "data": \#(data), "message": null}"#)
    }

    static func reset() {
        responses = []
        requests = []
    }

    /// URLProtocol 로 들어온 요청은 `httpBody` 가 비고 `httpBodyStream` 으로 온다. 둘 다 읽어 본문을 돌려준다.
    static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return nil
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }

    /// 스텁을 쓰는 HTTPClient. 토큰 갱신 없이(`authenticates: false`) 요청 모양만 본다.
    static func makeClient() -> HTTPClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return HTTPClient(
            tokenStorage: .shared,
            session: URLSession(configuration: configuration),
            authenticates: false
        )
    }

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        guard !Self.responses.isEmpty else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let next = Self.responses.removeFirst()
        let response = HTTPURLResponse(
            url: request.url!, statusCode: next.status, httpVersion: nil, headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(next.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
