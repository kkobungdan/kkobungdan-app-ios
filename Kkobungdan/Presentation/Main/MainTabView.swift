//
//  MainTabView.swift
//  Kkobungdan
//
//  Created by 김가희 on 3/26/26.
//

import SwiftUI

/// 로그인 후 진입점이자 메인 탭 셸(홈·내 활동·채팅·프로필). 알림은 홈 헤더 버튼에서 push.
/// DIContainer 로 탭 루트 VM 을 조립한다. (비로그인 진입점 `AuthFlowView` 와 대칭)
struct MainTabView: View {
  @Environment(\.scenePhase) private var scenePhase
  @State private var viewModel: HomeViewModel
  @State private var myProposalsViewModel: MyProposalsViewModel
  @State private var myOffersViewModel: MyOffersViewModel
  @State private var chatListViewModel: ChatListViewModel
  @State private var router = AppRouter()
  /// 앱 아이콘 배지 = 알림 미읽음 + 채팅 안읽음
  @State private var appIconBadge = AppIconBadgeUpdater()

  @State private var profileViewModel: ProfileViewModel
  @State private var withdrawReasonViewModel: WithdrawReasonViewModel

  /// 운영 진입점. DIContainer 로 탭 루트 VM 을 조립한다.
  init() {
    self.init(
      viewModel: HomeViewModel(
        fetchProposalsUseCase: FetchProposalsUseCase(repository: DIContainer.proposalRepository),
        fetchNotificationStatsUseCase: FetchNotificationStatsUseCase(repository: DIContainer.notificationRepository)
      ),
      myProposalsViewModel: MyProposalsViewModel(
        fetchMyProposalsUseCase: FetchMyProposalsUseCase(repository: DIContainer.activityRepository)
      ),
      myOffersViewModel: MyOffersViewModel(
        fetchMyOffersUseCase: FetchMyOffersUseCase(repository: DIContainer.activityRepository),
        fetchProposalDetailUseCase: FetchProposalDetailUseCase(repository: DIContainer.proposalRepository)
      ),
      chatListViewModel: ChatListViewModel(
        fetchChatRoomsUseCase: FetchChatRoomsUseCase(repository: DIContainer.chatRepository),
        fetchChatUnreadCountUseCase: FetchChatUnreadCountUseCase(repository: DIContainer.chatRepository),
        markAllChatRoomsReadUseCase: MarkAllChatRoomsReadUseCase(repository: DIContainer.chatRepository),
        observeChatEventsUseCase: ObserveChatEventsUseCase(repository: DIContainer.chatRealtimeRepository),
        startChatRealtimeUseCase: StartChatRealtimeUseCase(repository: DIContainer.chatRealtimeRepository),
        stopChatRealtimeUseCase: StopChatRealtimeUseCase(repository: DIContainer.chatRealtimeRepository)
      ),
      profileViewModel: ProfileViewModel(
        fetchUserDetailUseCase: FetchUserDetailUseCase(userRepository: DIContainer.userRepository),
        updateAlarmUseCase: UpdateAlarmUseCase(userRepository: DIContainer.userRepository),
        updateUserNameUseCase: UpdateUserNameUseCase(userRepository: DIContainer.userRepository),
        logoutUseCase: LogoutUseCase(authRepository: DIContainer.authRepository)
      ),
      withdrawReasonViewModel: WithdrawReasonViewModel(
        fetchReasonsUseCase: FetchWithdrawalReasonsUseCase(userRepository: DIContainer.userRepository),
        withdrawUseCase: WithdrawUserUseCase(userRepository: DIContainer.userRepository)
      )
    )
  }

  /// 프리뷰·테스트용 VM 주입 진입점.
  init(
    viewModel: HomeViewModel,
    myProposalsViewModel: MyProposalsViewModel,
    myOffersViewModel: MyOffersViewModel,
    chatListViewModel: ChatListViewModel,
    profileViewModel: ProfileViewModel,
    withdrawReasonViewModel: WithdrawReasonViewModel
  ) {
    _viewModel = State(initialValue: viewModel)
    _myProposalsViewModel = State(initialValue: myProposalsViewModel)
    _myOffersViewModel = State(initialValue: myOffersViewModel)
    _chatListViewModel = State(initialValue: chatListViewModel)
    _profileViewModel = State(initialValue: profileViewModel)
    _withdrawReasonViewModel = State(initialValue: withdrawReasonViewModel)
  }

  var body: some View {
    tabContent
      .task {
        await viewModel.load()
        await chatListViewModel.load()
      }
      // 채팅 실시간 사건(WebSocket)을 받아 목록 · 안읽음에 반영한다. 메인 화면이 살아 있는 동안 구독한다.
      .task {
        await chatListViewModel.observeEvents()
      }
      // 메인 화면(로그인 상태)에서만 채팅 실시간 연결을 연다. 백그라운드면 닫고 돌아오면 다시 연다.
      .task {
        await chatListViewModel.startRealtime()
      }
      .onDisappear {
        Task { await chatListViewModel.stopRealtime() }
      }
      // 푸시 배너 탭 딥링크 소비.
      .task(id: PushRouteStore.shared.pending) {
        guard let payload = PushRouteStore.shared.pending else {
          return
        }
        PushRouteStore.shared.pending = nil
        await router.route(push: payload)
      }
      // 채팅 푸시 탭 → 그 대화방.
      .task(id: PushRouteStore.shared.pendingChat) {
        guard let payload = PushRouteStore.shared.pendingChat else {
          return
        }
        PushRouteStore.shared.pendingChat = nil
        router.route(chatPush: payload)
      }
      // 다른 화면에서 채팅 푸시를 받으면 채팅 목록 · 안읽음만 다시 받는다.
      .task(id: PushRouteStore.shared.chatPushCount) {
        if PushRouteStore.shared.chatPushCount > 0 {
          await chatListViewModel.load()
        }
      }
      // 채팅 푸시(매칭 · 완료 · 분쟁 등 사건 포함)를 받으면 활동 탭 상태도 다시 받는다.
      .task(id: PushRouteStore.shared.chatEventCount) {
        if PushRouteStore.shared.chatEventCount > 0 {
          await myProposalsViewModel.load(status: router.activityFilter.proposalStatuses)
          await myOffersViewModel.load(status: router.activityFilter.offerStatuses)
        }
      }
      // 알림 미읽음 · 채팅 안읽음이 바뀌면 앱 아이콘 배지를 맞춘다 (앱 안에서 읽으면 줄어든다).
      // 둘 다 서버에서 받은 뒤에만 — 받기 전 0 으로 서버 배지를 덮어쓰지 않는다.
      .task(id: [viewModel.loadedUnreadNotificationCount, chatListViewModel.loadedUnreadCount]) {
        await appIconBadge.update(
          notificationUnread: viewModel.loadedUnreadNotificationCount,
          chatUnread: chatListViewModel.loadedUnreadCount
        )
      }
      // 포그라운드 푸시 도착 시 목록·알림 뱃지를 갱신한다.
      .task(id: PushRouteStore.shared.foregroundPushCount) {
        if PushRouteStore.shared.foregroundPushCount > 0 {
          await refreshRootData()
        }
      }
      // 백그라운드에 쌓인 알림 반영: 앱이 다시 활성화될 때 목록·알림 뱃지를 갱신한다.
      .onChange(of: scenePhase) { _, phase in
        switch phase {
        case .active:
          Task {
            await chatListViewModel.startRealtime()
            await refreshRootData()
          }
        case .background:
          Task { await chatListViewModel.stopRealtime() }
        default:
          break
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: .proposalListNeedsRefresh)) { _ in
        Task { await refreshRootData() }
      }
  }

  @MainActor
  private func refreshRootData() async {
    await viewModel.load()
    await myProposalsViewModel.load(status: router.activityFilter.proposalStatuses)
    await myOffersViewModel.load(status: router.activityFilter.offerStatuses)
    await chatListViewModel.load()
  }

  // MARK: - Tab Content

  @ViewBuilder
  private var tabContent: some View {
    switch router.selectedTab {
    case .home:
      NavigationStack(path: $router.homePath) {
        HomeView(
          viewModel: viewModel,
          onSelectProposal: { proposal in
            router.homePath.append(.proposalDetail(proposalID: proposal.id))
          },
          onTapNotification: {
            router.homePath.append(.notifications)
          }
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
          bottomBar
        }
        .navigationDestination(for: AppRoute.self) { route in
          router.destination(for: route, path: $router.homePath)
        }
      }
      .onChange(of: router.homePath) { _, newPath in
        if newPath.isEmpty {
          Task {
            await viewModel.load()
            await myProposalsViewModel.load()
            await myOffersViewModel.load()
          }
        }
      }
    case .activity:
      NavigationStack(path: $router.activityPath) {
        ActivityView(
          proposalsViewModel: myProposalsViewModel,
          offersViewModel: myOffersViewModel,
          segment: $router.activitySegment,
          filter: $router.activityFilter,
          onSelectOrdererProposal: { proposalID in
            router.activityPath.append(.myProposalDetail(proposalID: proposalID))
          },
          onSelectRunnerItem: { proposalID, offerID in
            router.activityPath.append(.offerDetail(proposalID: proposalID, offerID: offerID))
          }
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
          bottomBar
        }
        .navigationDestination(for: AppRoute.self) { route in
          router.destination(for: route, path: $router.activityPath)
        }
      }
      .onChange(of: router.activityPath) { _, newPath in
        if newPath.isEmpty {
          Task {
            await viewModel.load()
            // 활동 탭에서 연 대화방을 읽고 돌아왔을 수 있다 — 채팅 배지를 다시 맞춘다.
            await chatListViewModel.refreshUnreadCount()
          }
        }
      }
    case .chat:
      NavigationStack(path: $router.chatPath) {
        ChatListView(
          viewModel: chatListViewModel,
          onSelectRoom: { room in
            router.chatPath.append(.chatRoom(roomID: room.id))
          }
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
          bottomBar
        }
        .navigationDestination(for: AppRoute.self) { route in
          router.destination(for: route, path: $router.chatPath)
        }
      }
      // 채팅 탭으로 올 때마다 목록을 다시 받는다. 내가 한 일(지원 등)로 생긴 대화방은 푸시가 오지 않고,
      // 시뮬레이터처럼 푸시를 못 받는 환경에서도 탭을 열면 서버 목록을 본다.
      .task {
        await chatListViewModel.load()
      }
      .onChange(of: router.chatPath) { _, newPath in
        // 대화방에서 돌아오면 마지막 메시지·안읽음 수를 갱신한다.
        if newPath.isEmpty {
          Task { await chatListViewModel.load() }
        }
      }
    case .profile:
      NavigationStack {
        ProfileView(
          viewModel: profileViewModel,
          withdrawReasonViewModel: withdrawReasonViewModel
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
          bottomBar
        }
      }
    }
  }

  private var bottomBar: some View {
    ZStack(alignment: .topTrailing) {
      BottomNavBar(
        selectedTab: $router.selectedTab,
        chatUnreadCount: chatListViewModel.unreadCount
      )

      if router.selectedTab == .home {
        FloatingActionButton {
          router.homePath.append(.addProposalDraft)
        }
        .padding(.trailing, 20)
        .offset(y: -(56 + 4))
      }
    }
  }
}

#Preview {
  MainTabView(
    viewModel: .preview(),
    myProposalsViewModel: .preview(),
    myOffersViewModel: .preview(),
    chatListViewModel: .preview(),
    profileViewModel: .preview(),
    withdrawReasonViewModel: .preview()
  )
}
