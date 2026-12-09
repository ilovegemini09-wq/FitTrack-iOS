import SwiftUI

// MARK: - Tab-Switch Activation Tracker

public struct TabActivationTracker: Equatable, Sendable {
    public private(set) var homeToken: Int
    public private(set) var statsToken: Int

    public init(homeToken: Int = 1, statsToken: Int = 0) {
        self.homeToken = homeToken
        self.statsToken = statsToken
    }

    public mutating func handleTabChange(
        from oldTab: FitTrackTab,
        to newTab: FitTrackTab,
        statsSubTab: StatsTabView.SubTab
    ) {
        guard oldTab != newTab else { return }
        switch newTab {
        case .home:
            homeToken += 1
        case .stats:
            if statsSubTab == .stats {
                statsToken += 1
            }
        case .workout:
            break
        }
    }
}

// MARK: - Unified 4-Page Root Pager Model

public enum RootPagerPage: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case home = 0
    case history = 1
    case workout = 2
    case stats = 3

    public var id: Int { rawValue }

    public var rootTab: FitTrackTab {
        switch self {
        case .home, .history: return .home
        case .workout: return .workout
        case .stats: return .stats
        }
    }

    /// Maps continuous 4-page scroll progress (0 = Home, 1 = History, 2 = Workout, 3 = Stats)
    /// into continuous 3-tab bottom bar progress (0 = Home, 1 = Workout, 2 = Stats).
    /// While swiping between Home (0) and History (1), the bottom bar stays anchored at 0.
    public static func tabIndicatorProgress(forPageProgress pageProgress: CGFloat) -> CGFloat {
        guard pageProgress.isFinite else { return 0 }
        return max(0, min(2, pageProgress - 1.0))
    }

    /// Liquid-droplet horizontal stretch factor mid-transition between tabs (1.0 at rest, up to 1.22 mid-flight).
    public static func liquidStretchScale(forTabProgress progress: CGFloat) -> CGFloat {
        guard progress.isFinite else { return 1.0 }
        let clamped = max(0, min(2, progress))
        let frac = clamped - floor(clamped)
        return 1.0 + sin(frac * .pi) * 0.22
    }
}

// MARK: - Root Pager Scroll Offset PreferenceKey (Swift 6 Safe)

public struct RootPagerOffsetPreferenceKey: PreferenceKey {
    public static let defaultValue: CGFloat = 0

    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Tactile Liquid Glass Press Button Style

public struct LiquidGlassPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let pressedScale: CGFloat
    public let cornerRadius: CGFloat
    public let showSheen: Bool

    public init(pressedScale: CGFloat = 0.95, cornerRadius: CGFloat = 22, showSheen: Bool = true) {
        self.pressedScale = pressedScale
        self.cornerRadius = cornerRadius
        self.showSheen = showSheen
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        if #available(iOS 26.0, *) {
            configuration.label
                .scaleEffect(isPressed ? (reduceMotion ? 0.98 : pressedScale) : 1.0)
                .animation(
                    reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72),
                    value: isPressed
                )
        } else {
            configuration.label
                .overlay {
                    if showSheen {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(isPressed ? 0.22 : 0),
                                        Color.white.opacity(0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .allowsHitTesting(false)
                    }
                }
                .scaleEffect(isPressed ? (reduceMotion ? 0.98 : pressedScale) : 1.0)
                .brightness(isPressed ? 0.02 : 0)
                .animation(
                    reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72),
                    value: isPressed
                )
        }
    }
}

public extension ButtonStyle where Self == LiquidGlassPressStyle {
    static var liquidGlassCard: LiquidGlassPressStyle {
        LiquidGlassPressStyle(pressedScale: 0.96, cornerRadius: 22, showSheen: true)
    }

    static var liquidGlassPill: LiquidGlassPressStyle {
        LiquidGlassPressStyle(pressedScale: 0.92, cornerRadius: 999, showSheen: true)
    }

    static var liquidGlassIcon: LiquidGlassPressStyle {
        LiquidGlassPressStyle(pressedScale: 0.88, cornerRadius: 999, showSheen: false)
    }
}
