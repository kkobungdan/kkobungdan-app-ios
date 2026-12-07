//
//  ActivityView.swift
//  Kkobungdan
//
//  Created by 김가희 on 4/27/26.
//

import SwiftUI

struct ActivityView: View {
  @State private var proposalsViewModel: MyProposalsViewModel
  @State private var offersViewModel: MyOffersViewModel
  @Binding var segment: ActivitySegment
  @Binding var filter: ActivityStatusFilter

  var onSelectOrdererProposal: (Int64) -> Void = { _ in }
  var onSelectRunnerItem: (_ proposalID: Int64, _ offerID: Int64) -> Void = { _, _ in }

  private struct SegmentAnchorPreferenceKey: PreferenceKey {
    static var defaultValue: [ActivitySegment: Anchor<CGRect>] = [:]

    static func reduce(
      value: inout [ActivitySegment: Anchor<CGRect>],
      nextValue: () -> [ActivitySegment: Anchor<CGRect>]
    ) {
      value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
  }

  init(
    proposalsViewModel: MyProposalsViewModel,
    offersViewModel: MyOffersViewModel,
    segment: Binding<ActivitySegment> = .constant(.orderer),
    filter: Binding<ActivityStatusFilter> = .constant(.all),
    onSelectOrdererProposal: @escaping (Int64) -> Void = { _ in },
    onSelectRunnerItem: @escaping (_ proposalID: Int64, _ offerID: Int64) -> Void = { _, _ in }
  ) {
    _proposalsViewModel = State(initialValue: proposalsViewModel)
    _offersViewModel = State(initialValue: offersViewModel)
    _segment = segment
    _filter = filter
    self.onSelectOrdererProposal = onSelectOrdererProposal
    self.onSelectRunnerItem = onSelectRunnerItem
  }

  var body: some View {
    VStack(spacing: 0) {
      TabPageHeader(title: "내 활동")

      segmentControl

      filterChips

      ScrollView {
        VStack(spacing: 12) {
          contentSection
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.gray000)
      .refreshable {
        await reloadCurrentSegment()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.gray000)
    // 세그먼트·카테고리가 바뀔 때마다 해당 목록을 status 필터를 적용해 다시 조회한다.
    .task(id: "\(segment.rawValue)-\(filter.rawValue)") {
      await reloadCurrentSegment()
    }
    .errorToast($proposalsViewModel.errorMessage)
    .errorToast($offersViewModel.errorMessage)
  }

  private func reloadCurrentSegment() async {
    switch segment {
    case .orderer:
      await proposalsViewModel.load(status: filter.proposalStatuses)
    case .runner:
      await offersViewModel.load(status: filter.offerStatuses)
    }
  }

  @ViewBuilder
  private var contentSection: some View {
    switch segment {
    case .orderer:
      myProposalsContent
    case .runner:
      myOffersContent
    }
  }

  @ViewBuilder
  private var myProposalsContent: some View {
    let items = proposalsViewModel.myProposals
    if proposalsViewModel.isLoading, items.isEmpty {
      ProgressView().padding(.top, 40)
        .frame(maxWidth: .infinity)
    } else if items.isEmpty {
      Text("아직 등록한 요청이 없어요.")
        .textStyle(.body3)
        .foregroundColor(Color.gray500)
        .padding(.top, 40)
        .frame(maxWidth: .infinity)
    } else {
      ForEach(items) { proposal in
        card(for: proposal)
          .contentShape(Rectangle())
          .onTapGesture {
            onSelectOrdererProposal(proposal.id)
          }
      }
    }
  }

  @ViewBuilder
  private var myOffersContent: some View {
    let items = offersViewModel.myOffers
    if offersViewModel.isLoading, items.isEmpty {
      ProgressView().padding(.top, 40)
        .frame(maxWidth: .infinity)
    } else if items.isEmpty {
      Text("아직 지원한 의뢰가 없어요.")
        .textStyle(.body3)
        .foregroundColor(Color.gray500)
        .padding(.top, 40)
        .frame(maxWidth: .infinity)
    } else {
      ForEach(items) { offer in
        card(for: offer)
          .contentShape(Rectangle())
          .onTapGesture {
            onSelectRunnerItem(offer.proposalID, offer.id)
          }
      }
    }
  }

  private var segmentControl: some View {
    HStack(spacing: 0) {
      ForEach(ActivitySegment.allCases, id: \.self) { item in
        let isSelected = item == segment
        Button {
          segment = item
          filter = .all
        } label: {
          VStack(spacing: 0) {
            Text(item.title)
              .textStyle(.heading5)
              .foregroundColor(isSelected ? Color.gray900 : Color.gray500)
              .padding(8)
          }
          .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
        .anchorPreference(key: SegmentAnchorPreferenceKey.self, value: .bounds) { anchor in
          [item: anchor]
        }
      }
    }
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color.gray200).frame(height: 1)
    }
    .overlayPreferenceValue(SegmentAnchorPreferenceKey.self) { anchors in
      GeometryReader { proxy in
        if let anchor = anchors[segment] {
          let frame = proxy[anchor]
          Rectangle()
            .fill(Color.gray900)
            .frame(width: frame.width, height: 2)
            .position(x: frame.midX, y: proxy.size.height - 1)
        }
      }
    }
    .background(Color.gray000)
  }

  private var filterChips: some View {
    let cases = segment == .orderer ? ActivityStatusFilter.ordererCases : ActivityStatusFilter.runnerCases
    return FilterChips(items: cases, selection: $filter) { $0.rawValue }
      .padding(.top, 16)
      .padding(.bottom, 4)
      .background(Color.gray000)
  }

  private func card(for proposal: MyProposal) -> some View {
    ProposalCard(
      title: proposal.title,
      description: proposal.content,
      date: DisplayFormatter.dateString(proposal.deadline),
      time: DisplayFormatter.timeString(proposal.deadline),
      fee: DisplayFormatter.feeString(proposal.errandFee),
      badges: ActivityStatusBadge.badges(proposalStatus: proposal.status)
    )
  }

  private func card(for offer: MyOffer) -> some View {
    let proposal = offersViewModel.proposalByOfferID[offer.id]
    return ProposalCard(
      title: proposal?.title ?? "",
      description: proposal?.content ?? "",
      date: DisplayFormatter.dateString(proposal?.deadline ?? offer.createdAt),
      time: DisplayFormatter.timeString(proposal?.deadline ?? offer.createdAt),
      fee: proposal.map { DisplayFormatter.feeString($0.errandFee) } ?? "",
      badges: [ActivityStatusBadge.badge(offerStatus: offer.status)]
    )
  }
}

#Preview {
  ActivityView(
    proposalsViewModel: MyProposalsViewModel(
      fetchMyProposalsUseCase: FetchMyProposalsUseCase(repository: DIContainer.activityRepository)
    ),
    offersViewModel: MyOffersViewModel(
      fetchMyOffersUseCase: FetchMyOffersUseCase(repository: DIContainer.activityRepository),
      fetchProposalDetailUseCase: FetchProposalDetailUseCase(repository: DIContainer.proposalRepository)
    )
  )
}
