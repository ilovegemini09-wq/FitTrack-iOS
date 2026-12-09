import SwiftUI
import UIKit

public enum FitTrackTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case home
    case workout
    case stats

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .home: return "Home"
        case .workout: return "Workout"
        case .stats: return "Stats"
        }
    }

    public var iconName: String {
        switch self {
        case .home: return "house.fill"
        case .workout: return "dumbbell.fill"
        case .stats: return "chart.bar.fill"
        }
    }
}

public struct FloatingTabIslandView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding public var selection: FitTrackTab
    public var tabIndicatorProgress: CGFloat?
    public var onSelectTab: ((FitTrackTab) -> Void)?
    public var onTabReselected: ((FitTrackTab) -> Void)?

    @State private var pressedTab: FitTrackTab?
    @State private var scrubProgress: CGFloat?
    @State private var lastHapticIndex: Int?
    @State private var bounceCountByTab: [FitTrackTab: Int] = [:]

    public init(
        selection: Binding<FitTrackTab>,
        tabIndicatorProgress: CGFloat? = nil,
        onSelectTab: ((FitTrackTab) -> Void)? = nil,
        onTabReselected: ((FitTrackTab) -> Void)? = nil
    ) {
        self._selection = selection
        self.tabIndicatorProgress = tabIndicatorProgress
        self.onSelectTab = onSelectTab
        self.onTabReselected = onTabReselected
    }

    private static func defaultProgress(for tab: FitTrackTab) -> CGFloat {
        switch tab {
        case .home: return 0
        case .workout: return 1
        case .stats: return 2
        }
    }

    private func triggerBounce(for tab: FitTrackTab) {
        bounceCountByTab[tab, default: 0] += 1
    }

    private func commitTabSelection(_ tab: FitTrackTab) {
        triggerBounce(for: tab)
        if selection != tab {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            if let onSelectTab {
                onSelectTab(tab)
            } else {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                    selection = tab
                }
            }
        } else {
            onTabReselected?(tab)
        }
    }

    public var body: some View {
        let isCompact = layout.isCompactHeight
        let tabs = FitTrackTab.allCases
        let baseProgress = tabIndicatorProgress ?? Self.defaultProgress(for: selection)
        let activeProgress = max(0, min(2, scrubProgress ?? baseProgress))
        let isScrubbing = scrubProgress != nil

        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { idx, tab in
                let distance = abs(activeProgress - CGFloat(idx))
                let isHighlighted = distance < 0.55
                let isPressed = pressedTab == tab
                let bounceVal = bounceCountByTab[tab, default: 0]

                Button {
                    commitTabSelection(tab)
                } label: {
                    Group {
                        if isCompact {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 14, weight: isHighlighted ? .bold : .semibold))
                                    .symbolEffect(.bounce, value: bounceVal)
                                    .scaleEffect(isPressed ? 0.88 : (isHighlighted ? 1.06 : 1.0))
                                Text(tab.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .lineLimit(1)
                            }
                        } else {
                            VStack(spacing: 3) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 18, weight: isHighlighted ? .bold : .semibold))
                                    .symbolEffect(.bounce, value: bounceVal)
                                    .scaleEffect(isPressed ? 0.88 : (isHighlighted ? 1.06 : 1.0))
                                Text(tab.title)
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                            }
                        }
                    }
                    .foregroundStyle(
                        isHighlighted
                            ? AppTheme.adaptiveBlue(for: colorScheme)
                            : Color.secondary
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: isCompact ? 40 : 50)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in pressedTab = tab }
                        .onEnded { _ in pressedTab = nil }
                )
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .background {
            GeometryReader { geo in
                let count = max(1, tabs.count)
                let slotWidth = geo.size.width / CGFloat(count)
                let stretch = reduceMotion ? 1.0 : RootPagerPage.liquidStretchScale(forTabProgress: activeProgress)
                let lensWidth = max(44, slotWidth * (isScrubbing ? 1.08 : stretch))
                let centerX = (activeProgress + 0.5) * slotWidth
                let clampedX = min(max(lensWidth / 2, centerX), max(lensWidth / 2, geo.size.width - lensWidth / 2))

                Capsule()
                    .fill(
                        colorScheme == .dark
                            ? AppTheme.skyAccent.opacity(isScrubbing ? 0.28 : 0.22)
                            : AppTheme.electricBlue.opacity(isScrubbing ? 0.17 : 0.13)
                    )
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.55),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                Color.white.opacity(colorScheme == .dark ? 0.26 : 0.84),
                                lineWidth: 0.9
                            )
                    )
                    .shadow(
                        color: AppTheme.electricBlue.opacity(colorScheme == .dark ? 0.22 : 0.12),
                        radius: isScrubbing ? 10 : 6,
                        x: 0,
                        y: 2
                    )
                    .frame(width: lensWidth, height: geo.size.height)
                    .position(x: clampedX, y: geo.size.height / 2)
                    .animation(
                        isScrubbing ? .interactiveSpring(response: 0.18, dampingFraction: 0.86) : .spring(response: 0.34, dampingFraction: 0.78),
                        value: activeProgress
                    )
            }
        }
        .padding(isCompact ? 4 : 5)
        .frame(maxWidth: isCompact ? 320 : 300)
        .liquidGlassCapsule()
        .overlay {
            GeometryReader { geo in
                Color.clear
                    .contentShape(Capsule())
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in
                                pressedTab = nil
                                let width = max(120, geo.size.width)
                                let slot = width / 3.0
                                let rawIdx = (value.location.x / slot) - 0.5
                                let clamped = max(0, min(2, rawIdx))
                                scrubProgress = clamped

                                let nearest = Int(clamped.rounded())
                                if nearest != lastHapticIndex {
                                    lastHapticIndex = nearest
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                            }
                            .onEnded { _ in
                                let finalIdx = Int((scrubProgress ?? baseProgress).rounded())
                                let safeIdx = max(0, min(tabs.count - 1, finalIdx))
                                let targetTab = tabs[safeIdx]
                                scrubProgress = nil
                                lastHapticIndex = nil
                                commitTabSelection(targetTab)
                            }
                    )
            }
            .allowsHitTesting(false)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    // Direct thumb-scrub across the floating bar
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    pressedTab = nil
                    let barWidth: CGFloat = isCompact ? 310 : 290
                    let delta = value.translation.width / (barWidth / 3.0)
                    let clamped = max(0, min(2, baseProgress + delta))
                    scrubProgress = clamped

                    let nearest = Int(clamped.rounded())
                    if nearest != lastHapticIndex {
                        lastHapticIndex = nearest
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
                .onEnded { _ in
                    guard let scrub = scrubProgress else { return }
                    let finalIdx = max(0, min(tabs.count - 1, Int(scrub.rounded())))
                    let targetTab = tabs[finalIdx]
                    scrubProgress = nil
                    lastHapticIndex = nil
                    commitTabSelection(targetTab)
                }
        )
        .onChange(of: selection) { _, newTab in
            triggerBounce(for: newTab)
        }
    }
}

public struct TopRightUtilityToolbarButtons: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let onOpenSettings: () -> Void

    @State private var gearRotation: Double = 0
    @State private var updatePulse: Bool = false

    public init(onOpenSettings: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        Button {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                store.appearance = (colorScheme == .dark) ? .light : .dark
            }
        } label: {
            Image(systemName: colorScheme == .dark ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .tint(.primary)
        .accessibilityLabel(colorScheme == .dark ? "Switch to light mode" : "Switch to dark mode")

        Button {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            if !reduceMotion {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) {
                    gearRotation += 90
                }
            }
            onOpenSettings()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .rotationEffect(.degrees(gearRotation))
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())

                if store.updateChecker.isUpdateAvailable {
                    ZStack {
                        if !reduceMotion {
                            Circle()
                                .fill(AppTheme.coralOrange.opacity(updatePulse ? 0.0 : 0.45))
                                .frame(width: updatePulse ? 16 : 8, height: updatePulse ? 16 : 8)
                        }
                        Circle()
                            .fill(AppTheme.coralOrange)
                            .frame(width: 8, height: 8)
                            .overlay(
                                Circle()
                                    .stroke(
                                        colorScheme == .dark ? Color(hex: 0x1C1C1E) : Color.white,
                                        lineWidth: 1.5
                                    )
                            )
                    }
                    .offset(x: -3, y: 4)
                    .onAppear {
                        guard !reduceMotion, !updatePulse else { return }
                        withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                            updatePulse = true
                        }
                    }
                }
            }
        }
        .tint(.primary)
        .accessibilityLabel(store.updateChecker.isUpdateAvailable ? "Open settings, update available" : "Open settings")
    }
}

public struct TopRightUtilityPill: View {
    public let onOpenSettings: () -> Void

    public init(onOpenSettings: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        HStack(spacing: 2) {
            TopRightUtilityToolbarButtons(onOpenSettings: onOpenSettings)
                .buttonStyle(.liquidGlassIcon)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .liquidGlassCapsule()
    }
}

public struct BentoEditUtilityPill: View {
    @Environment(\.colorScheme) private var colorScheme

    public let onAdd: () -> Void
    public let onDone: () -> Void

    public init(onAdd: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.onAdd = onAdd
        self.onDone = onDone
    }

    public var body: some View {
        HStack(spacing: 4) {
            Button {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                onAdd()
            } label: {
                Label("Add", systemImage: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .contentShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
            .accessibilityLabel("Add Bento block")

            Button {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                onDone()
            } label: {
                Text("Done")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
            .accessibilityLabel("Done editing Home layout")
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .liquidGlassCapsule()
    }
}

public struct FloatingTabHeaderBar<Leading: View, Trailing: View>: View {
    @Environment(\.responsiveLayout) private var layout

    private let leading: Leading
    private let trailing: Trailing

    public init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            leading
            Spacer(minLength: 8)
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    trailing
                }
            } else {
                trailing
            }
        }
        .padding(.horizontal, layout.horizontalPadding)
        .padding(.top, layout.isCompactHeight ? 4 : 6)
        .padding(.bottom, 8)
        .frame(maxWidth: layout.contentWidth > 0 ? layout.contentWidth : .infinity, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

public struct SoftTopScrollEdgeModifier: ViewModifier {
    public init() {}

    public func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

private struct TopBarFrostedBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.thinMaterial)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.94), location: 0.0),
                            .init(color: .black.opacity(0.92), location: 0.80),
                            .init(color: .black.opacity(0.45), location: 0.90),
                            .init(color: .black.opacity(0.0), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .compositingGroup()

            LinearGradient(
                stops: [
                    .init(color: AppTheme.canvasBackground(for: colorScheme).opacity(colorScheme == .dark ? 0.24 : 0.20), location: 0.0),
                    .init(color: AppTheme.canvasBackground(for: colorScheme).opacity(colorScheme == .dark ? 0.20 : 0.16), location: 0.80),
                    .init(color: AppTheme.canvasBackground(for: colorScheme).opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .padding(.bottom, -16)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}

public struct FloatingTabHeaderModifier<Leading: View, Trailing: View>: ViewModifier {
    private let leading: Leading
    private let trailing: Trailing

    public init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leading = leading()
        self.trailing = trailing()
    }

    public func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .scrollEdgeEffectHidden(true, for: .top)
                .safeAreaInset(edge: .top, spacing: 0) {
                    FloatingTabHeaderBar {
                        leading
                    } trailing: {
                        trailing
                    }
                    .background(TopBarFrostedBackdrop())
                }
        } else {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    FloatingTabHeaderBar {
                        leading
                    } trailing: {
                        trailing
                    }
                    .background(TopBarFrostedBackdrop())
                }
        }
    }
}

public extension View {
    func softTopScrollEdgeEffect() -> some View {
        modifier(SoftTopScrollEdgeModifier())
    }

    func floatingTabHeader<Leading: View, Trailing: View>(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(FloatingTabHeaderModifier(leading: leading, trailing: trailing))
    }
}
