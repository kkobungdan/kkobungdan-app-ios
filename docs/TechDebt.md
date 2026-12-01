# 기술부채

해결하면 항목을 지운다.

| 항목 | 내용 | 임시 처리 | 해결 시점 |
|---|---|---|---|
| 알림 타입 3종 미반영 | 서버 `NotificationType` 에 `proposal_cancelled_by_user` · `proposal_cancelled_by_admin` · `refund_completed` 가 추가됐다. 앱은 `.unknown` 으로 받아 목록은 깨지지 않지만 아이콘 · 이동 처리가 없다. | `OpenAPIContractTests` `NotificationType` 의 `knownMissingValues` | 채팅 서버 연동 작업 다음 |
