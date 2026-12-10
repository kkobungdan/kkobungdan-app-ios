# 0001. 채팅 배지 · 하단 버튼 · 필터의 기준

- 날짜: 2026-12-01
- 상태: 채택

## 배경
서버 대화방 `status`(ACTIVE · INACTIVE · CLOSED)는 채팅 전송 가능 여부만 뜻한다. 매칭 전 '대기중'과 매칭 후 '진행중'이 둘 다 ACTIVE 라 status · statusReason 만으로는 배지를 만들 수 없다. 서버 요구사항(kkobungdan-be `docs/product-specs/chat-requirements.md` CHAT-REQ-007 · 008)은 임무 단계를 의뢰 · 지원 상태로 표현한다.

## 결정
| 주제 | 선택 | 고려한 대안 | 이유 |
|---|---|---|---|
| 목록 · 상세 배지 | 서버가 준 `offerStatus` · `proposalStatus` 로 수행 기록 카드와 같은 규칙(`ActivityStatusBadge`) | status+reason 매핑 · 서버에 표시용 필드 요청 | 서버 요구사항과 같고, 같은 지원을 앱 어디서나 같은 배지로 보여 준다 |
| 하단 안내 · 버튼 | `offerStatus` · `proposalStatus` + `myRole` (아래 표) | — | 사용자 확정 |
| 입력창 | 대화방 `status == ACTIVE` 이고 `blockStatus == NONE` (차단해도 배지 · 하단 버튼 · '진행중' 필터는 그대로) | 의뢰 · 지원 상태로 계산 | 서버 전송 제한(CHAT-REQ-009)과 같은 기준 |
| '진행중' 필터 | `status == ACTIVE` | 배지가 진행중인 방 | 서버 값 그대로 |

하단 표 (내 완료 여부: 꼬붕 `offerStatus == RUNNER_COMPLETED`, 행님 `proposalStatus == ORDER_COMPLETED`)

| 서버 상태 | 하단 안내 · 버튼 | 맨 아래 |
|---|---|---|
| `WAITING` · 꼬붕 | "행님의 매칭 확정을 기다리고 있어요" · 지원 취소 | 입력창 |
| `WAITING` · 행님 | "채팅으로 조건을 확인하셨나요?" · 이 꼬붕과 매칭 | 입력창 |
| 임무 진행 중 · 내 완료 전 | "임무 수행을 완료하겠습니까?" · 임무 수행 완료 | 입력창 |
| 임무 진행 중 · 내 완료 후 | 버튼 숨김 (상대 완료 대기는 시스템 채팅) | 입력창 |
| `ALL_COMPLETED` | "완료 · 상태와 처리 내역" · 임무 보기 | 채팅 종료 안내 |
| 취소 · 분쟁 중 | 버튼 숨김 | 채팅 종료 안내 |

## 결과
- `project.md` 채팅 규칙: 목록 · 순서 · 노출은 서버 그대로, 배지 · 버튼은 서버가 준 의뢰 · 지원 상태로 표시 (앱이 대화방 상태를 새로 계산하지 않는다)
- 감수: 의뢰 · 지원 상태 규칙이 바뀌면 배지 매핑도 함께 고쳐야 한다
