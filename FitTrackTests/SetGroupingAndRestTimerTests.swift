import XCTest
@testable import FitTrack

final class SetGroupingAndRestTimerTests: XCTestCase {
    func testDropSetsChainOntoWorkingSetAndNumberingSkipsWarmupAndDrop() {
        let sets: [WorkoutSet] = [
            WorkoutSet(id: "w1", weightKg: 40, reps: 10, setType: .warmup, completed: false),
            WorkoutSet(id: "n1", weightKg: 80, reps: 8, setType: .normal, completed: false),
            WorkoutSet(id: "d1", weightKg: 60, reps: 10, setType: .drop, completed: false),
            WorkoutSet(id: "d2", weightKg: 40, reps: 12, setType: .drop, completed: false),
            WorkoutSet(id: "f1", weightKg: 80, reps: 6, setType: .failure, completed: false),
            WorkoutSet(id: "d3", weightKg: 50, reps: 10, setType: .drop, completed: false),
        ]

        let groups = SetGrouping.buildGroups(from: sets)
        XCTAssertEqual(groups.count, 3)

        XCTAssertEqual(groups[0].parentType, .warmup)
        XCTAssertFalse(groups[0].hasDrops)
        XCTAssertEqual(groups[0].items.map(\.id), ["w1"])
        XCTAssertFalse(groups[0].items[0].canDropSet)

        XCTAssertEqual(groups[1].parentType, .normal)
        XCTAssertTrue(groups[1].hasDrops)
        XCTAssertEqual(groups[1].items.map(\.id), ["n1", "d1", "d2"])
        XCTAssertEqual(groups[1].items[0].workingNumber, 1)
        XCTAssertFalse(groups[1].items[0].canDropSet) // preceded by warmup
        XCTAssertTrue(groups[1].items[1].canDropSet)

        XCTAssertEqual(groups[2].parentType, .failure)
        XCTAssertTrue(groups[2].hasDrops)
        XCTAssertEqual(groups[2].items.map(\.id), ["f1", "d3"])
        XCTAssertEqual(groups[2].items[0].workingNumber, 2)
    }

    func testSupersetAndStandaloneDropSetHandling() {
        let sets: [WorkoutSet] = [
            WorkoutSet(id: "s1", weightKg: 50, reps: 12, setType: .superset, completed: false),
            WorkoutSet(id: "d0", weightKg: 40, reps: 12, setType: .drop, completed: false),
        ]

        let groups = SetGrouping.buildGroups(from: sets)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].parentType, .superset)
        XCTAssertTrue(groups[0].hasDrops)
        XCTAssertEqual(groups[0].items.count, 2)
        XCTAssertEqual(groups[0].items[0].workingNumber, 1)
    }

    func testShouldAutoStartRestSkipsBeforeUncompletedDropSet() {
        let sets: [WorkoutSet] = [
            WorkoutSet(id: "n1", weightKg: 80, reps: 8, setType: .normal, completed: true),
            WorkoutSet(id: "d1", weightKg: 60, reps: 10, setType: .drop, completed: false),
            WorkoutSet(id: "d2", weightKg: 40, reps: 12, setType: .drop, completed: false),
            WorkoutSet(id: "n2", weightKg: 80, reps: 8, setType: .normal, completed: false),
        ]

        XCTAssertFalse(SetGrouping.shouldAutoStartRest(in: sets, completedIndex: 0))
        XCTAssertFalse(SetGrouping.shouldAutoStartRest(in: sets, completedIndex: 1))
        XCTAssertTrue(SetGrouping.shouldAutoStartRest(in: sets, completedIndex: 2))
        XCTAssertTrue(SetGrouping.shouldAutoStartRest(in: sets, completedIndex: 3))
    }

    @MainActor
    func testRestTimerStartAdjustClearAndRestore() async {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        let manager = RestTimerManager(audioManager: audio)

        manager.start(seconds: 90, exerciseName: "Bench Press")
        XCTAssertTrue(manager.isActive)
        XCTAssertEqual(manager.totalSeconds, 90)
        XCTAssertEqual(manager.exerciseName, "Bench Press")
        XCTAssertGreaterThan(manager.remainingSeconds(), 85)

        manager.adjust(by: 15)
        XCTAssertTrue(manager.isActive)
        XCTAssertGreaterThan(manager.remainingSeconds(), 95)

        manager.clear()
        XCTAssertFalse(manager.isActive)
        XCTAssertNil(manager.endDate)
        XCTAssertEqual(manager.remainingSeconds(), 0)

        manager.restore(
            endDate: Date().addingTimeInterval(-10),
            totalSeconds: 60,
            exerciseName: "Squat"
        )
        XCTAssertFalse(manager.isActive)

        manager.restore(
            endDate: Date().addingTimeInterval(45),
            totalSeconds: 60,
            exerciseName: "Squat"
        )
        XCTAssertTrue(manager.isActive)
        XCTAssertEqual(manager.exerciseName, "Squat")
        manager.clear()
    }

    @MainActor
    func testRestTimerDoesNotAlertWhenExpiredInBackground() {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        let manager = RestTimerManager(audioManager: audio)

        manager.start(seconds: 30, exerciseName: "Squat")
        manager.markEnteredBackground()

        let afterExpiry = Date().addingTimeInterval(45)
        // Even if TimelineView ticks during transition before markBecameActive, no alert fires in background.
        manager.checkExpiration(at: afterExpiry, playAlertIfExpired: true)
        manager.markBecameActive(at: afterExpiry)

        XCTAssertFalse(manager.isActive)
        XCTAssertNil(manager.endDate)
        XCTAssertEqual(manager.foregroundAlertCount, 0)
    }

    @MainActor
    func testRestTimerAlertsOnceWhenExpiredInForegroundAndWhenReturningBeforeExpiry() {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        let manager = RestTimerManager(audioManager: audio)

        manager.start(seconds: 20, exerciseName: "Bench Press")
        let afterExpiry = Date().addingTimeInterval(25)
        manager.checkExpiration(at: afterExpiry, playAlertIfExpired: true)
        manager.checkExpiration(at: afterExpiry.addingTimeInterval(5), playAlertIfExpired: true)

        XCTAssertEqual(manager.foregroundAlertCount, 1)
        XCTAssertFalse(manager.isActive)

        // Start again, background briefly, return BEFORE expiry, then expire in foreground.
        manager.start(seconds: 20, exerciseName: "Deadlift")
        manager.markEnteredBackground()
        manager.markBecameActive(at: Date().addingTimeInterval(5))
        XCTAssertTrue(manager.isActive)

        manager.checkExpiration(at: Date().addingTimeInterval(25), playAlertIfExpired: true)
        XCTAssertEqual(manager.foregroundAlertCount, 2)
        manager.clear()
    }

    func testWorkoutDurationComponentsRoundTripAndFormatting() {
        let parts1 = WorkoutDurationComponents.from(seconds: 4523) // 1h 15m 23s
        XCTAssertEqual(parts1.hours, 1)
        XCTAssertEqual(parts1.minutes, 15)
        XCTAssertEqual(parts1.seconds, 23)
        XCTAssertEqual(
            WorkoutDurationComponents.totalSeconds(hours: parts1.hours, minutes: parts1.minutes, seconds: parts1.seconds),
            4523
        )
        XCTAssertEqual(
            WorkoutDurationComponents.formatted(hours: parts1.hours, minutes: parts1.minutes, seconds: parts1.seconds),
            "1h 15m 23s"
        )

        let parts2 = WorkoutDurationComponents.from(seconds: 2705) // 45m 05s
        XCTAssertEqual(parts2.hours, 0)
        XCTAssertEqual(parts2.minutes, 45)
        XCTAssertEqual(parts2.seconds, 5)
        XCTAssertEqual(
            WorkoutDurationComponents.formatted(hours: parts2.hours, minutes: parts2.minutes, seconds: parts2.seconds),
            "45m 05s"
        )

        let parts3 = WorkoutDurationComponents.from(seconds: -10)
        XCTAssertEqual(parts3.hours, 0)
        XCTAssertEqual(parts3.minutes, 0)
        XCTAssertEqual(parts3.seconds, 0)
        XCTAssertEqual(WorkoutDurationComponents.formatted(hours: 0, minutes: 0, seconds: 42), "42s")
    }

    @MainActor
    func testLateForegroundNotificationCannotKillNewlyExtendedTimerOrOrphanExtend() {
        let persistence = LocalPersistence()
        let audio = AudioManager(persistence: persistence)
        let manager = RestTimerManager(audioManager: audio)

        manager.start(seconds: 60, exerciseName: "Squat")
        // Late notification delivery for generation 999 while timer still has ~60s left must NOT kill active timer
        manager.handleForegroundNotificationDelivered(generation: 999)
        XCTAssertTrue(manager.isActive)
        XCTAssertEqual(manager.foregroundAlertCount, 0)

        manager.clear()

        // Guarded orphan extend (when no activeDraft exists) clears instead of starting timer
        manager.canExtendFromNotification = { false }
        manager.handleNotificationAction(.extend(seconds: 30, exerciseName: "Squat"))
        XCTAssertFalse(manager.isActive)
        XCTAssertNil(manager.endDate)
    }
}
