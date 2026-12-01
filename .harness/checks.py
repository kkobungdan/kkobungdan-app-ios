"""꼬붕단 전용 결정적 검사 — 코어 · iOS 팩 검사에 더해 실행된다 (`harness check-code` · verify · 훅 · CI).

- text-style: Presentation · 공용 컴포넌트에서 `.font(...)` 대신 `.textStyle(...)` (swiftui.md)
- contract-test: 새 `*ResponseDTO` 를 OpenAPIContractTests 에 등록 (api.md)
- layer: Domain 이 DTO · HTTPClient · DIContainer · DummyBackendStore 를, Presentation 이 DTO · HTTPClient 를 참조 (architecture.md)
  Domain 의 SwiftUI · UIKit import 는 config.json `layers` 가 검사한다.
- preview-placement: `#Preview` 뒤에 다른 최상위 선언 (swiftui.md)
"""
import re

APP = "Kkobungdan/"
PRESENTATION = (APP + "Presentation/", APP + "Common/Components/")
DOMAIN = APP + "Domain/"
CONTRACT_TESTS = "KkobungdanTests/OpenAPIContractTests.swift"

FONT_RE = re.compile(r"\.font\(")
RESPONSE_DTO_RE = re.compile(r"^\s*(?:public\s+|internal\s+)?struct\s+(\w+ResponseDTO)\b")
DOMAIN_REF_RE = re.compile(r"\b(\w+DTO|HTTPClient|DIContainer|DummyBackendStore)\b")
PRESENTATION_REF_RE = re.compile(r"\b(\w+DTO|HTTPClient)\b")
TOP_DECL_RE = re.compile(
    r"^(?:@\w+\s+)*(?:private\s+|fileprivate\s+|public\s+|final\s+)*(struct|class|enum|extension|actor|protocol)\s")


def check(ctx):
    contract = None
    for path, lines in sorted(ctx.added.items()):
        if not (path.startswith(APP) and path.endswith(".swift")):
            continue
        presentation = path.startswith(PRESENTATION)
        domain = path.startswith(DOMAIN)
        for no, text in lines:
            if ctx.is_comment(text):
                continue
            if presentation and FONT_RE.search(text):
                ctx.report("text-style", path, no, ".font(...) 대신 .textStyle(...) 을 쓴다", ".harness/rules/swiftui.md")
            if "/DTO/" in path and (m := RESPONSE_DTO_RE.match(text)):
                if contract is None:
                    contract = "\n".join(t for _, t in ctx.whole_file(CONTRACT_TESTS))
                if m.group(1) not in contract:
                    ctx.report("contract-test", path, no, f"{m.group(1)} 을 OpenAPIContractTests 에 등록하지 않았다",
                               ".harness/rules/api.md")
            if domain and DOMAIN_REF_RE.search(text):
                ctx.report("layer", path, no, "Domain 이 Data 계층(DTO · HTTPClient · DIContainer · DummyBackendStore)을 참조한다",
                           ".harness/rules/architecture.md")
            if presentation and PRESENTATION_REF_RE.search(text):
                ctx.report("layer", path, no, "Presentation 이 DTO · HTTPClient 를 직접 쓴다", ".harness/rules/architecture.md")
        if any("#Preview" in t for _, t in lines):
            seen = False
            for no, text in ctx.whole_file(path):
                if text.startswith("#Preview"):
                    seen = True
                elif seen and TOP_DECL_RE.match(text):
                    ctx.report("preview-placement", path, no, "#Preview 뒤에 다른 선언이 있다", ".harness/rules/swiftui.md")
                    break
