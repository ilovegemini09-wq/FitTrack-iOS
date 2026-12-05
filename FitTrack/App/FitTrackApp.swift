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
    @State private var showSettings = false
    @State private var statsActivationToken: Int = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                HomeTabView(
                    onNavigateWorkout: { selectedTab = .workout },
                    onOpenSettings: { showSettings = true }
                )
                .opacity(selectedTab == .home ? 1 : 0)
                .zIndex(selectedTab == .home ? 1 : 0)
                .allowsHitTesting(selectedTab == .home)
                .accessibilityHidden(selectedTab != .home)

                WorkoutTabView(
                    onOpenSettings: { showSettings = true }
                )
                .opacity(selectedTab == .workout ? 1 : 0)
                .zIndex(selectedTab == .workout ? 1 : 0)
                .allowsHitTesting(selectedTab == .workout)
                .accessibilityHidden(selectedTab != .workout)

                StatsTabView(
                    activationToken: statsActivationToken,
                    onNavigateWorkout: { selectedTab = .workout },
                    onOpenSettings: { showSettings = true }
                )
                .opacity(selectedTab == .stats ? 1 : 0)
                .zIndex(selectedTab == .stats ? 1 : 0)
                .allowsHitTesting(selectedTab == .stats)
                .accessibilityHidden(selectedTab != .stats)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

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
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .tint(AppTheme.electricBlue)
        .environment(store)
        .preferredColorScheme(store.appearance.colorScheme)
        .task {
            store.bootstrapCloudSync()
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
}
