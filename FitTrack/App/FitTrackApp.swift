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
    @State private var statsSubTab: StatsTabView.SubTab = .stats
    @State private var tabActivation = TabActivationTracker()
    @State private var statsTimeframe: StatsTimeframe = .standard(.threeMonths)
    @State private var statsSelectedExerciseID: String = "bench-press-barbell"
    @State private var showSettings = false

    var body: some View {
        ResponsiveLayoutReader { layout in
            rootTabView(layout: layout)
        }
        .tint(AppTheme.electricBlue)
        .environment(store)
        .preferredColorScheme(store.appearance.colorScheme)
        .task {
            store.bootstrapCloudSync()
            await store.refreshHealthKitOnLaunchOrForeground()
            await store.updateChecker.checkForUpdates(force: false)
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            tabActivation.handleTabChange(from: oldTab, to: newTab, statsSubTab: statsSubTab)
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
    private func rootTabView(layout: ResponsiveLayout) -> some View {
        let showOngoingBar = (store.activeDraft != nil && selectedTab != .workout)

        if #available(iOS 26.0, *) {
            TabView(selection: $selectedTab) {
                Tab(FitTrackTab.home.title, systemImage: FitTrackTab.home.iconName, value: FitTrackTab.home) {
                    HomeTabView(
                        activationToken: tabActivation.homeToken,
                        onOpenSettings: { showSettings = true }
                    )
                }

                Tab(FitTrackTab.workout.title, systemImage: FitTrackTab.workout.iconName, value: FitTrackTab.workout) {
                    WorkoutTabView(
                        onOpenSettings: { showSettings = true }
                    )
                }

                Tab(FitTrackTab.stats.title, systemImage: FitTrackTab.stats.iconName, value: FitTrackTab.stats) {
                    StatsTabView(
                        subTab: $statsSubTab,
                        activationToken: tabActivation.statsToken,
                        timeframe: $statsTimeframe,
                        selectedExerciseID: $statsSelectedExerciseID,
                        onNavigateWorkout: { selectedTab = .workout },
                        onOpenSettings: { showSettings = true }
                    )
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .modifier(
                NativeOngoingWorkoutAccessoryModifier(
                    isEnabled: showOngoingBar,
                    draft: store.activeDraft,
                    exercises: store.appData.exercises,
                    onExpand: { selectedTab = .workout },
                    onDiscard: { store.discardActiveWorkout() }
                )
            )
        } else {
            TabView(selection: $selectedTab) {
                HomeTabView(
                    activationToken: tabActivation.homeToken,
                    onOpenSettings: { showSettings = true }
                )
                .tabItem {
                    Label(FitTrackTab.home.title, systemImage: FitTrackTab.home.iconName)
                }
                .tag(FitTrackTab.home)

                WorkoutTabView(
                    onOpenSettings: { showSettings = true }
                )
                .tabItem {
                    Label(FitTrackTab.workout.title, systemImage: FitTrackTab.workout.iconName)
                }
                .tag(FitTrackTab.workout)

                StatsTabView(
                    subTab: $statsSubTab,
                    activationToken: tabActivation.statsToken,
                    timeframe: $statsTimeframe,
                    selectedExerciseID: $statsSelectedExerciseID,
                    onNavigateWorkout: { selectedTab = .workout },
                    onOpenSettings: { showSettings = true }
                )
                .tabItem {
                    Label(FitTrackTab.stats.title, systemImage: FitTrackTab.stats.iconName)
                }
                .tag(FitTrackTab.stats)
            }
            .safeAreaInset(edge: .bottom) {
                if showOngoingBar, let draft = store.activeDraft {
                    OngoingWorkoutBar(
                        draft: draft,
                        exercises: store.appData.exercises,
                        onExpand: { selectedTab = .workout },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                    .frame(maxWidth: layout.isCompactHeight ? 320 : 440)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
}

@available(iOS 26.0, *)
private struct NativeOngoingWorkoutAccessoryModifier: ViewModifier {
    let isEnabled: Bool
    let draft: ActiveWorkoutDraft?
    let exercises: [ExerciseDefinition]
    let onExpand: () -> Void
    let onDiscard: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled) {
                if let draft {
                    OngoingWorkoutBar(
                        draft: draft,
                        exercises: exercises,
                        isNativeTabAccessory: true,
                        onExpand: onExpand,
                        onDiscard: onDiscard
                    )
                }
            }
        } else if isEnabled, let draft {
            content.tabViewBottomAccessory {
                OngoingWorkoutBar(
                    draft: draft,
                    exercises: exercises,
                    isNativeTabAccessory: true,
                    onExpand: onExpand,
                    onDiscard: onDiscard
                )
            }
        } else {
            content
        }
    }
}
