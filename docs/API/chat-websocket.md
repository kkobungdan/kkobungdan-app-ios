# 채팅 실시간 연결 (WebSocket)

계약 원본은 OpenAPI(`KkobungdanTests/Contract/openapi.json`)다 — 경로 `GET /v1/chat/ws`(설명에 연결 · close code · ping · 순서 규칙), 이벤트 스키마 `ChatRealtimeEvent`(oneOf 5종).
이 문서는 앱이 그 계약을 어떻게 쓰는지 정리한다. 이벤트 필드는 `OpenAPIContractTests` 가, type 분기 · 도메인 변환은 `KkobungdanTests/Chat/ChatSocketEventDecodingTests.swift` 가, 연결 수명은 `ChatRealtimeRepositoryTests.swift` 가 고정한다.

## 연결

- 주소: `wss://<API 호스트>/v1/chat/ws`. 앱은 `HTTPClient.webSocketURL(path:)` 로 API 주소에서 만든다.
- 기기(앱)마다 연결 1개다. 채팅방마다 따로 연결하지 않는다.
- 같은 계정이 여러 기기에서 연결해도 서버는 어느 연결도 끊지 않고 모든 연결에 같은 이벤트를 보낸다.
- STOMP 같은 프로토콜 없이 순수 WebSocket을 쓰고, 메시지는 JSON 텍스트다.
- **받기 전용**이다. 채팅 전송 · 읽음 처리는 기존 REST를 쓰고, WebSocket으로 보낸 내용은 서버가 무시한다.

## 인증

- 헤더는 `Authorization: Bearer <access token>` 이다 (REST와 같다). URL 쿼리로는 받지 않는다.
- 연결할 때 토큰이 없거나 만료 · 잘못됐으면 핸드셰이크가 HTTP 403으로 실패한다.
- 연결 중 토큰이 만료되면 서버가 close code 4401로 닫는다.
- 서버 재시작 · 배포는 1012, 네트워크 끊김은 1006 등이다. 다시 연결하면 안 되는 close code는 없다 — 4401 · 403 이 아니면 모두 간격을 두고 다시 연결한다.
- 두 경우 모두 토큰을 갱신하고(REST와 같은 갱신기) 다시 연결한 뒤 놓친 것을 REST로 받는다. 갱신이 실패해 세션이 끝났으면 강제 로그아웃한다.

## 받는 이벤트 (`type` 으로 구분)

| type | 받는 사람 | 필드 |
|---|---|---|
| `chat.message.created` | 두 참여자 | `roomId`, `message` (채팅 조회 응답 `ChatMessageResponse` 와 같은 형식, `message.roomId` 포함) |
| `chat.room.updated` | 두 참여자 | `roomId`, `status`, `statusReason`, `proposalStatus`, `offerStatus`, `blockStatus`(받는 사람 기준), `version` — 차단 · 해제하면 두 사람 사이의 모든 대화방에 온다 |
| `chat.read.updated` | 상대방 | `roomId`, `lastReadSeq`, `version` |
| `chat.unread.updated` | 본인 | `roomId`, `unreadCount`, `totalUnreadCount` |
| `ping` | 연결된 사용자 | 30초마다 온다. 무시한다 |

- `chat.room.updated` · `chat.read.updated` 는 순서가 바뀌어 올 수 있다. 방마다 이미 받은 `version`(대화방 상세의 `version` 포함)보다 작으면 버린다.
- 모르는 `type` · 깨진 JSON은 버리고 연결을 유지한다.

## 끊겼을 때

- 끊긴 동안의 이벤트는 다시 오지 않는다. 다시 연결되면 REST로 받는다.
  - 메시지: `GET /v1/chat-room/{roomId}/messages?afterSeq=<마지막 seq>`
  - 방 상태 · 읽음 위치 · 안읽음: 채팅방 목록 · 상세 조회
- 앱은 1 → 2 → 4 … 최대 30초 간격으로 다시 연결하고, 연결되면 간격을 처음으로 돌린다.
- 70초 동안 아무 프레임(ping 포함)도 오지 않으면 끊고 다시 연결한다.
- 간격 · 무응답 시간 값은 `ChatAPIConstants` 에 있다.

## 앱 수명

- 로그인 뒤 메인 화면에서 연결하고, 백그라운드로 가거나 메인 화면을 떠나면(로그아웃) 닫는다.
- 더미 모드(`DummyBackendStore`)에서는 연결하지 않는다.

## FCM 채팅 푸시와의 관계

- 서버는 WebSocket 연결 여부와 관계없이 FCM 채팅 푸시를 항상 보낸다. 내가 보낸 채팅 · 알림을 끈 사용자 · FCM 토큰이 없는 사용자에게는 보내지 않는다.
- 같은 메시지가 푸시와 WebSocket으로 둘 다 올 수 있다. 앱은 메시지 id · seq로 중복을 거른다.
