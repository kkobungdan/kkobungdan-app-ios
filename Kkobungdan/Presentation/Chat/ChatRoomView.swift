//
//  ChatRoomView.swift
//  Kkobungdan
//
//  채팅 상세. 상단 요청 요약 → 메시지 → 하단 액션 바 → 입력창(종료 시 종료 안내).
//

import SwiftUI

// 화면 요소가 많아 본문이 길다. 길이 제한 때문에 extension 으로 쪼개지 않으려고 이 타입만 끈다.
// swiftlint:disable:next type_body_length
struct ChatRoomView: View {
  @State private var viewModel: ChatRoomViewModel
  @State private var isCancelConfirmPresented: Bool = false
  @State private var isAcceptModalPresented: Bool = false
  @State private var isCompleteModalPresented: Bool = false
  @State private var isMenuPresented: Bool = false
  @State private var isBlockConfirmPresented: Bool = false
  @State private var isUnblockConfirmPresented: Bool = false
  /// 재전송 · 삭제 메뉴를 연 실패 메시지
  @State private var failedMessageForMenu: PendingChatMessage?
  @FocusState private var isInputFocused: Bool
  @Environment(\.scenePhase) private var scenePhase
  /// 한 번이라도 맨 위 근처를 벗어났는지. 진입 직후 첫 레이아웃이 잠깐 맨 위에 그려져도 이전 메시지를 부르지 않게 한다.
  @State private var hasLeftTop = false
  var onBack: () -> Void = {}
  /// 메뉴 '대화 신고' → 신고 화면 (완료하면 이 대화방으로 돌아온다).
  var onReport: () -> Void = {}
  /// 요청 요약 바·'임무 보기' → 내 입장의 상세 화면(행님: 내 요청 상세, 꼬붕: 내 지원 상세).
  var onOpenMission: (ChatRoomDetail) -> Void = { _ in }

  init(
    viewModel: ChatRoomViewModel,
    onBack: @escaping () -> Void = {},
    onReport: @escaping () -> Void = {},
    onOpenMission: @escaping (ChatRoomDetail) -> Void = { _ in }
  ) {
    _viewModel = State(initialValue: viewModel)
    self.onBack = onBack
    self.onReport = onReport
    self.onOpenMission = onOpenMission
  }

  var body: some View {
    ZStack {
      contentView

      if isAcceptModalPresented, let room = viewModel.room {
        RunnerSelectModal(
          runnerName: room.partnerName,
          onCancel: { isAcceptModalPresented = false },
          onConfirm: {
            Task {
              await viewModel.acceptOffer()
              isAcceptModalPresented = false
            }
          }
        )
      }

      if isCompleteModalPresented, let room = viewModel.room {
        MissionCompleteModal(
          title: room.myRole == .runner ? "임무 완료 처리하시겠습니까?" : "진행 완료 처리하시겠습니까?",
          isRunner: room.myRole == .runner,
          infoTitle: "취소 안내",
          infoContent: "완료 처리 후 취소가 불가능하며 문제 발생 시 고객센터 이메일로 문의 부탁드립니다.",
          onCancel: { isCompleteModalPresented = false },
          onConfirm: {
            Task {
              await viewModel.completeMission()
              isCompleteModalPresented = false
            }
          }
        )
      }

      if let failed = failedMessageForMenu {
        ActionListSheet(
          title: "메시지를 보내지 못했어요",
          subtitle: failed.text,
          items: [
            ActionListSheetItem(title: "다시 보내기") {
              failedMessageForMenu = nil
              Task { await viewModel.retry(clientMessageID: failed.clientMessageID) }
            },
            ActionListSheetItem(title: "삭제", isDestructive: true) {
              failedMessageForMenu = nil
              viewModel.deletePending(clientMessageID: failed.clientMessageID)
            }
          ],
          onClose: { failedMessageForMenu = nil }
        )
      }

      if isMenuPresented, let room = viewModel.room {
        ActionListSheet(
          title: "채팅 관리",
          subtitle: menuSubtitle(room),
          items: menuItems(room),
          onClose: { isMenuPresented = false }
        )
      }
    }
    .errorToast($viewModel.errorMessage)
    .toast($viewModel.noticeMessage)
  }

  private var contentView: some View {
    VStack(spacing: 0) {
      header

      if let room = viewModel.room {
        summaryBar(room)
      }

      messageList

      if let action = viewModel.bottomAction {
        actionBar(action)
      }

      if viewModel.room != nil {
        if viewModel.canSendMessage {
          inputBar
        } else {
          closedFooter
        }
      }
    }
    .background(Color.gray000)
    .task {
      await viewModel.load()
    }
    // 실시간 사건(새 메시지 · 방 상태 · 상대 읽음)을 받는다. 화면을 떠나면 구독이 끝난다.
    .task {
      await viewModel.observeEvents()
    }
    // 지금 보고 있는 방을 알린다 — 이 방의 푸시는 배너 없이 바로 새 메시지로 받는다.
    .onAppear {
      PushRouteStore.shared.visibleChatRoomID = viewModel.roomID
    }
    .onDisappear {
      // 다른 방으로 바로 넘어가면 새 방의 onAppear 가 먼저 불릴 수 있어 내 방일 때만 지운다.
      if PushRouteStore.shared.visibleChatRoomID == viewModel.roomID {
        PushRouteStore.shared.visibleChatRoomID = nil
      }
    }
    .onChange(of: PushRouteStore.shared.visibleRoomPush) { _, push in
      guard let push, push.roomID == viewModel.roomID else {
        return
      }
      Task { await viewModel.handlePush(messageID: push.messageID, seq: push.seq) }
    }
    // 폴링 없이 앱으로 돌아올 때 새 메시지를 받는다.
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        Task { await viewModel.refreshNewMessages() }
      }
    }
    .alert("지원을 취소할까요?", isPresented: $isCancelConfirmPresented) {
      Button("취소", role: .cancel) {}
      Button("지원 취소", role: .destructive) {
        Task { await viewModel.cancelOffer() }
      }
    } message: {
      Text("지원을 취소하면 되돌릴 수 없어요.")
    }
    .alert("\(viewModel.room?.partnerName ?? "")님을 차단할까요?", isPresented: $isBlockConfirmPresented) {
      Button("취소", role: .cancel) {}
      Button("차단", role: .destructive) {
        Task { await viewModel.blockPartner() }
      }
    } message: {
      Text("차단하면 서로 채팅을 보낼 수 없어요. 상대에게는 알리지 않아요.")
    }
    .alert("\(viewModel.room?.partnerName ?? "")님의 차단을 해제할까요?", isPresented: $isUnblockConfirmPresented) {
      Button("취소", role: .cancel) {}
      Button("차단 해제") {
        Task { await viewModel.unblockPartner() }
      }
    } message: {
      Text("차단을 해제하면 다시 대화할 수 있어요.")
    }
  }

  // MARK: - Header

  private var header: some View {
    HStack(spacing: 0) {
      Button(action: onBack) {
        Image("icon_previous")
          .resizable()
          .frame(width: 24, height: 24)
          .padding(.top, 8)
          .frame(width: 44, height: 44, alignment: .top)
      }
      .buttonStyle(.plain)

      Text(viewModel.room?.partnerName ?? "")
        .textStyle(.heading3)
        .foregroundColor(.gray900)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)

      Button {
        isMenuPresented = true
      } label: {
        Text("···")
          .textStyle(.symbol1)
          .foregroundColor(.gray900)
          .padding(.horizontal, 6)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)
    }
    .padding(.leading, 8)
    .padding(.trailing, 16)
    .frame(height: 52)
    .background(Color.white)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color.gray200).frame(height: 1)
    }
  }

  private func summaryBar(_ room: ChatRoomDetail) -> some View {
    Button {
      onOpenMission(room)
    } label: {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 0) {
          Text(room.proposalTitle)
            .textStyle(.title7)
            .foregroundColor(.gray900)
            .lineLimit(1)

          Text("\(DisplayFormatter.feeString(room.errandFee)) · \(DisplayFormatter.dateString(room.deadline))")
            .textStyle(.caption7)
            .foregroundColor(.gray500)
            .lineLimit(1)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Badge(
          text: room.badge.text,
          textColor: room.badge.textColor,
          bgColor: room.badge.bgColor,
          iconName: room.badge.iconName
        )

        Text("›")
          .textStyle(.title4)
          .foregroundColor(.gray900)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(minHeight: 66)
      .background(Color.white)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Color.gray200).frame(height: 1)
    }
  }

  // MARK: - Messages

  private var messageList: some View {
    ScrollViewReader { proxy in
      ScrollView {
        // 실제 높이로 배치한다 — LazyVStack 은 안 그려진 줄의 높이를 추정해 맨 아래 시작 위치가 어긋난다.
        // 메시지는 페이지(30개) 단위로만 늘어나 한 번에 그려도 부담이 작다.
        VStack(spacing: 0) {
          if viewModel.room == nil, viewModel.isLoading {
            ProgressView()
              .padding(.top, 40)
          }

          // 이전 메시지가 더 있다는 표시. 불러오기는 스크롤 위치(onScrollGeometryChange)가 정한다.
          if viewModel.hasPrevious {
            ProgressView()
              .padding(.vertical, 12)
          }

          ForEach(Array(viewModel.items.enumerated()), id: \.element.id) { index, item in
            switch item {
            case let .date(date):
              Text(DisplayFormatter.dateString(date))
                .textStyle(.caption8)
                .foregroundColor(.gray400)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            case let .message(message):
              messageRow(message)
                .padding(.top, topSpacing(for: message, at: index))
                .id(item.id)
            case let .pending(pending):
              pendingRow(pending)
                .padding(.top, 20)
                .id(item.id)
            }
          }

          // 목록 아래 여백. 맨 아래로 내릴 때는 마지막 메시지가 아니라 여기까지 내린다 (여백만큼 더 내려가지 않게).
          Color.clear
            .frame(height: 16)
            .id(Self.bottomID)
        }
        .padding(.horizontal, 16)
      }
      .scrollDismissesKeyboard(.interactively)
      .frame(maxHeight: .infinity)
      // 대화는 위에서부터 쌓이고(짧으면 위 정렬), 넘치면 처음부터 맨 아래에서 시작한다.
      // 내용 크기가 바뀌면 아래 기준으로 위치를 지킨다 — 이전 메시지를 위에 붙여도 보던 메시지가 그대로 보인다.
      .defaultScrollAnchor(.bottom, for: .initialOffset)
      .defaultScrollAnchor(.bottom, for: .sizeChanges)
      // 맨 위 근처에 닿는 순간에만 이전 메시지를 부른다 (붙이면 위치가 지켜져 다시 닿기 전까지 부르지 않는다).
      .onScrollGeometryChange(for: Bool.self) { geometry in
        geometry.contentSize.height > geometry.containerSize.height
          && geometry.contentOffset.y + geometry.contentInsets.top < Self.loadPreviousThreshold
      } action: { _, isNearTop in
        guard isNearTop else {
          hasLeftTop = true
          return
        }
        guard hasLeftTop else {
          return
        }
        Task { await viewModel.loadPreviousIfNeeded() }
      }
      // 메시지 영역 높이가 바뀌면(대화방을 불러와 요약 · 액션 바 · 입력창이 생기거나 바뀔 때) 직전에 맨 아래를 보고
      // 있었다면 다시 맨 아래로 맞춘다 — 위치는 그대로 두면 아래 메시지가 늘어난 바 높이만큼 잘려 보인다.
      .onScrollGeometryChange(for: MessageListViewport.self) { geometry in
        MessageListViewport(
          containerHeight: geometry.containerSize.height,
          distanceFromBottom: geometry.contentSize.height - geometry.contentOffset.y - geometry.containerSize.height
            + geometry.contentInsets.bottom
        )
      } action: { old, new in
        guard old.containerHeight != new.containerHeight,
              old.distanceFromBottom < Self.stickToBottomDistance,
              !viewModel.items.isEmpty
        else {
          return
        }
        proxy.scrollTo(Self.bottomID, anchor: .bottom)
      }
      // 새 메시지(보내는 중인 것 포함)가 맨 아래에 붙으면 내린다. 처음 불러올 때는 애니메이션 없이.
      .onChange(of: viewModel.items.last?.id) { oldID, lastID in
        guard lastID != nil else {
          return
        }
        if oldID == nil {
          proxy.scrollTo(Self.bottomID, anchor: .bottom)
        } else {
          withAnimation {
            proxy.scrollTo(Self.bottomID, anchor: .bottom)
          }
        }
      }
    }
  }

  @ViewBuilder
  private func messageRow(_ message: ChatMessage) -> some View {
    switch message.sender {
    case .system:
      Text(message.text)
        .textStyle(.caption7)
        .foregroundColor(.gray500)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.gray100)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 10)

    case .me:
      HStack(alignment: .bottom, spacing: 6) {
        Spacer(minLength: 0)

        MyMessageMeta(sentAt: message.sentAt, isUnreadByPartner: viewModel.isUnreadByPartner(message))

        bubble(message.text, isMine: true)
      }

    case .counterpart:
      VStack(alignment: .leading, spacing: 5) {
        Text(viewModel.room?.partnerName ?? "")
          .textStyle(.caption2)
          .foregroundColor(.gray600)

        HStack(alignment: .bottom, spacing: 6) {
          bubble(message.text, isMine: false)

          Text(DisplayFormatter.messageTimeString(message.sentAt))
            .textStyle(.caption9)
            .foregroundColor(.gray400)

          Spacer(minLength: 0)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// 맨 위에서 이 거리 안에 들어오면 이전 메시지를 부른다.
  private static let loadPreviousThreshold: CGFloat = 80
  /// 목록 맨 아래(여백 포함) 스크롤 대상
  private static let bottomID = "message-list-bottom"
  /// 맨 아래에서 이 거리 안이면 '맨 아래를 보고 있다'고 본다.
  private static let stickToBottomDistance: CGFloat = 40

  /// 저장 전 내 메시지. 보내는 중이면 흐리게, 실패하면 경고 아이콘(누르면 다시 보내기 · 삭제).
  private func pendingRow(_ pending: PendingChatMessage) -> some View {
    HStack(alignment: .bottom, spacing: 6) {
      Spacer(minLength: 0)

      if pending.state == .failed {
        Button {
          failedMessageForMenu = pending
        } label: {
          Image("icon_warning")
            .resizable()
            .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("보내지 못한 메시지 — 다시 보내기 또는 삭제")
      }

      bubble(pending.text, isMine: true)
        .opacity(pending.state == .sending ? 0.5 : 1)
    }
  }

  /// 말풍선. 보낸 쪽 위 모서리만 2, 나머지 14. 내 것은 보라 배경, 상대 것은 흰 배경 + 테두리.
  private func bubble(_ text: String, isMine: Bool) -> some View {
    let shape = UnevenRoundedRectangle(
      topLeadingRadius: isMine ? 14 : 2,
      bottomLeadingRadius: 14,
      bottomTrailingRadius: 14,
      topTrailingRadius: isMine ? 2 : 14
    )
    return CappedWidthLayout(maxWidth: Self.bubbleTextMaxWidth) {
      Text(text)
        .textStyle(.body6)
        .foregroundColor(isMine ? .white : .gray900)
    }
    .padding(.horizontal, 13)
    .padding(.vertical, 11)
    .background(isMine ? Color.indigo500 : Color.white, in: shape)
    .overlay(shape.stroke(isMine ? Color.indigo500 : Color.gray100, lineWidth: 1))
  }

  /// 말풍선 텍스트 최대 너비 (Figma 252).
  private static let bubbleTextMaxWidth: CGFloat = 252

  /// 메시지 위 간격. 대화 말풍선 바로 다음의 시스템 안내만 16, 나머지는 20.
  private func topSpacing(for message: ChatMessage, at index: Int) -> CGFloat {
    guard message.sender == .system,
          index > 0,
          case let .message(previous) = viewModel.items[index - 1],
          previous.sender != .system
    else {
      return 20
    }
    return 16
  }

  // MARK: - Bottom

  private func actionBar(_ action: ChatRoomBottomAction) -> some View {
    HStack(spacing: 8) {
      Text(action.message)
        .textStyle(.caption2)
        .foregroundColor(.gray600)
        .frame(maxWidth: .infinity, alignment: .leading)

      Button {
        handle(action)
      } label: {
        Text(action.buttonTitle)
          .textStyle(.button3)
          .foregroundColor(.indigo500)
          .padding(.horizontal, 10)
          .frame(height: 32)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 8))
      }
      .buttonStyle(.plain)
      .disabled(viewModel.isPerformingAction)
    }
    .padding(.horizontal, 16)
    .frame(height: 53)
    .background(Color.indigo000)
    .overlay(alignment: .top) {
      Rectangle().fill(Color.indigo100).frame(height: 1)
    }
  }

  private func handle(_ action: ChatRoomBottomAction) {
    switch action {
    case .cancelOffer:
      isCancelConfirmPresented = true
    case .acceptOffer:
      isAcceptModalPresented = true
    case .completeMission:
      isCompleteModalPresented = true
    case .viewMission:
      if let room = viewModel.room {
        onOpenMission(room)
      }
    }
  }

  private var inputBar: some View {
    HStack(alignment: .bottom, spacing: 8) {
      TextField(
        "",
        text: $viewModel.draft,
        prompt: Text("메시지를 입력하세요").foregroundColor(.gray500),
        axis: .vertical
      )
      .textStyle(.body3)
      .kerning(0)
      .foregroundColor(.gray900)
      .lineLimit(1 ... 4)
      .focused($isInputFocused)
      // 화면 글자 기준 500자까지만 입력된다 (ContentTextField 와 같은 방식)
      .onChange(of: viewModel.draft) { _, new in
        if new.count > ChatRoomViewModel.maxMessageLength {
          viewModel.draft = String(new.prefix(ChatRoomViewModel.maxMessageLength))
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
      .frame(minHeight: 64, alignment: .topLeading)
      .background(Color.gray000)
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .stroke(Color.gray200, lineWidth: 1)
      )

      Button {
        Task { await viewModel.send() }
      } label: {
        Text("전송")
          .textStyle(.title2)
          .kerning(0)
          .foregroundColor(viewModel.canSubmitDraft ? .white : .gray400)
          .padding(.horizontal, 12)
          .frame(height: 44)
          .background(viewModel.canSubmitDraft ? Color.indigo500 : Color.gray200)
          .clipShape(RoundedRectangle(cornerRadius: 10))
      }
      .buttonStyle(.plain)
      .disabled(!viewModel.canSubmitDraft)
    }
    .padding(.horizontal, 16)
    .padding(.top, 12)
    .padding(.bottom, 12)
    .background(Color.white)
    .overlay(alignment: .top) {
      Rectangle().fill(Color.gray200).frame(height: 1)
    }
  }

  private var closedFooter: some View {
    Text(viewModel.closedNotice)
      .textStyle(.caption7)
      .foregroundColor(.gray500)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      // Figma 아래 38 = 홈 인디케이터 영역(34) + 4 — 흰 배경은 하단 안전 영역까지 채운다.
      .padding(.top, 18)
      .padding(.bottom, 4)
      .background(Color.white.ignoresSafeArea(edges: .bottom))
      .overlay(alignment: .top) {
        Rectangle().fill(Color.gray200).frame(height: 1)
      }
  }

  // MARK: - Menu

  /// "상대 이름 + 상대 입장 · 요청 제목" (예: 성수동 행님 · 성수 베이커리 소금빵 웨이팅)
  private func menuSubtitle(_ room: ChatRoomDetail) -> String {
    let counterpartRole = room.myRole == .runner ? "행님" : "꼬붕"
    return "\(room.partnerName) \(counterpartRole) · \(room.proposalTitle)"
  }

  /// 고정 · 알림 · 차단 문구는 현재 상태의 반대 동작이다. 대화 보관하기는 보류 (추후 추가).
  private func menuItems(_ room: ChatRoomDetail) -> [ActionListSheetItem] {
    var items: [ActionListSheetItem] = [
      ActionListSheetItem(title: room.isPinned ? "고정 해제" : "상단에 고정") {
        isMenuPresented = false
        Task { await viewModel.togglePinned() }
      },
      ActionListSheetItem(title: room.isMuted ? "알림 켜기" : "알림 끄기") {
        isMenuPresented = false
        Task { await viewModel.toggleMuted() }
      }
    ]
    // 지원 취소는 하단 액션 바와 같은 조건(꼬붕 · 대기중)에서만 노출한다.
    if viewModel.bottomAction == .cancelOffer {
      items.append(
        ActionListSheetItem(title: "지원 취소", isDestructive: true) {
          isMenuPresented = false
          isCancelConfirmPresented = true
        }
      )
    }
    // 상대만 차단했으면(BLOCKED_BY_PARTNER) 나도 차단할 수 있다 — 차단하면 BLOCKED_BY_ME 가 된다.
    if room.blockStatus == .blockedByMe {
      items.append(ActionListSheetItem(title: "차단 해제") {
        isMenuPresented = false
        isUnblockConfirmPresented = true
      })
    } else {
      items.append(ActionListSheetItem(title: "차단하기", isDestructive: true) {
        isMenuPresented = false
        isBlockConfirmPresented = true
      })
    }
    items.append(ActionListSheetItem(title: "대화 신고") {
      isMenuPresented = false
      onReport()
    })
    return items
  }
}

/// 자식에게 최대 너비까지만 제안한다. 짧은 글은 자기 너비, 긴 글은 `maxWidth` 에서 줄바꿈.
/// (`.frame(maxWidth:)` 는 짧은 글도 최대 너비로 늘려서 쓰지 않는다)
/// 내 메시지 옆 정보 — 상대가 아직 읽지 않았으면 '1'(읽으면 사라진다), 그 아래 보낸 시각.
private struct MyMessageMeta: View {
  let sentAt: Date
  let isUnreadByPartner: Bool

  var body: some View {
    VStack(alignment: .trailing, spacing: 0) {
      if isUnreadByPartner {
        Text(verbatim: "1")
          .textStyle(.caption9)
          .foregroundColor(.indigo500)
      }

      Text(DisplayFormatter.messageTimeString(sentAt))
        .textStyle(.caption9)
        .foregroundColor(.gray400)
    }
  }
}

private struct CappedWidthLayout: SwiftUI.Layout {
  let maxWidth: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
    guard let subview = subviews.first else {
      return .zero
    }
    return subview.sizeThatFits(cappedProposal(proposal))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
    subviews.first?.place(at: bounds.origin, proposal: cappedProposal(proposal))
  }

  private func cappedProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
    ProposedViewSize(width: min(proposal.width ?? maxWidth, maxWidth), height: proposal.height)
  }
}

/// 메시지 목록의 보이는 영역 — 높이 변화와 맨 아래까지 남은 거리.
private struct MessageListViewport: Equatable {
  let containerHeight: CGFloat
  let distanceFromBottom: CGFloat
}

#Preview("꼬붕 · 대기중") {
  ChatRoomView(viewModel: .preview(myRole: .runner))
}

#Preview("행님 · 대기중") {
  ChatRoomView(viewModel: .preview(myRole: .orderer))
}

#Preview("완료") {
  ChatRoomView(viewModel: .preview(
    myRole: .orderer, status: .closed, proposalStatus: .allCompleted, offerStatus: .allCompleted
  ))
}
