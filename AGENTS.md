# Kkobungdan iOS — 에이전트 지침 (Codex 등)

이 프로젝트는 **하네스**(`.harness/`)로 규칙 · 작업 절차 · 검증을 관리한다. Claude Code 와 같은 원본을 쓴다.
Codex 는 이 파일만 자동으로 읽으므로 아래 순서를 따른다.

1. 작업을 시작하기 전에 "항상 읽는 규칙" 두 개를 읽는다.
2. 작업 대상에 해당하는 규칙만 표에서 골라 추가로 읽는다. 해당하지 않는 규칙은 읽지 않는다.
3. 작업이 스킬 표에 해당하면 그 `SKILL.md` 를 읽고 절차대로 진행한다.
4. **설계가 끝나지 않았으면**(`.harness/config.json` 의 `design_done: false`) 기능을 만들기 전에 `project-design` 스킬부터 한다.

## 하네스 (자동 생성 — 하네스 버전에 맞춰 `harness sync` 가 다시 쓴다)

<!-- harness:start — `.harness/core/harness sync` 가 생성한다. 이 블록은 직접 고치지 않는다 -->
### 훅이 없는 도구(Codex)에서 지킬 것 — Claude 는 훅이 대신 한다

- 작업을 마치기 전에 `.harness/core/harness verify` 를 실행하고 통과시킨다. 빌드 · 전체 테스트는 로컬에서 돌리지 않는다 (CI).
- 커밋 · push 는 git 훅이 다시 검사한다. `--no-verify` 로 우회하지 않는다.
- `core.md` 의 "사용자 승인 없이 하지 않는다" 와 보호 파일을 스스로 지킨다. `.harness/core/` 는 고치지 않는다.
- 질문이 필요한 스킬(예: `project-design`)은 선택지를 번호 목록으로 보여 주고 답을 기다린다.
- 작업 규모를 `.harness/core/harness work lane <S|M|L>` 로 선언한다. 완료 조건(L: reviewer PASS · 리뷰 뒤 소스 불변 · 관련 테스트 통과 기록 / 모든 규모: verify 통과)은 push 때 git 훅이 확인한다.
- L 경로 계획: `.harness/core/harness work plan-start` → `planner` 형식대로 계획 파일에 쓰고 승인받는다. 독립 리뷰: 구현한 세션이 아니라 **새 세션**에서 `.harness/core/harness work review-start` 로 라운드 · 보고서 경로를 받고 `reviewer` 지침대로 한다 (최대 3라운드).

### 항상 읽는 규칙

- [`core.md`](.harness/core/rules/core.md) — 모든 프로젝트 공통 — 작업 범위 · 승인 필요 작업 · Secret · 작업 경로와 역할 · Git · 검증 · 규칙 관리 (하네스 코어, 항상 로드)
- [`project.md`](.harness/rules/project.md) — 이 프로젝트의 개요 · 도메인 용어 · 핵심 결정 · 브랜치 전략 · 기능 목록 (프로젝트 소유, 항상 로드)

### 작업 대상별 규칙 — 해당할 때만 읽는다

| 규칙 | 대상 (`paths`) | 내용 |
|---|---|---|
| [`platform.md`](.harness/core/packs/ios/rules/platform.md) | `*.xcodeproj/**` · `*.xcworkspace/**` · `**/*.xcconfig` · `**/*.entitlements` · `**/Info.plist` · `Package.swift` · `Podfile` · `fastlane/**` · `.github/**` | 플랫폼 · 배포 설정 — Xcode 프로젝트 · 서명 · 번들 ID · 권한 · entitlements · xcconfig 환경 · 의존성 · CI/CD (위험 영역, L 경로) |
| [`swift.md`](.harness/core/packs/ios/rules/swift.md) | `**/*.swift` | Swift · SwiftUI 공통 — 포맷 · 린트 · 로깅 · 오류 · 옵셔널 · 동시성 · 화면 · 설정 값 · 의존성 · 비밀 값 |
| [`testing.md`](.harness/core/packs/ios/rules/testing.md) | `**/*Tests/**` · `**/*Tests.swift` | iOS 테스트 — XCTest · Swift Testing 구성 · 등록 · 가짜 객체 · TDD 실행 방법 |
| [`api.md`](.harness/rules/api.md) | `Kkobungdan/Data/**` · `KkobungdanTests/OpenAPIContractTests.swift` · `KkobungdanTests/Contract/**` · `Scripts/sync-openapi.py` | API 연동 — OpenAPI 스펙 · DTO · 엔티티 매핑 · 오류 처리 · 계약 테스트 |
| [`architecture.md`](.harness/rules/architecture.md) | `Kkobungdan/Domain/**` · `Kkobungdan/Data/**` · `Kkobungdan/Presentation/**/*ViewModel.swift` · `Kkobungdan/Presentation/Routing/**` | 아키텍처 — 계층(Presentation · Domain · Data) 의존 방향 · DI · 라우팅 |
| [`cicd.md`](.harness/rules/cicd.md) | `.github/**` · `Scripts/ci/**` · `fastlane/**` · `docs/Deployment/CI.md` · `docs/Deployment/CD.md` · `Gemfile` · `Gemfile.lock` · `Kkobungdan.xcodeproj/project.pbxproj` · `Kkobungdan/Info.plist` · `Kkobungdan/GoogleService-Info.plist` · `Kkobungdan/Secrets.example.xcconfig` | CI/CD · 브랜치 정책 — Merge Queue · 필수 검사 · 배포 워크플로 · 서명 (위험 영역) |
| [`concurrency.md`](.harness/rules/concurrency.md) | `Kkobungdan/Data/**` · `Kkobungdan/Presentation/**/*ViewModel.swift` · `Kkobungdan/Common/Token/**` · `Kkobungdan/Common/Notification/**` · `Kkobungdan/AppDelegate.swift` · `Kkobungdan/KkobungdanApp.swift` | Swift Concurrency — MainActor 기본 격리 · actor 재진입 · 진행 중 작업 공유 |
| [`dummy-backend.md`](.harness/rules/dummy-backend.md) | `Kkobungdan/Data/Common/Dummy/**` · `Kkobungdan/Data/**/Test*RepositoryImpl.swift` · `Kkobungdan/Data/Common/DIContainer.swift` | 더미 백엔드(DummyBackendStore) — 단일 DB · cascade 역할과 경계 |
| [`reason-survey.md`](.harness/rules/reason-survey.md) | `Kkobungdan/Presentation/Report/**` · `Kkobungdan/Presentation/Withdraw/**` · `Kkobungdan/Presentation/MissionAbort/**` · `Kkobungdan/Common/Components/ReasonSurveyLayout.swift` · `Kkobungdan/Data/Report/**` · `Kkobungdan/Data/DisputeSurvey/**` · `Kkobungdan/Data/User/**` · `Kkobungdan/Domain/Report/**` · `Kkobungdan/Domain/DisputeSurvey/**` · `Kkobungdan/Domain/User/**` | 사유 입력(분쟁 · 신고 · 탈퇴) — 공통 정책 · 화면 · API |
| [`swift-style.md`](.harness/rules/swift-style.md) | `**/*.swift` | 꼬붕단 Swift 컨벤션 — 포맷 설정 위치 · 테스트 들여쓰기 · 한국어 주석 · Logger |
| [`swiftui.md`](.harness/rules/swiftui.md) | `Kkobungdan/Presentation/**` · `Kkobungdan/Common/Components/**` · `Kkobungdan/Common/Extensions/View+*.swift` · `Kkobungdan/Common/Extensions/UIColor+AppColors.swift` · `Kkobungdan/Common/Consts/**` | 꼬붕단 SwiftUI — 기존 스타일 · 디자인 토큰 · textStyle · 컴포넌트 · Preview 위치 |
| [`testing.md`](.harness/rules/testing.md) | `KkobungdanTests/**` | 꼬붕단 테스트 — XCTest 이름 · 스텁 · 공유 상태 정리 · 계약 픽스처 |

### 작업 절차 (스킬) — 해당하는 작업이면 시작할 때 읽고 절차대로 한다

| 스킬 | 언제 |
|---|---|
| [`bugfix`](.harness/core/skills/bugfix/SKILL.md) | 버그를 재현 테스트부터 고친다. 증상 · 크래시 · 잘못된 동작 · 서버 오류 처리 문제를 받았을 때 사용. |
| [`feature`](.harness/core/skills/feature/SKILL.md) | 기능 추가 · 변경 · 리팩토링을 TDD 로 진행한다. 화면 · 상태 · 도메인 로직 · 데이터 계층을 새로 만들거나 바꿀 때 사용. 버그는 bugfix, 설계 전이면 project-design 먼저. |
| [`feedback`](.harness/core/skills/feedback/SKILL.md) | 에이전트 실수 · 규칙 위반 · 반복되는 리뷰 지적을 재발 방지 수단(검사 · 테스트 · 훅 · 규칙)으로 되돌린다. 사용자가 실수를 지적하거나, reviewer · CI 가 같은 유형 문제를 찾았거나, 규칙과 실제 코드가 어긋난 것을 발견했을 때 사용. |
| [`pr`](.harness/core/skills/pr/SKILL.md) | 작업을 커밋하고 PR 을 만든다. 사용자가 커밋 · PR 을 요청했을 때만 사용. 머지 · 배포는 하지 않는다. |
| [`project-design`](.harness/core/packs/ios/skills/project-design/SKILL.md) | 새 iOS 앱의 설계부터 시작한다 — 무엇을 만들지 듣고, UI · 상태 구조 · 폴더 계층 · 내비게이션 · 데이터 · 브랜치 등을 선택지로 물어 사용자가 고르게 한 뒤, 결정 기록 · 프로젝트 규칙 · 설정 · Xcode 앱 골격을 만든다. config.json 의 design_done 이 false 이거나, 사용자가 "앱을 만들고 싶다" · "설계부터" · "구조를 다시 정하자" 고 할 때, 기존 iOS 앱에 하네스를 막 넣었을 때 사용. |
| [`api-sync`](.harness/skills/api-sync/SKILL.md) | 꼬붕단 서버 OpenAPI 스펙 변경을 iOS DTO · 엔티티 · 계약 테스트에 반영한다. 서버 API 추가 · 변경, 계약 테스트 실패, "서버 계약 업데이트" 요청 때 사용. |

### 역할

| 역할 | 하는 일 |
|---|---|
| [`planner`](.harness/core/agents/planner.md) | L 규모 작업(여러 계층 · 위험 영역)의 구현 계획을 세워 계획 파일에 쓴다. 코드를 읽기만 하고 고치지 않는다. 요구사항 체크리스트 · 영향 파일 · 적용 규칙 · 테스트 계획 · 위험 · 질문. |
| [`reviewer`](.harness/core/agents/reviewer.md) | 변경분을 구현자와 독립적으로 검증한다. 검사 · 관련 테스트를 직접 실행하고 요구사항 충족 · 규칙 위반 · 결함을 BLOCKER/MAJOR/MINOR 로 판정해 보고서 파일에 쓴다. 기능 코드 · 기존 테스트를 고치지 않는다. |
<!-- harness:end -->

## 프로젝트 전용 지침 (Codex)

없음. 생기면 여기에 적는다. 모든 에이전트에 공통인 규칙은 `.harness/rules/` 에 둔다.
