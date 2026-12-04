import SwiftUI

@main
public struct FitTrackApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var store = DataStore()
    @State private var selectedTab: RootTab = .home

    public enum RootTab: Hashable {
        case home
        case workout
        case stats
        case settings
    }

    public init() {}

    public var body: some Scene {
        WindowGroup {
            ZStack(alignment: .bottom) {
                TabView(selection: $selectedTab) {
                    HomeTabView {
                        selectedTab = .workout
                    }
                    .tabItem {
                        Label("Home", systemImage: "house.fill")
                    }
                    .tag(RootTab.home)

                    WorkoutTabView()
                        .tabItem {
                            Label("Workout", systemImage: "dumbbell.fill")
                        }
                        .tag(RootTab.workout)

                    StatsTabView {
                        selectedTab = .workout
                    }
                    .tabItem {
                        Label("Stats", systemImage: "chart.bar.fill")
                    }
                    .tag(RootTab.stats)

                    SettingsTabView()
                        .tabItem {
                            Label("Settings", systemImage: "gearshape.fill")
                        }
                        .tag(RootTab.settings)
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
}
