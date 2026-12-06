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
    @Binding public var selection: FitTrackTab
    public var onTabReselected: ((FitTrackTab) -> Void)?
    @Namespace private var activePillNamespace
    @State private var pressedTab: FitTrackTab?

    public init(
        selection: Binding<FitTrackTab>,
        onTabReselected: ((FitTrackTab) -> Void)? = nil
    ) {
        self._selection = selection
        self.onTabReselected = onTabReselected
    }

    public var body: some View {
        let isCompact = layout.isCompactHeight

        HStack(spacing: 2) {
            ForEach(FitTrackTab.allCases) { tab in
                let isSelected = selection == tab
                let isPressed = pressedTab == tab

                Button {
                    if selection != tab {
                        let generator = UIImpactFeedbackGenerator(style: .light)
                        generator.impactOccurred()
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            selection = tab
                        }
                    } else {
                        onTabReselected?(tab)
                    }
                } label: {
                    Group {
                        if isCompact {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 14, weight: isSelected ? .bold : .semibold))
                                    .scaleEffect(isPressed ? 0.90 : (isSelected ? 1.04 : 1.0))
                                Text(tab.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .lineLimit(1)
                            }
                        } else {
                            VStack(spacing: 3) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 18, weight: isSelected ? .bold : .semibold))
                                    .scaleEffect(isPressed ? 0.90 : (isSelected ? 1.04 : 1.0))
                                Text(tab.title)
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                            }
                        }
                    }
                    .foregroundStyle(
                        isSelected
                            ? AppTheme.adaptiveBlue(for: colorScheme)
                            : Color.secondary
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: isCompact ? 40 : 50)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(
                                    colorScheme == .dark
                                        ? AppTheme.skyAccent.opacity(0.20)
                                        : AppTheme.electricBlue.opacity(0.12)
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            Color.white.opacity(colorScheme == .dark ? 0.22 : 0.78),
                                            lineWidth: 0.8
                                        )
                                )
                                .shadow(
                                    color: AppTheme.electricBlue.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                    radius: 6,
                                    x: 0,
                                    y: 2
                                )
                                .matchedGeometryEffect(id: "ActiveTabIslandPill", in: activePillNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in pressedTab = tab }
                        .onEnded { _ in pressedTab = nil }
                )
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(isCompact ? 4 : 5)
        .frame(maxWidth: isCompact ? 320 : 300)
        .liquidGlassCapsule()
    }
}

public struct TopRightUtilityPill: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public let onOpenSettings: () -> Void

    public init(onOpenSettings: @escaping () -> Void) {
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        HStack(spacing: 2) {
            Button {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                store.appearance = (colorScheme == .dark) ? .light : .dark
            } label: {
                Image(systemName: colorScheme == .dark ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(colorScheme == .dark ? "Switch to light mode" : "Switch to dark mode")

            Button {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                onOpenSettings()
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())

                    if store.updateChecker.isUpdateAvailable {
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
                            .offset(x: -3, y: 4)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(store.updateChecker.isUpdateAvailable ? "Open settings, update available" : "Open settings")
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
            .buttonStyle(.plain)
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
            .buttonStyle(.plain)
            .accessibilityLabel("Done editing Home layout")
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .liquidGlassCapsule()
    }
}
