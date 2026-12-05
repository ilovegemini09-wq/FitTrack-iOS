import SwiftUI

public struct HomeTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public enum SubTab: String, CaseIterable, Identifiable {
        case home = "Home"
        case history = "History"

        public var id: String { rawValue }
    }

    @State private var subTab: SubTab = .home
    @State private var contentWidth: CGFloat = 0
    public var onNavigateWorkout: () -> Void
    public var onOpenSettings: () -> Void

    public init(
        onNavigateWorkout: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self.onNavigateWorkout = onNavigateWorkout
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Home Section", selection: $subTab) {
                        ForEach(SubTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(
                        subTab == .home
                            ? "Weekly goal progress & training targets"
                            : "Select any day to view, add, edit, or delete workouts"
                    )
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)

                    if subTab == .home {
                        HomeDashboardView()
                    } else {
                        HistoryCalendarView(viewportWidth: contentWidth, onNavigateWorkout: onNavigateWorkout)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, store.activeDraft != nil ? 164 : 104)
                .responsiveCentered(maxWidth: AppTheme.dashboardMaxWidth)
            }
            .measureWidth($contentWidth)
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle(subTab == .home ? "Home" : "History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    TopRightUtilityPill(onOpenSettings: onOpenSettings)
                }
            }
        }
    }
}
