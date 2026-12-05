import SwiftUI

public struct HomeTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public enum SubTab: String, CaseIterable, Identifiable, Sendable {
        case home = "Home"
        case history = "History"

        public var id: String { rawValue }
    }

    @Binding public var subTab: SubTab
    public var onNavigateWorkout: () -> Void
    public var onOpenSettings: () -> Void

    public init(
        subTab: Binding<SubTab>,
        onNavigateWorkout: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self._subTab = subTab
        self.onNavigateWorkout = onNavigateWorkout
        self.onOpenSettings = onOpenSettings
    }

    private var subtitleText: String {
        subTab == .home
            ? "Weekly goal progress & training targets"
            : "Select any day to view, add, edit, or delete workouts"
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    if layout.isWide {
                        HStack(spacing: 14) {
                            Picker("Home Section", selection: $subTab) {
                                ForEach(SubTab.allCases) { tab in
                                    Text(tab.rawValue).tag(tab)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 260)

                            Text(subtitleText)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            Spacer(minLength: 0)
                        }
                    } else {
                        Picker("Home Section", selection: $subTab) {
                            ForEach(SubTab.allCases) { tab in
                                Text(tab.rawValue).tag(tab)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(subtitleText)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    if subTab == .home {
                        HomeDashboardView()
                    } else {
                        HistoryCalendarView(onNavigateWorkout: onNavigateWorkout)
                    }
                }
                .responsivePageContainer(
                    layout,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: store.activeDraft != nil,
                        hasRestTimer: false
                    )
                )
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle(subTab == .home ? "Home" : "History")
            .navigationBarTitleDisplayMode(layout.prefersInlineNavigationTitle ? .inline : .large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    TopRightUtilityPill(onOpenSettings: onOpenSettings)
                }
            }
        }
    }
}
