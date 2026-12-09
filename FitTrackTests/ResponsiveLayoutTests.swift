import XCTest
@testable import FitTrack

final class ResponsiveLayoutTests: XCTestCase {
    func testIPhonePortraitLayouts() {
        let se = ResponsiveLayout.make(
            viewportSize: CGSize(width: 375, height: 647),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(se.sizeTier, .compact)
        XCTAssertFalse(se.isLandscape)
        XCTAssertFalse(se.isCompactHeight)
        XCTAssertFalse(se.isWide)
        XCTAssertEqual(se.contentWidth, 375)
        XCTAssertEqual(se.usableWidth, 343)
        XCTAssertEqual(se.statsBentoColumns, 2)
        XCTAssertEqual(se.statsChartColumns, 1)
        XCTAssertEqual(se.routineGridColumns, 2)
        XCTAssertEqual(se.workoutExerciseColumns, 1)
        XCTAssertFalse(se.usesWideSetRow)
        XCTAssertFalse(se.prefersInlineNavigationTitle)

        let standard = ResponsiveLayout.make(
            viewportSize: CGSize(width: 393, height: 759),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(standard.sizeTier, .compact)
        XCTAssertEqual(standard.contentWidth, 393)
        XCTAssertFalse(standard.usesWideSetRow)

        let proMax = ResponsiveLayout.make(
            viewportSize: CGSize(width: 440, height: 860),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(proMax.sizeTier, .compact)
        XCTAssertEqual(proMax.contentWidth, 440)
        XCTAssertFalse(proMax.usesWideSetRow)
    }

    func testKeyboardOpenInIPhonePortraitStaysCompact() {
        // Software keyboard shrinks viewport height below width while verticalSizeClass remains .regular
        let seWithKeyboard = ResponsiveLayout.make(
            viewportSize: CGSize(width: 375, height: 340),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(seWithKeyboard.sizeTier, .compact)
        XCTAssertFalse(seWithKeyboard.isLandscape)
        XCTAssertFalse(seWithKeyboard.isCompactHeight)
        XCTAssertFalse(seWithKeyboard.usesWideSetRow)
    }

    func testIPhoneLandscapeLayoutsWithSafeAreas() {
        let seLandscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 667, height: 375),
            horizontalSizeClass: .compact,
            verticalSizeClass: .compact
        )
        XCTAssertEqual(seLandscape.sizeTier, .landscapePhone)
        XCTAssertTrue(seLandscape.isLandscape)
        XCTAssertTrue(seLandscape.isCompactHeight)
        XCTAssertTrue(seLandscape.isWide)
        XCTAssertTrue(seLandscape.usesSideBySideDashboard)
        XCTAssertFalse(seLandscape.usesThreeColumnHome)
        XCTAssertEqual(seLandscape.statsBentoColumns, 4)
        XCTAssertEqual(seLandscape.statsChartColumns, 2)
        XCTAssertEqual(seLandscape.routineGridColumns, 3)
        XCTAssertEqual(seLandscape.workoutExerciseColumns, 1)
        XCTAssertTrue(seLandscape.usesWideSetRow)
        XCTAssertTrue(seLandscape.prefersInlineNavigationTitle)

        let standardLandscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 734, height: 372),
            horizontalSizeClass: .compact,
            verticalSizeClass: .compact
        )
        XCTAssertEqual(standardLandscape.sizeTier, .landscapePhone)
        XCTAssertEqual(standardLandscape.contentWidth, 734)
        XCTAssertTrue(standardLandscape.usesWideSetRow)

        // Pro Max iPhone landscape reports horizontalSizeClass == .regular, verticalSizeClass == .compact
        let proMaxLandscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 808, height: 409),
            horizontalSizeClass: .regular,
            verticalSizeClass: .compact
        )
        XCTAssertEqual(proMaxLandscape.sizeTier, .landscapePhone)
        XCTAssertTrue(proMaxLandscape.isLandscape)
        XCTAssertTrue(proMaxLandscape.isCompactHeight)
        XCTAssertEqual(proMaxLandscape.contentWidth, 808)
        XCTAssertEqual(proMaxLandscape.workoutExerciseColumns, 1)
        XCTAssertTrue(proMaxLandscape.usesWideSetRow)
    }

    func testIPadAndSlideOverLayouts() {
        let miniPortrait = ResponsiveLayout.make(
            viewportSize: CGSize(width: 744, height: 1089),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(miniPortrait.sizeTier, .regularPad)
        XCTAssertFalse(miniPortrait.isLandscape)
        XCTAssertFalse(miniPortrait.isCompactHeight)
        XCTAssertTrue(miniPortrait.usesSideBySideDashboard)
        XCTAssertFalse(miniPortrait.usesThreeColumnHome)
        XCTAssertEqual(miniPortrait.workoutExerciseColumns, 1)
        XCTAssertTrue(miniPortrait.usesWideSetRow)

        let pad11Landscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 1180, height: 776),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(pad11Landscape.sizeTier, .regularPad)
        XCTAssertTrue(pad11Landscape.isLandscape)
        XCTAssertTrue(pad11Landscape.usesThreeColumnHome)
        XCTAssertEqual(pad11Landscape.routineGridColumns, 4)
        XCTAssertEqual(pad11Landscape.workoutExerciseColumns, 2)
        XCTAssertTrue(pad11Landscape.usesWideSetRow)

        let pad13Landscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 1366, height: 980),
            horizontalSizeClass: .regular,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(pad13Landscape.contentWidth, 1200)
        XCTAssertEqual(pad13Landscape.workoutExerciseColumns, 2)

        let slideOver = ResponsiveLayout.make(
            viewportSize: CGSize(width: 320, height: 776),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(slideOver.sizeTier, .compact)
        XCTAssertEqual(slideOver.contentWidth, 320)
        XCTAssertFalse(slideOver.usesWideSetRow)
    }

    func testRotationRoundTripIsDeterministicAndBounded() {
        let portrait = ResponsiveLayout.make(
            viewportSize: CGSize(width: 393, height: 759),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        let landscape = ResponsiveLayout.make(
            viewportSize: CGSize(width: 734, height: 372),
            horizontalSizeClass: .compact,
            verticalSizeClass: .compact
        )
        let rotatedBack = ResponsiveLayout.make(
            viewportSize: CGSize(width: 393, height: 759),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )

        XCTAssertNotEqual(portrait, landscape)
        XCTAssertEqual(portrait, rotatedBack)
        XCTAssertEqual(rotatedBack.contentWidth, 393)
        XCTAssertFalse(rotatedBack.usesWideSetRow)
    }

    func testInvalidAndZeroViewportGuards() {
        let invalid = ResponsiveLayout.make(
            viewportSize: CGSize(width: CGFloat(-100), height: CGFloat.nan),
            horizontalSizeClass: .compact,
            verticalSizeClass: .regular
        )
        XCTAssertEqual(invalid.viewportWidth, 0)
        XCTAssertEqual(invalid.viewportHeight, 0)
        XCTAssertEqual(invalid.contentWidth, 0)
        XCTAssertEqual(invalid.usableWidth, 0)
        XCTAssertEqual(invalid.sizeTier, .compact)
    }

    func testSetRowWideMetricsFitInsideCardThreshold() {
        // Card padding (32) + drop-set container padding (16) + row horizontal padding (20) = 68pt
        let overhead: CGFloat = 32 + 16 + (SetRowMetrics.wideHorizontalPadding * 2)
        let availableInnerWidth = ResponsiveLayout.wideSetRowCardThreshold - overhead
        XCTAssertGreaterThanOrEqual(availableInnerWidth, SetRowMetrics.wideMinimumInnerWidth)
    }

    func testStatsSubTabsOrderPlacesHistoryToRightOfStats() {
        XCTAssertEqual(StatsTabView.SubTab.allCases, [.stats, .history])
        XCTAssertEqual(StatsTabView.SubTab.stats.rawValue, "Stats")
        XCTAssertEqual(StatsTabView.SubTab.history.rawValue, "History")
    }

    func testTabActivationTrackerReplaysOnSwitchAndIgnoresReselect() {
        var tracker = TabActivationTracker()
        XCTAssertEqual(tracker.homeToken, 1)
        XCTAssertEqual(tracker.statsToken, 0)

        // Switching Home -> Stats (when Stats sub-tab is active) increments statsToken
        tracker.handleTabChange(from: .home, to: .stats, statsSubTab: .stats)
        XCTAssertEqual(tracker.homeToken, 1)
        XCTAssertEqual(tracker.statsToken, 1)

        // Re-selecting Stats while already on Stats is a no-op
        tracker.handleTabChange(from: .stats, to: .stats, statsSubTab: .stats)
        XCTAssertEqual(tracker.homeToken, 1)
        XCTAssertEqual(tracker.statsToken, 1)

        // Switching Stats -> Home increments homeToken; re-selecting Home is a no-op
        tracker.handleTabChange(from: .stats, to: .home, statsSubTab: .stats)
        XCTAssertEqual(tracker.homeToken, 2)
        XCTAssertEqual(tracker.statsToken, 1)

        tracker.handleTabChange(from: .home, to: .home, statsSubTab: .stats)
        XCTAssertEqual(tracker.homeToken, 2)
        XCTAssertEqual(tracker.statsToken, 1)

        // Switching to Stats while History sub-tab is active does not replay Stats charts
        tracker.handleTabChange(from: .home, to: .stats, statsSubTab: .history)
        XCTAssertEqual(tracker.statsToken, 1)

        // Switching to Workout leaves both tokens unchanged
        tracker.handleTabChange(from: .stats, to: .workout, statsSubTab: .stats)
        XCTAssertEqual(tracker.homeToken, 2)
        XCTAssertEqual(tracker.statsToken, 1)
    }
}
