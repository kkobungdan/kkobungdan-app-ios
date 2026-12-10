---
description: 이 프로젝트의 개요 · 도메인 용어 · 핵심 결정 · 브랜치 전략 · 기능 목록 (프로젝트 소유, 항상 로드)
---

# 프로젝트 (항상 적용)

## 개요

- 앱: 꼬붕단 — 심부름 중개 앱 (오더러가 의뢰를 올리고 꼬붕이 지원 · 수행)
- 스택: SwiftUI · iOS 18.6+ · Swift 5 언어 모드(기본 격리 `MainActor`) · SPM · fastlane
- 소스: `Kkobungdan/{Presentation,Domain,Data,Common}` · 테스트: `KkobungdanTests/` (XCTest, 폴더 동기화가 아니라 새 파일은 `harness run register-test` 로 등록)
- 백엔드: REST 서버 (스펙 원본 `KkobungdanTests/Contract/openapi.json`) · 더미 모드(`DummyBackendStore`)

## 도메인 용어

| 코드 | 뜻 |
|---|---|
| `Proposal` | 의뢰(요청) — 오더러가 올리는 심부름 글. 상태 `ProposalStatus` |
| `Offer` | 지원 — 꼬붕(러너, 코드 `runner`)이 의뢰에 지원. 상태 `OfferStatus` |
| 오더러 / 꼬붕 | 의뢰한 사람 / 수행하는 사람 |
| 미션 | 매칭 후 수행 단계 (`MissionAbort` = 중단) |
| `errandFee` | 수행비 |
| `Dispute` · `Settlement` · `Report` · `Withdraw` · `Activity` | 분쟁 · 정산(수행비 입금 계좌) · 신고 · 회원 탈퇴 · 내 활동 |

- **채팅(대화방)은 절대 숨기지 않는다.** 대화방은 꼬붕이 지원할 때 서버가 만들고 지우지 않는다 (지원 취소 · 미선택 · 의뢰 취소 · 분쟁 · 환불 후에도 남는다). 채팅 목록과 내 요청 · 내 지원 상세의 관련 대화는 서버가 준 목록 · 순서 · 상태를 그대로 보여 준다. 앱이 의뢰 · 지원 상태로 대화를 거르거나 대화방 상태(전송 가능 여부)를 계산하지 않는다 (클라이언트 · 더미 모두). 배지 · 하단 버튼은 서버가 준 `offerStatus` · `proposalStatus` 로 표시한다 — `decisions/0001-chat-display-state.md`.

## 핵심 결정

결정 기록(`.harness/decisions/`)은 하네스 도입 전 결정을 따로 남기지 않았다. 구조는 `architecture.md` · `api.md` · `concurrency.md` · `swiftui.md` 와 코드가 기준이다.

| 결정 | 요약 |
|---|---|
| [0001](../decisions/0001-chat-display-state.md) | 채팅 배지 · 버튼은 서버 `offerStatus` · `proposalStatus`, 입력창은 대화방 `status == ACTIVE` · `blockStatus == NONE`, '진행중' 필터는 `status == ACTIVE` |

## 프로젝트에서 더 엄격하게 하는 것

- 승인 없이 하지 않는 것에 **Merge Queue 추가 · TestFlight 배포**도 포함한다. `GoogleService-Info.plist` 는 고치지 않는다 (훅이 막는다).
- L 경로 재검토는 **1회까지** (reviewer 2라운드). 그래도 남으면 범위를 넓히지 말고 사용자에게 보고한다.

## 브랜치 · 머지

- 기능 · 수정: `dev` 에서 분기 → PR → **Squash 머지** (Merge Queue). 커밋 메시지는 `<type>: <한국어 요약>` (예: `fix: 스플래시 중 강제 로그아웃 신호를 놓치는 문제 수정`).
- PR 브랜치를 base 에 맞출 때(base 갱신 · 아래 PR 이 squash 머지된 뒤 쌓인 PR 정리)는 **merge 커밋이 아니라 rebase** 한다. squash 된 조상 위로 merge 하면 충돌이 나거나 변경이 조용히 되돌려질 수 있다. 스택 PR 은 `git rebase --onto origin/<base> <이전 아래 PR 끝 커밋>`. push 는 `git push --force-with-lease origin <브랜치>` 만 쓰고 (브랜치 생략 · `--force` · `-f` 는 훅이 막는다), 훅의 확인 창에서 사용자가 승인한다 (`config.json` `git.force_push: "ask"`). base 를 바꿀 때는 push **전에** `gh pr edit --base` 한다 (base 만 바꾸면 PR CI 가 다시 돌지 않는다).
- 긴급 수정만 `hotfix/*` (`main` 에서 분기, 커밋 1개) → `main`. 승격(`dev → staging` · `staging → main`)은 사용자가 요청할 때만.
- 머지 방식 · 승격 · hotfix · backmerge 절차는 `docs/Deployment/CI.md` 를 따른다.

## 기능 목록

관리하지 않는다 (기능은 `Kkobungdan/Presentation/` 폴더 구조로 본다).
