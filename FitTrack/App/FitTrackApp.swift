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
    @State private var homeSubTab: HomeTabView.SubTab = .home
    @State private var statsTimeframe: StatsTimeframe = .standard(.threeMonths)
    @State private var statsSelectedExerciseID: String = "bench-press-barbell"
    @State private var showSettings = false
    @State private var statsActivationToken: Int = 0

    var body: some View {
        ResponsiveLayoutReader { layout in
            ZStack(alignment: .bottom) {
                activeTabView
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
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .stats {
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
    private var activeTabView: some View {
        switch selectedTab {
        case .home:
            HomeTabView(
                subTab: $homeSubTab,
                onNavigateWorkout: { selectedTab = .workout },
                onOpenSettings: { showSettings = true }
            )
        case .workout:
            WorkoutTabView(
                onOpenSettings: { showSettings = true }
            )
        case .stats:
            StatsTabView(
                activationToken: statsActivationToken,
                timeframe: $statsTimeframe,
                selectedExerciseID: $statsSelectedExerciseID,
                onNavigateWorkout: { selectedTab = .workout },
                onOpenSettings: { showSettings = true }
            )
        }
    }

    @ViewBuilder
    private func bottomChrome(layout: ResponsiveLayout) -> some View {
        if layout.isCompactHeight {
            HStack(spacing: 10) {
                if let draft = store.activeDraft, selectedTab != .workout {
                    OngoingWorkoutBar(
                        draft: draft,
                        exercises: store.appData.exercises,
                        onExpand: { selectedTab = .workout },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                    .frame(maxWidth: 320)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingTabIslandView(
                    selection: $selectedTab,
                    onTabReselected: { tab in
                        if tab == .stats {
                            statsActivationToken += 1
                        }
                    }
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
                        onExpand: { selectedTab = .workout },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingTabIslandView(
                    selection: $selectedTab,
                    onTabReselected: { tab in
                        if tab == .stats {
                            statsActivationToken += 1
                        }
                    }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
    }
}
