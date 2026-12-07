import SwiftUI

@main
@MainActor
public struct FitTrackApp: App {
    private let store: DataStore

    public typealias RootTab = FitTrackTab

    public init() {
        self.store = DataStore()
    }

    public var body: some Scene {
        WindowGroup {
            FitTrackRootView(store: store)
        }
    }
}

private struct FitTrackRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var store: DataStore
    @State private var selectedTab: FitTrackTab = .home
    @State private var activePage: RootPagerPage? = .home
    @State private var lastHomeSubTab: HomeTabView.SubTab = .home
    @State private var pageProgress: CGFloat = 0
    @State private var isEditingBento: Bool = false
    @State private var isScrubbingChart: Bool = false
    @State private var statsTimeframe: StatsTimeframe = .standard(.threeMonths)
    @State private var statsSelectedExerciseID: String = "bench-press-barbell"
    @State private var showSettings = false
    @State private var homeActivationToken: Int = 1
    @State private var statsActivationToken: Int = 0

    var body: some View {
        ResponsiveLayoutReader { layout in
            ZStack(alignment: .bottom) {
                unifiedPager(layout: layout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomChrome(layout: layout)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
        .tint(AppTheme.electricBlue)
        .environment(store)
        .preferredColorScheme(store.appearance.colorScheme)
        .task {
            store.bootstrapCloudSync()
            await store.refreshHealthKitOnLaunchOrForeground()
            await store.updateChecker.checkForUpdates(force: false)
        }
        .onChange(of: activePage) { _, newPage in
            guard let newPage else { return }
            let newTab = newPage.rootTab
            let targetProgress = CGFloat(newPage.rawValue)
            if selectedTab != newTab || pageProgress != targetProgress {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                    selectedTab = newTab
                    pageProgress = targetProgress
                }
            }
            if newPage == .home {
                lastHomeSubTab = .home
                homeActivationToken += 1
            } else if newPage == .history {
                lastHomeSubTab = .history
            }
            if newPage != .home && isEditingBento {
                isEditingBento = false
            }
            if newPage == .stats {
                statsActivationToken += 1
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                store.restTimer.markEnteredBackground()
            case .active:
                store.restTimer.markBecameActive()
                store.syncRestTimerMetadataToDraft()
                Task {
                    await store.refreshHealthKitOnLaunchOrForeground()
                }
            default:
                break
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsTabView()
                .environment(store)
        }
        .sheet(item: $store.completedCelebrationSession) { session in
            WorkoutCelebrationSheet(session: session) {
                store.completedCelebrationSession = nil
            }
            .environment(store)
        }
    }

    @ViewBuilder
    private func unifiedPager(layout: ResponsiveLayout) -> some View {
        let pageWidth = max(1, layout.viewportWidth)

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                HomeSubPageView(
                    subTab: .home,
                    isEditingBento: $isEditingBento,
                    activationToken: homeActivationToken,
                    onSelectSubTab: { target in
                        navigateToPage(target == .home ? .home : .history)
                    },
                    onNavigateWorkout: { navigateToPage(.workout) },
                    onOpenSettings: { showSettings = true }
                )
                .containerRelativeFrame(.horizontal)
                .id(RootPagerPage.home)

                HomeSubPageView(
                    subTab: .history,
                    isEditingBento: $isEditingBento,
                    activationToken: homeActivationToken,
                    onSelectSubTab: { target in
                        navigateToPage(target == .home ? .home : .history)
                    },
                    onNavigateWorkout: { navigateToPage(.workout) },
                    onOpenSettings: { showSettings = true }
                )
                .containerRelativeFrame(.horizontal)
                .id(RootPagerPage.history)

                WorkoutTabView(
                    onOpenSettings: { showSettings = true }
                )
                .containerRelativeFrame(.horizontal)
                .id(RootPagerPage.workout)

                StatsTabView(
                    activationToken: statsActivationToken,
                    timeframe: $statsTimeframe,
                    selectedExerciseID: $statsSelectedExerciseID,
                    isScrubbingChart: $isScrubbingChart,
                    onNavigateWorkout: { navigateToPage(.workout) },
                    onOpenSettings: { showSettings = true }
                )
                .containerRelativeFrame(.horizontal)
                .id(RootPagerPage.stats)
            }
            .scrollTargetLayout()
            .background {
                if #unavailable(iOS 18.0) {
                    GeometryReader { geo in
                        let minX = geo.frame(in: .named("rootPager")).minX
                        Color.clear.preference(
                            key: RootPagerOffsetPreferenceKey.self,
                            value: max(0, min(3, -minX / pageWidth))
                        )
                    }
                }
            }
        }
        .coordinateSpace(name: "rootPager")
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $activePage)
        .scrollDisabled(isEditingBento || isScrubbingChart)
        .modifier(RootPagerScrollProgressModifier(pageProgress: $pageProgress))
    }

    private func navigateToPage(_ page: RootPagerPage) {
        if isEditingBento && page != .home {
            isEditingBento = false
        }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            activePage = page
            selectedTab = page.rootTab
            pageProgress = CGFloat(page.rawValue)
        }
    }

    private func handleBottomTabSelect(_ tab: FitTrackTab) {
        switch tab {
        case .home:
            let target: RootPagerPage = (lastHomeSubTab == .history) ? .history : .home
            navigateToPage(target)
        case .workout:
            navigateToPage(.workout)
        case .stats:
            navigateToPage(.stats)
        }
    }

    private func handleBottomTabReselect(_ tab: FitTrackTab) {
        switch tab {
        case .home:
            if activePage == .history {
                navigateToPage(.home)
            } else {
                homeActivationToken += 1
            }
        case .workout:
            break
        case .stats:
            statsActivationToken += 1
        }
    }

    @ViewBuilder
    private func bottomChrome(layout: ResponsiveLayout) -> some View {
        let indicatorProgress = RootPagerPage.tabIndicatorProgress(forPageProgress: pageProgress)

        if layout.isCompactHeight {
            HStack(spacing: 10) {
                if let draft = store.activeDraft, selectedTab != .workout {
                    OngoingWorkoutBar(
                        draft: draft,
                        exercises: store.appData.exercises,
                        onExpand: { navigateToPage(.workout) },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                    .frame(maxWidth: 320)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingTabIslandView(
                    selection: $selectedTab,
                    tabIndicatorProgress: indicatorProgress,
                    onSelectTab: handleBottomTabSelect,
                    onTabReselected: handleBottomTabReselect
                )
            }
            .padding(.horizontal, layout.horizontalPadding)
            .padding(.bottom, 4)
        } else {
            VStack(spacing: 10) {
                if let draft = store.activeDraft, selectedTab != .workout {
                    OngoingWorkoutBar(
                        draft: draft,
                        exercises: store.appData.exercises,
                        onExpand: { navigateToPage(.workout) },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingTabIslandView(
                    selection: $selectedTab,
                    tabIndicatorProgress: indicatorProgress,
                    onSelectTab: handleBottomTabSelect,
                    onTabReselected: handleBottomTabReselect
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
    }
}

private struct RootPagerScrollProgressModifier: ViewModifier {
    @Binding var pageProgress: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    let width = max(1, geo.containerSize.width)
                    return max(0, min(3, geo.contentOffset.x / width))
                } action: { _, newProgress in
                    pageProgress = newProgress
                }
        } else {
            content
                .onPreferenceChange(RootPagerOffsetPreferenceKey.self) { newProgress in
                    pageProgress = newProgress
                }
        }
    }
}
