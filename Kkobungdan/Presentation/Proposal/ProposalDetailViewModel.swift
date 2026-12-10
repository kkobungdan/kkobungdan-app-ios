//
//  ProposalDetailViewModel.swift
//  Kkobungdan
//
//  Created by 김가희 on 4/22/26.
//

import Foundation
import OSLog

private let proposalDetailLogger = Logger(subsystem: "com.kkobungdan.Kkobungdan", category: "Proposal")

@Observable
final class ProposalDetailViewModel: LoadableViewModel {
  let proposalID: Int64

  var proposal: ProposalDetail?
  var isLoading: Bool = false
  var errorMessage: String?
  /// 이 요청에 대한 내 지원 ID (상태 무관 — 재지원 불가라 한 건). 있으면 내 지원 상세로 교체된다.
  var myOfferID: Int64?
  /// '지원하기' 를 누른 뒤 정산 계좌를 확인하는 중 (버튼을 막는다).
  private(set) var isCheckingAccount: Bool = false

  var isMine: Bool {
    guard let proposal else {
      return false
    }
    return proposal.ordererID == tokenStorage.userID
  }

  private let fetchDetailUseCase: FetchProposalDetailUseCase
  private let fetchOffersByProposalUseCase: FetchOffersByProposalUseCase
  private let fetchSettlementAccountUseCase: FetchSettlementAccountUseCase
  private let tokenStorage: TokenStorage

  init(
    proposalID: Int64,
    fetchDetailUseCase: FetchProposalDetailUseCase,
    fetchOffersByProposalUseCase: FetchOffersByProposalUseCase,
    fetchSettlementAccountUseCase: FetchSettlementAccountUseCase,
    tokenStorage: TokenStorage = .shared
  ) {
    self.proposalID = proposalID
    self.fetchDetailUseCase = fetchDetailUseCase
    self.fetchOffersByProposalUseCase = fetchOffersByProposalUseCase
    self.fetchSettlementAccountUseCase = fetchSettlementAccountUseCase
    self.tokenStorage = tokenStorage
  }

  @MainActor
  func load() async {
    await withLoading(fallback: "요청 상세를 불러오지 못했어요.") {
      async let proposalTask = fetchDetailUseCase.execute(id: proposalID)
      async let offersTask = fetchOffersByProposalUseCase.execute(proposalID: proposalID)
      let (proposal, offers) = try await (proposalTask, offersTask)
      self.proposal = proposal
      let currentUserID = tokenStorage.userID
      myOfferID = offers.last { $0.runnerID == currentUserID }?.id
    }
  }

  /// 지원하기 전에 정산 계좌 등록 화면을 거칠지. 계좌가 이미 있으면 건너뛴다.
  /// 확인하지 못하면 등록 화면으로 보낸다 — 그 화면이 계좌를 다시 확인하고, 있으면 채워 보여 준다.
  @MainActor
  func needsSettlementAccount() async -> Bool {
    isCheckingAccount = true
    defer { isCheckingAccount = false }
    do {
      return try await fetchSettlementAccountUseCase.execute() == nil
    } catch {
      proposalDetailLogger.warning("지원 전 정산 계좌 확인 실패, 계좌 등록 화면으로 보낸다: \(error)")
      return true
    }
  }
}
