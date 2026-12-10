//
//  ReportViewModel.swift
//  Kkobungdan
//
//  신고 사유 선택 화면 상태. 신고 사유 조회 + 신고 제출을 담당한다.
//  게시글 · 대화 신고가 같은 화면 · 같은 사유 규칙을 쓰고, 대상(`ReportTarget`)에 따라 API 만 다르다.
//

import Foundation

@Observable
final class ReportViewModel: LoadableViewModel {
  /// 신고 대상 (게시글 · 대화방).
  let target: ReportTarget

  private let fetchReasonsUseCase: FetchReportReasonsUseCase
  private let fetchChatReasonsUseCase: FetchChatReportReasonsUseCase
  private let submitProposalReportUseCase: SubmitProposalReportUseCase
  private let submitChatReportUseCase: SubmitChatReportUseCase

  var reasons: [ReportReason] = []
  var selectedReasonID: Int64?
  var detail: String = ""
  var isLoading: Bool = false
  var isSubmitting: Bool = false
  var didSubmit: Bool = false
  var errorMessage: String?

  static let detailMaxLength = 500

  init(
    target: ReportTarget,
    fetchReasonsUseCase: FetchReportReasonsUseCase,
    fetchChatReasonsUseCase: FetchChatReportReasonsUseCase,
    submitProposalReportUseCase: SubmitProposalReportUseCase,
    submitChatReportUseCase: SubmitChatReportUseCase
  ) {
    self.target = target
    self.fetchReasonsUseCase = fetchReasonsUseCase
    self.fetchChatReasonsUseCase = fetchChatReasonsUseCase
    self.submitProposalReportUseCase = submitProposalReportUseCase
    self.submitChatReportUseCase = submitChatReportUseCase
  }

  private var selectedReason: ReportReason? {
    reasons.first { $0.id == selectedReasonID }
  }

  /// 선택한 사유가 상세 사유 작성을 요구하는지 여부. 서버가 내려주는 `requiresDetail` 을 그대로 쓴다.
  /// 상세 사유 입력은 어떤 사유를 골라도 가능하고, 이 값은 "작성 필수" 여부만 가른다.
  /// 서버도 같은 `requires_detail` 컬럼으로 검증한다 — 위반 시 400 VALIDATION_ERROR(details: detailReason).
  /// 즉 이 가드는 UX 용이고, 서버가 이중 방어다.
  var isDetailRequired: Bool {
    selectedReason?.requiresDetail ?? false
  }

  private var trimmedDetail: String {
    detail.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// 제출 가능 여부 — 사유를 선택해야 하고, 기타는 상세 사유 작성이 필수다.
  var canSubmit: Bool {
    guard selectedReason != nil else {
      return false
    }
    if isDetailRequired {
      return !trimmedDetail.isEmpty
    }
    return true
  }

  @MainActor
  func load() async {
    guard reasons.isEmpty else {
      return
    }
    await withLoading(fallback: "신고 사유를 불러오지 못했습니다.") {
      switch target {
      case .proposal:
        reasons = try await fetchReasonsUseCase.execute()
      case .chatRoom:
        reasons = try await fetchChatReasonsUseCase.execute()
      }
    }
  }

  func select(_ reason: ReportReason) {
    selectedReasonID = reason.id
  }

  @MainActor
  func submit() async {
    guard canSubmit, !isSubmitting, let reasonID = selectedReasonID else {
      return
    }
    isSubmitting = true
    errorMessage = nil
    do {
      // 서버 detailReason 은 optional — 작성한 경우에만 보내고, 비었으면 키를 생략한다.
      let detailReason = trimmedDetail.isEmpty ? nil : trimmedDetail
      switch target {
      case let .proposal(proposalID):
        try await submitProposalReportUseCase.execute(
          proposalID: proposalID,
          reasonQuestionID: reasonID,
          detailReason: detailReason
        )
      case let .chatRoom(roomID):
        try await submitChatReportUseCase.execute(
          roomID: roomID,
          reasonQuestionID: reasonID,
          detailReason: detailReason
        )
      }
      didSubmit = true
    } catch {
      errorMessage = error.userMessage(fallback: "신고 접수에 실패했습니다. 잠시 후 다시 시도해 주세요.")
    }
    isSubmitting = false
  }
}
