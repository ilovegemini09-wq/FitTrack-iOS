import SwiftUI

@main
@MainActor
public struct FitTrackApp: App {
    private let store: DataStore

    public enum RootTab: Hashable {
        case home
        case workout
        case stats
        case settings
    }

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
    @State private var selectedTab: FitTrackApp.RootTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeTabView {
                    selectedTab = .workout
                }
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(FitTrackApp.RootTab.home)

                WorkoutTabView()
                    .tabItem {
                        Label("Workout", systemImage: "dumbbell.fill")
                    }
                    .tag(FitTrackApp.RootTab.workout)

                StatsTabView {
                    selectedTab = .workout
                }
                .tabItem {
                    Label("Stats", systemImage: "chart.bar.fill")
                }
                .tag(FitTrackApp.RootTab.stats)

                SettingsTabView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(FitTrackApp.RootTab.settings)
            }
            .tint(AppTheme.electricBlue)

            if let draft = store.activeDraft, selectedTab != .workout {
                OngoingWorkoutBar(
                    draft: draft,
                    exercises: store.appData.exercises,
                    onExpand: { selectedTab = .workout },
                    onDiscard: { store.discardActiveWorkout() }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 58)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .environment(store)
        .preferredColorScheme(store.appearance.colorScheme)
        .task {
            store.bootstrapCloudSync()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.restTimer.checkExpiration(playAlertIfExpired: true)
                store.syncRestTimerMetadataToDraft()
            }
        }
        .sheet(item: $store.completedCelebrationSession) { session in
            WorkoutCelebrationSheet(session: session) {
                store.completedCelebrationSession = nil
            }
            .environment(store)
        }
    }
}
