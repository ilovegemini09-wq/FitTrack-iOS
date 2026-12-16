import CoreGraphics
import XCTest
@testable import FitTrack

final class BentoGridAndDetailAnalyticsTests: XCTestCase {
    func testDefaultBentoLayoutPlacesLargeThenTwoSquares() {
        let layout = BentoGridLayoutEngine.computeLayout(
            items: HomeBentoItem.defaultLayout,
            containerWidth: 360,
            spacing: 12,
            unitRowHeight: 160
        )

        XCTAssertEqual(layout.placements.count, 3)

        // 0: Activity Ring (Large 2x2) -> row 0, col 0, full width, 2*160 + 12 = 332 height
        let p0 = layout.placements[0]
        XCTAssertEqual(p0.gridRow, 0)
        XCTAssertEqual(p0.gridCol, 0)
        XCTAssertEqual(p0.frame.width, 360, accuracy: 0.5)
        XCTAssertEqual(p0.frame.height, 332, accuracy: 0.5)

        // 1: Volume (Square 1x1) -> row 2, col 0
        let p1 = layout.placements[1]
        XCTAssertEqual(p1.gridRow, 2)
        XCTAssertEqual(p1.gridCol, 0)
        XCTAssertEqual(p1.frame.width, 174, accuracy: 0.5)

        // 2: Target Weight (Square 1x1) -> row 2, col 1
        let p2 = layout.placements[2]
        XCTAssertEqual(p2.gridRow, 2)
        XCTAssertEqual(p2.gridCol, 1)
        XCTAssertEqual(p2.frame.minX, 186, accuracy: 0.5)
        XCTAssertEqual(p2.frame.minY, p1.frame.minY, accuracy: 0.5)
    }

    func testWideBlockAdvancesToFullRowAfterSingleSquare() {
        let items = [
            HomeBentoItem(kind: .steps, size: .square),
            HomeBentoItem(kind: .muscleGroupSplit, size: .wide),
            HomeBentoItem(kind: .distance, size: .square),
        ]
        let layout = BentoGridLayoutEngine.computeLayout(
            items: items,
            containerWidth: 360,
            spacing: 12,
            unitRowHeight: 160
        )

        XCTAssertEqual(layout.placements[0].gridRow, 0)
        XCTAssertEqual(layout.placements[0].gridCol, 0)

        // Wide block must start on row 1, col 0 (not overlapping row 0 col 1)
        XCTAssertEqual(layout.placements[1].gridRow, 1)
        XCTAssertEqual(layout.placements[1].gridCol, 0)
        XCTAssertEqual(layout.placements[1].frame.width, 360, accuracy: 0.5)

        XCTAssertEqual(layout.placements[2].gridRow, 2)
        XCTAssertEqual(layout.placements[2].gridCol, 0)
    }

    func testResizeSnappingAndDragHitTesting() {
        let cellWidth: CGFloat = 174
        let rowHeight: CGFloat = 160

        XCTAssertEqual(
            BentoGridLayoutEngine.snappedSize(forPreviewSize: CGSize(width: 170, height: 155), cellWidth: cellWidth, unitRowHeight: rowHeight),
            .square
        )
        XCTAssertEqual(
            BentoGridLayoutEngine.snappedSize(forPreviewSize: CGSize(width: 310, height: 160), cellWidth: cellWidth, unitRowHeight: rowHeight),
            .wide
        )
        XCTAssertEqual(
            BentoGridLayoutEngine.snappedSize(forPreviewSize: CGSize(width: 320, height: 290), cellWidth: cellWidth, unitRowHeight: rowHeight),
            .large
        )

        let items = HomeBentoItem.defaultLayout
        let layout = BentoGridLayoutEngine.computeLayout(items: items, containerWidth: 360, spacing: 12, unitRowHeight: 160)
        let targetCenter = CGPoint(x: layout.placements[2].frame.midX, y: layout.placements[2].frame.midY)
        let targetIdx = BentoGridLayoutEngine.targetIndex(
            forDragCenter: targetCenter,
            draggingID: items[1].id,
            placements: layout.placements,
            containerWidth: 360
        )
        XCTAssertEqual(targetIdx, 2)

        // Drag center inside own slot must return nil (prevents ping-pong)
        let ownCenter = CGPoint(x: layout.placements[1].frame.midX, y: layout.placements[1].frame.midY)
        XCTAssertNil(
            BentoGridLayoutEngine.targetIndex(
                forDragCenter: ownCenter,
                draggingID: items[1].id,
                placements: layout.placements,
                containerWidth: 360
            )
        )

        // Live resize frame from right-column square expanding right should slide minX left within gridWidth
        let rightSquare = layout.placements[2].frame
        let widened = BentoGridLayoutEngine.liveResizeFrame(
            startFrame: rightSquare,
            translation: CGSize(width: 140, height: 150),
            cellWidth: cellWidth,
            unitRowHeight: rowHeight,
            containerWidth: 360
        )
        XCTAssertLessThanOrEqual(widened.maxX, 360.5)
        XCTAssertGreaterThanOrEqual(widened.minX, 0)
    }

    func testBentoLayoutPersistenceRoundTrip() {
        let persistence = LocalPersistence()
        let original = persistence.loadHomeBentoLayout()
        defer { persistence.saveHomeBentoLayout(original) }

        let custom = [
            HomeBentoItem(kind: .steps, size: .wide),
            HomeBentoItem(kind: .caloriesBurned, size: .square),
            HomeBentoItem(kind: .exercise1RM, size: .square, exerciseId: "bench-press-barbell"),
        ]
        persistence.saveHomeBentoLayout(custom)
        let loaded = persistence.loadHomeBentoLayout()
        XCTAssertEqual(loaded, custom)
    }

    func testHomeDetailAnalyticsPayloadsAcrossTimeframes() {
        let now = DateKey.parse("2026-12-06")
        let bench = ExerciseDefinition(
            id: "bench-press-barbell",
            name: "Bench Press (Barbell)",
            muscleGroup: .chest,
            equipment: "Barbell",
            kind: .strength
        )
        let workout = WorkoutSession(
            id: "w1",
            title: "Push Day",
            date: "2026-12-06",
            startedAt: "2026-12-06T09:00:00Z",
            durationSec: 2700,
            exercises: [
                WorkoutExerciseLog(
                    id: "e1",
                    exerciseId: "bench-press-barbell",
                    sets: [
                        WorkoutSet(id: "s1", weightKg: 100, reps: 5, rpe: 8.5, setType: .normal, completed: true)
                    ]
                )
            ]
        )
        let appData = AppData(
            exercises: [bench],
            workouts: [workout],
            bodyweight: [BodyweightEntry(id: "bw1", date: "2026-12-06", weightKg: 76.0)],
            measurements: [],
            goals: UserGoals()
        )
        let hkDaily: [String: HealthKitDailySnapshot] = [
            "2026-12-06": HealthKitDailySnapshot(
                dateKey: "2026-12-06",
                steps: 8500,
                walkingRunningDistanceKm: 6.2,
                activeEnergyKcal: 540
            )
        ]

        let steps7D = HomeDetailAnalytics.buildPayload(
            for: .steps,
            timeframe: .sevenDays,
            appData: appData,
            userProfile: .default,
            healthKitDaily: hkDaily,
            healthKitWorkouts: [:],
            bodyMeasurements: HealthKitBodyMeasurements(),
            units: .default,
            now: now
        )
        XCTAssertEqual(steps7D.points.count, 7)
        XCTAssertEqual(steps7D.heroValue, "8,500")
        XCTAssertEqual(steps7D.summary.peakLabel, "8,500")

        let calories7D = HomeDetailAnalytics.buildPayload(
            for: .caloriesBurned,
            timeframe: .sevenDays,
            appData: appData,
            userProfile: .default,
            healthKitDaily: hkDaily,
            healthKitWorkouts: ["w1": WorkoutHealthMetrics(workoutId: "w1", activeEnergyKcal: 342)],
            bodyMeasurements: HealthKitBodyMeasurements(),
            units: .default,
            now: now
        )
        XCTAssertEqual(calories7D.points.count, 7)
        XCTAssertEqual(calories7D.heroValue, "540")

        let volume1M = HomeDetailAnalytics.buildPayload(
            for: .volume,
            timeframe: .oneMonth,
            appData: appData,
            userProfile: .default,
            healthKitDaily: hkDaily,
            healthKitWorkouts: [:],
            bodyMeasurements: HealthKitBodyMeasurements(),
            units: .default,
            now: now
        )
        XCTAssertEqual(volume1M.points.count, 30)
        XCTAssertEqual(volume1M.heroValue, "500")

        let oneRMAll = HomeDetailAnalytics.buildPayload(
            for: .exercise1RM,
            timeframe: .all,
            appData: appData,
            userProfile: .default,
            healthKitDaily: hkDaily,
            healthKitWorkouts: [:],
            bodyMeasurements: HealthKitBodyMeasurements(),
            units: .default,
            exerciseId: "bench-press-barbell",
            now: now
        )
        XCTAssertEqual(oneRMAll.points.count, 1)
        XCTAssertEqual(oneRMAll.chartStyle, .lineArea)
    }

    func testRootPagerTabIndicatorProgressAndLiquidStretch() {
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 0.0), 0.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 0.5), 0.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 1.0), 0.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 1.5), 0.5, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 2.0), 1.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 2.5), 1.5, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 3.0), 2.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.tabIndicatorProgress(forPageProgress: 5.0), 2.0, accuracy: 0.001)

        XCTAssertEqual(RootPagerPage.liquidStretchScale(forTabProgress: 0.0), 1.0, accuracy: 0.001)
        XCTAssertEqual(RootPagerPage.liquidStretchScale(forTabProgress: 1.0), 1.0, accuracy: 0.001)
        XCTAssertGreaterThan(RootPagerPage.liquidStretchScale(forTabProgress: 0.5), 1.15)
        XCTAssertGreaterThan(RootPagerPage.liquidStretchScale(forTabProgress: 1.5), 1.15)
    }
}
