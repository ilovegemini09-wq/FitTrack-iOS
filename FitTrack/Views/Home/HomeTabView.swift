import SwiftUI
import UIKit

public struct HomeTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public enum SubTab: String, CaseIterable, Identifiable, Hashable, Sendable {
        case home = "Home"
        case history = "History"

        public var id: String { rawValue }
    }

    @Binding public var subTab: SubTab
    public var onNavigateWorkout: () -> Void
    public var onOpenSettings: () -> Void

    @State private var pagedSubTab: SubTab? = .home
    @State private var isEditingBento: Bool = false
    @State private var showAddBlockSheet: Bool = false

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
        if isEditingBento && subTab == .home {
            return "Drag to reorder · Tap S/W/L or drag corner to resize"
        }
        return subTab == .home
            ? "Weekly goal progress & training targets"
            : "Select any day to view, add, edit, or delete workouts"
    }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                inlineHeaderBar
                    .padding(.horizontal, layout.horizontalPadding)
                    .padding(.top, layout.isCompactHeight ? 6 : 10)
                    .padding(.bottom, 8)
                    .frame(maxWidth: layout.contentWidth > 0 ? layout.contentWidth : .infinity, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        homePage
                            .containerRelativeFrame(.horizontal)
                            .id(SubTab.home)

                        historyPage
                            .containerRelativeFrame(.horizontal)
                            .id(SubTab.history)
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $pagedSubTab)
                .scrollDisabled(isEditingBento)
                .onAppear {
                    pagedSubTab = subTab
                }
                .onChange(of: pagedSubTab) { _, newValue in
                    guard let newValue, newValue != subTab else { return }
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        subTab = newValue
                    }
                    if newValue != .home && isEditingBento {
                        isEditingBento = false
                    }
                }
                .onChange(of: subTab) { _, newValue in
                    if pagedSubTab != newValue {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                            pagedSubTab = newValue
                        }
                    }
                    if newValue != .home && isEditingBento {
                        isEditingBento = false
                    }
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddBlockSheet) {
                AddBentoBlockSheet()
            }
        }
    }

    private var inlineHeaderBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    ForEach(SubTab.allCases) { tab in
                        let isActive = subTab == tab
                        Button {
                            guard subTab != tab else { return }
                            let generator = UIImpactFeedbackGenerator(style: .light)
                            generator.impactOccurred()
                            if tab != .home && isEditingBento {
                                isEditingBento = false
                            }
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                subTab = tab
                                pagedSubTab = tab
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: layout.isCompactHeight ? 24 : 32, weight: .bold, design: .rounded))
                                .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(0.55))
                                .contentTransition(.interpolate)
                        }
                        .buttonStyle(.plain)
                        .disabled(isEditingBento && tab == .history)
                        .accessibilityAddTraits(isActive ? .isSelected : [])
                    }
                }

                Spacer(minLength: 8)

                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 8) {
                        utilityPillView
                    }
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditingBento)
                } else {
                    utilityPillView
                        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditingBento)
                }
            }

            Text(subtitleText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var utilityPillView: some View {
        if isEditingBento && subTab == .home {
            BentoEditUtilityPill(
                onAdd: { showAddBlockSheet = true },
                onDone: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        isEditingBento = false
                    }
                }
            )
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        } else {
            TopRightUtilityPill(onOpenSettings: onOpenSettings)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    private var homePage: some View {
        ScrollView(.vertical) {
            HomeDashboardView(isEditingBento: $isEditingBento)
                .responsivePageContainer(
                    layout,
                    topPadding: 6,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: store.activeDraft != nil,
                        hasRestTimer: false,
                        usesNativeTabBar: true
                    )
                )
        }
    }

    private var historyPage: some View {
        ScrollView(.vertical) {
            HistoryCalendarView(onNavigateWorkout: onNavigateWorkout)
                .responsivePageContainer(
                    layout,
                    topPadding: 6,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: store.activeDraft != nil,
                        hasRestTimer: false,
                        usesNativeTabBar: true
                    )
                )
        }
    }
}

/// Standalone page view for `.home` or `.history` used inside the unified 4-page root pager.
public struct HomeSubPageView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public let subTab: HomeTabView.SubTab
    @Binding public var isEditingBento: Bool
    public let activationToken: Int
    public var onSelectSubTab: (HomeTabView.SubTab) -> Void
    public var onNavigateWorkout: () -> Void
    public var onOpenSettings: () -> Void

    @State private var showAddBlockSheet: Bool = false

    public init(
        subTab: HomeTabView.SubTab,
        isEditingBento: Binding<Bool>,
        activationToken: Int = 0,
        onSelectSubTab: @escaping (HomeTabView.SubTab) -> Void,
        onNavigateWorkout: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self.subTab = subTab
        self._isEditingBento = isEditingBento
        self.activationToken = activationToken
        self.onSelectSubTab = onSelectSubTab
        self.onNavigateWorkout = onNavigateWorkout
        self.onOpenSettings = onOpenSettings
    }

    private var subtitleText: String {
        if isEditingBento && subTab == .home {
            return "Drag to reorder · Tap S/W/L or drag corner to resize"
        }
        return subTab == .home
            ? "Weekly goal progress & training targets"
            : "Select any day to view, add, edit, or delete workouts"
    }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            ForEach(HomeTabView.SubTab.allCases) { tab in
                                let isActive = subTab == tab
                                Button {
                                    guard subTab != tab else { return }
                                    let generator = UIImpactFeedbackGenerator(style: .light)
                                    generator.impactOccurred()
                                    if tab != .home && isEditingBento {
                                        isEditingBento = false
                                    }
                                    onSelectSubTab(tab)
                                } label: {
                                    Text(tab.rawValue)
                                        .font(.system(size: layout.isCompactHeight ? 24 : 32, weight: .bold, design: .rounded))
                                        .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(0.55))
                                        .contentTransition(.interpolate)
                                }
                                .buttonStyle(.liquidGlassIcon)
                                .disabled(isEditingBento && tab == .history)
                                .accessibilityAddTraits(isActive ? .isSelected : [])
                            }
                        }

                        Spacer(minLength: 8)

                        Group {
                            if isEditingBento && subTab == .home {
                                BentoEditUtilityPill(
                                    onAdd: { showAddBlockSheet = true },
                                    onDone: {
                                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                            isEditingBento = false
                                        }
                                    }
                                )
                                .transition(.scale(scale: 0.92).combined(with: .opacity))
                            } else {
                                TopRightUtilityPill(onOpenSettings: onOpenSettings)
                                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                            }
                        }
                        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditingBento)
                    }

                    Text(subtitleText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, layout.horizontalPadding)
                .padding(.top, layout.isCompactHeight ? 6 : 10)
                .padding(.bottom, 8)
                .frame(maxWidth: layout.contentWidth > 0 ? layout.contentWidth : .infinity, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)

                ScrollView(.vertical) {
                    Group {
                        if subTab == .home {
                            HomeDashboardView(
                                isEditingBento: $isEditingBento,
                                activationToken: activationToken
                            )
                        } else {
                            HistoryCalendarView(onNavigateWorkout: onNavigateWorkout)
                        }
                    }
                    .responsivePageContainer(
                        layout,
                        topPadding: 6,
                        bottomPadding: layout.bottomScrollInset(
                            hasOngoingBar: store.activeDraft != nil,
                            hasRestTimer: false
                        )
                    )
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddBlockSheet) {
                AddBentoBlockSheet()
            }
        }
    }
}
