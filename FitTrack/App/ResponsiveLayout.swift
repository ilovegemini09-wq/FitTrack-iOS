import SwiftUI

public enum LayoutSizeTier: String, Equatable, Sendable {
    case compact
    case landscapePhone
    case regularPad
}

public struct ResponsiveLayout: Equatable, Sendable {
    public static let maxContentWidth: CGFloat = 1200
    public static let wideSetRowCardThreshold: CGFloat = 520

    public let viewportWidth: CGFloat
    public let viewportHeight: CGFloat
    public let isLandscape: Bool
    public let isCompactHeight: Bool
    public let sizeTier: LayoutSizeTier

    public init(
        viewportWidth: CGFloat,
        viewportHeight: CGFloat,
        isLandscape: Bool,
        isCompactHeight: Bool,
        sizeTier: LayoutSizeTier
    ) {
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
        self.isLandscape = isLandscape
        self.isCompactHeight = isCompactHeight
        self.sizeTier = sizeTier
    }

    public static func make(
        viewportSize: CGSize,
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalSizeClass: UserInterfaceSizeClass?
    ) -> ResponsiveLayout {
        let width = viewportSize.width.isFinite ? max(0, viewportSize.width) : 0
        let height = viewportSize.height.isFinite ? max(0, viewportSize.height) : 0

        let tier: LayoutSizeTier
        let isLandscape: Bool

        if verticalSizeClass == .compact {
            tier = .landscapePhone
            isLandscape = true
        } else if horizontalSizeClass == .regular && verticalSizeClass == .regular {
            if width >= 680 {
                tier = .regularPad
                isLandscape = width > height
            } else {
                tier = .compact
                isLandscape = false
            }
        } else if horizontalSizeClass == .compact && verticalSizeClass == .regular {
            tier = .compact
            isLandscape = false
        } else {
            if width >= 680 && height >= 680 {
                tier = .regularPad
                isLandscape = width > height
            } else if width > height && width >= 560 {
                tier = .landscapePhone
                isLandscape = true
            } else {
                tier = .compact
                isLandscape = false
            }
        }

        let isCompactHeight = (tier == .landscapePhone) || (verticalSizeClass == .compact)
        return ResponsiveLayout(
            viewportWidth: width,
            viewportHeight: height,
            isLandscape: isLandscape,
            isCompactHeight: isCompactHeight,
            sizeTier: tier
        )
    }

    public var isWide: Bool {
        sizeTier != .compact
    }

    public var horizontalPadding: CGFloat {
        switch sizeTier {
        case .compact, .landscapePhone:
            return 16
        case .regularPad:
            return viewportWidth >= 1000 ? 24 : 20
        }
    }

    public var contentWidth: CGFloat {
        viewportWidth > 0 ? min(viewportWidth, Self.maxContentWidth) : 0
    }

    public var usableWidth: CGFloat {
        max(0, contentWidth - horizontalPadding * 2)
    }

    public var usesSideBySideDashboard: Bool {
        isWide && usableWidth >= 600
    }

    public var usesThreeColumnHome: Bool {
        sizeTier == .regularPad && usableWidth >= 960
    }

    public var statsBentoColumns: Int {
        usesSideBySideDashboard ? 4 : 2
    }

    public var statsChartColumns: Int {
        usesSideBySideDashboard ? 2 : 1
    }

    public var routineGridColumns: Int {
        if usableWidth >= 860 { return 4 }
        if usableWidth >= 620 { return 3 }
        return 2
    }

    public var workoutExerciseColumns: Int {
        (sizeTier == .regularPad && usableWidth >= 1040) ? 2 : 1
    }

    public var activeWorkoutCardWidth: CGFloat {
        workoutExerciseColumns == 2
            ? max(0, (usableWidth - 14) / 2)
            : usableWidth
    }

    public var usesWideSetRow: Bool {
        activeWorkoutCardWidth >= Self.wideSetRowCardThreshold
    }

    public var calendarPaneWidth: CGFloat {
        usesSideBySideDashboard
            ? max(0, (usableWidth - 14) * 0.54)
            : usableWidth
    }

    public var prefersInlineNavigationTitle: Bool {
        isCompactHeight
    }

    public func bottomScrollInset(
        hasOngoingBar: Bool,
        hasRestTimer: Bool,
        hasMusicBar: Bool = false,
        isMusicBarExpanded: Bool = false,
        usesNativeTabBar: Bool = false
    ) -> CGFloat {
        let musicOffset: CGFloat
        if hasMusicBar {
            if usesNativeTabBar {
                musicOffset = isMusicBarExpanded
                    ? (isCompactHeight ? 136 : 164)
                    : (isCompactHeight ? 58 : 66)
            } else {
                musicOffset = isMusicBarExpanded ? 148 : 62
            }
        } else {
            musicOffset = 0
        }

        if usesNativeTabBar {
            let base: CGFloat = hasRestTimer ? (isCompactHeight ? 96 : 112) : 20
            return base + musicOffset
        }
        if isCompactHeight {
            let base: CGFloat = hasRestTimer ? 148 : 76
            return base + musicOffset
        }
        if hasRestTimer {
            return 188 + musicOffset
        }
        let base: CGFloat = hasOngoingBar ? 164 : 104
        return base + musicOffset
    }
}

private struct ResponsiveLayoutKey: EnvironmentKey {
    static let defaultValue = ResponsiveLayout.make(
        viewportSize: CGSize(width: 393, height: 759),
        horizontalSizeClass: .compact,
        verticalSizeClass: .regular
    )
}

public extension EnvironmentValues {
    var responsiveLayout: ResponsiveLayout {
        get { self[ResponsiveLayoutKey.self] }
        set { self[ResponsiveLayoutKey.self] = newValue }
    }
}

public struct ResponsiveLayoutReader<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var viewportSize: CGSize = .zero

    private let content: (ResponsiveLayout) -> Content

    public init(@ViewBuilder content: @escaping (ResponsiveLayout) -> Content) {
        self.content = content
    }

    public var body: some View {
        let layout = ResponsiveLayout.make(
            viewportSize: viewportSize,
            horizontalSizeClass: horizontalSizeClass,
            verticalSizeClass: verticalSizeClass
        )
        content(layout)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.responsiveLayout, layout)
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                if viewportSize != newSize {
                    viewportSize = newSize
                }
            }
    }
}

public extension View {
    func responsivePageContainer(
        _ layout: ResponsiveLayout,
        topPadding: CGFloat = 8,
        bottomPadding: CGFloat
    ) -> some View {
        self
            .padding(.horizontal, layout.horizontalPadding)
            .padding(.top, topPadding)
            .padding(.bottom, bottomPadding)
            .frame(
                width: layout.contentWidth > 0 ? layout.contentWidth : nil,
                alignment: .topLeading
            )
            .frame(maxWidth: .infinity, alignment: .center)
    }
}
