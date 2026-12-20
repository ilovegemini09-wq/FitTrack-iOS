import SwiftUI

@MainActor
public final class FitTrackAppContainer {
    public static let shared = FitTrackAppContainer()
    public let store: DataStore

    private init() {
        let store = DataStore()
        self.store = store
        LiveActivityActionBridge.handler = { [weak store] action in
            await store?.handleLiveActivityAction(action)
        }
    }
}

@main
@MainActor
public struct FitTrackApp: App {
    private let store: DataStore

    public typealias RootTab = FitTrackTab

    public init() {
        LiveActivityActionBridge.fallbackBootstrap = {
            _ = FitTrackAppContainer.shared
        }
        self.store = FitTrackAppContainer.shared.store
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
            Group {
                if store.needsOnboarding {
                    OnboardingFlowView()
                        .transition(.opacity)
                } else {
                    rootTabView(layout: layout)
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: store.onboardingCompleted)
        }
        .tint(AppTheme.electricBlue)
        .environment(store)
        .environment(\.locale, store.resolvedLocale)
        .preferredColorScheme(store.appearance.colorScheme)
        .task {
            store.bootstrapCloudSync()
            store.syncLiveActivity()
            store.publishWidgetSnapshot()
            if !store.needsOnboarding {
                await store.refreshActivitySourcesOnLaunchOrForeground()
                async let binaryCheck: Void = store.updateChecker.checkForUpdates(force: false)
                async let contentCheck: Void = store.contentUpdater.checkForUpdates(force: false)
                _ = await (binaryCheck, contentCheck)
            }
        }
        .onChange(of: store.onboardingCompleted) { _, completed in
            guard completed else { return }
            Task {
                await store.refreshActivitySourcesOnLaunchOrForeground()
                async let binaryCheck: Void = store.updateChecker.checkForUpdates(force: false)
                async let contentCheck: Void = store.contentUpdater.checkForUpdates(force: false)
                _ = await (binaryCheck, contentCheck)
            }
        }
        .onAppear {
            if let pending = store.pendingNavigationTab {
                selectedTab = pending
                store.pendingNavigationTab = nil
            }
        }
        .onChange(of: store.pendingNavigationTab) { _, newTab in
            if let newTab {
                selectedTab = newTab
                store.pendingNavigationTab = nil
            }
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            tabActivation.handleTabChange(from: oldTab, to: newTab, statsSubTab: statsSubTab)
        }
        .onOpenURL { url in
            if let link = FitTrackDeepLink.parse(url) {
                if let targetTab = store.handleDeepLink(link) {
                    selectedTab = targetTab
                }
                return
            }
            _ = store.spotify.handleOpenURL(url)
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                store.restTimer.markEnteredBackground()
                store.spotify.disconnect()
                store.handleEnteredBackground()
            case .active:
                let hadActiveDraftRest = store.activeDraft?.restEndDate != nil
                store.restTimer.markBecameActive()
                if !hadActiveDraftRest || store.restTimer.endDate != nil {
                    store.syncLiveActivity()
                }
                store.publishWidgetSnapshot()
                store.workoutMusic.refreshState()
                store.flushPendingCloudSyncIfNeeded()
                if store.activeDraft != nil {
                    store.spotify.reconnectSilentlyIfAuthorized()
                }
                if !store.needsOnboarding {
                    Task {
                        await store.refreshActivitySourcesOnLaunchOrForeground()
                        async let binaryCheck: Void = store.updateChecker.checkForUpdates(force: false)
                        async let contentCheck: Void = store.contentUpdater.checkForUpdates(force: false)
                        _ = await (binaryCheck, contentCheck)
                    }
                }
            default:
                break
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsTabView()
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
        }
        .sheet(
            isPresented: Binding(
                get: { store.contentUpdater.shouldPresentPrompt },
                set: { store.contentUpdater.shouldPresentPrompt = $0 }
            )
        ) {
            if let manifest = store.contentUpdater.availableManifest {
                UpdatePromptSheet(
                    mode: .contentOTA(
                        manifest,
                        downloadBytes: store.contentUpdater.deltaBytes(for: manifest)
                    ),
                    onUpdate: {
                        store.contentUpdater.startBackgroundUpdate()
                    },
                    onRemindLater: {
                        store.contentUpdater.remindLater()
                    },
                    onCancel: {
                        store.contentUpdater.cancelUpdate()
                    }
                )
                .environment(\.locale, store.resolvedLocale)
            }
        }
        .overlay(alignment: .top) {
            BackgroundUpdateToast(
                state: store.contentUpdater.downloadState,
                onRetry: {
                    store.contentUpdater.startBackgroundUpdate()
                },
                onDismiss: {
                    store.contentUpdater.dismissToast()
                }
            )
            .environment(\.locale, store.resolvedLocale)
            .zIndex(999)
        }
        .sheet(item: $store.completedCelebrationSession) { session in
            WorkoutCelebrationSheet(
                session: session,
                context: store.completedCelebrationContext
            ) {
                store.completedCelebrationSession = nil
                store.completedCelebrationContext = nil
            }
            .environment(store)
            .environment(\.locale, store.resolvedLocale)
            .onDisappear {
                if store.completedCelebrationSession == nil {
                    store.completedCelebrationContext = nil
                }
            }
        }
        .alert(
            store.persistenceNotice?.title ?? "",
            isPresented: Binding(
                get: { store.persistenceNotice != nil },
                set: { if !$0 { store.dismissPersistenceNotice() } }
            ),
            presenting: store.persistenceNotice
        ) { notice in
            if case .corruptedUnrecoverable = notice {
                Button("Open Settings") {
                    store.dismissPersistenceNotice()
                    showSettings = true
                }
            }
            Button("Copy Bug Report") {
                UIPasteboard.general.string = store.buildBugReportText(
                    userNote: "Persistence notice: \(notice.title)"
                )
                store.dismissPersistenceNotice()
            }
            Button("OK", role: .cancel) {
                store.dismissPersistenceNotice()
            }
        } message: { notice in
            Text(notice.message)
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
            let maxBarWidth: CGFloat = layout.isCompactHeight ? 320 : 440

            TabView(selection: $selectedTab) {
                HomeTabView(
                    activationToken: tabActivation.homeToken,
                    onOpenSettings: { showSettings = true }
                )
                .modifier(
                    LegacyOngoingWorkoutInsetModifier(
                        isEnabled: showOngoingBar,
                        draft: store.activeDraft,
                        exercises: store.appData.exercises,
                        maxWidth: maxBarWidth,
                        onExpand: { selectedTab = .workout },
                        onDiscard: { store.discardActiveWorkout() }
                    )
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
                .modifier(
                    LegacyOngoingWorkoutInsetModifier(
                        isEnabled: showOngoingBar,
                        draft: store.activeDraft,
                        exercises: store.appData.exercises,
                        maxWidth: maxBarWidth,
                        onExpand: { selectedTab = .workout },
                        onDiscard: { store.discardActiveWorkout() }
                    )
                )
                .tabItem {
                    Label(FitTrackTab.stats.title, systemImage: FitTrackTab.stats.iconName)
                }
                .tag(FitTrackTab.stats)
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

private struct LegacyOngoingWorkoutInsetModifier: ViewModifier {
    let isEnabled: Bool
    let draft: ActiveWorkoutDraft?
    let exercises: [ExerciseDefinition]
    let maxWidth: CGFloat
    let onExpand: () -> Void
    let onDiscard: () -> Void

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if isEnabled, let draft {
                OngoingWorkoutBar(
                    draft: draft,
                    exercises: exercises,
                    onExpand: onExpand,
                    onDiscard: onDiscard
                )
                .frame(maxWidth: maxWidth)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}
