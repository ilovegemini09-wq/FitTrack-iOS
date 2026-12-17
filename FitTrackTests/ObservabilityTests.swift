import XCTest
@testable import FitTrack

@MainActor
final class MockCrashReportingBackend: CrashReportingBackend {
    struct RecordedNonFatal: Equatable {
        let domain: String
        let code: Int
        let message: String
        let userInfo: [String: String]
    }

    var isAvailable: Bool = true
    var isCollectionEnabled: Bool = true
    private(set) var breadcrumbs: [String] = []
    private(set) var nonFatals: [RecordedNonFatal] = []
    private(set) var customValues: [String: String] = [:]
    private(set) var lastUserID: String?

    func logBreadcrumb(_ message: String) {
        breadcrumbs.append(message)
    }

    func recordNonFatal(domain: String, code: Int, message: String, userInfo: [String: String]) {
        nonFatals.append(RecordedNonFatal(domain: domain, code: code, message: message, userInfo: userInfo))
    }

    func setCustomValue(_ value: String, forKey key: String) {
        customValues[key] = value
    }

    func setUserID(_ uid: String?) {
        lastUserID = uid
    }
}

final class ObservabilityTests: XCTestCase {
    private func makePersistence() -> LocalPersistence {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack-obs-\(UUID().uuidString)", isDirectory: true)
        let suite = "fittrack.obs.test.\(UUID().uuidString)"
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        return LocalPersistence(baseDirectory: dir, userDefaultsSuiteName: suite)
    }

    @MainActor
    private func makeService(
        persistence: LocalPersistence? = nil,
        backend: MockCrashReportingBackend = MockCrashReportingBackend(),
        dedupCooldown: TimeInterval = 300,
        nowProvider: @escaping () -> Date = Date.init
    ) -> (service: CrashReportingService, diagnostics: DiagnosticsLog, backend: MockCrashReportingBackend, persistence: LocalPersistence) {
        let p = persistence ?? makePersistence()
        let diagnostics = DiagnosticsLog()
        let service = CrashReportingService(
            persistence: p,
            diagnostics: diagnostics,
            backend: backend,
            dedupCooldown: dedupCooldown,
            enableMetricKit: false,
            nowProvider: nowProvider
        )
        diagnostics.onRecord = { entry in
            service.handleDiagnosticEntry(entry)
        }
        return (service, diagnostics, backend, p)
    }

    @MainActor
    func testDiagnosticEntryForwardsBreadcrumbAndNonFatalForErrorSources() {
        let (_, diagnostics, backend, _) = makeService()

        diagnostics.record(source: "persistence.error", message: "[appData:write] Disk full")
        diagnostics.record(source: "firestore.push", message: "Deadline exceeded")
        diagnostics.record(source: "firestore.listener.kinetix_app_data_v1", message: "Permission denied")

        XCTAssertEqual(backend.breadcrumbs.count, 3)
        XCTAssertEqual(backend.nonFatals.count, 3)
        XCTAssertEqual(backend.nonFatals[0].domain, "FitTrack.persistence.error")
        XCTAssertEqual(backend.nonFatals[0].code, 1001)
        XCTAssertEqual(backend.nonFatals[1].domain, "FitTrack.firestore.push")
        XCTAssertEqual(backend.nonFatals[2].domain, "FitTrack.firestore.listener.kinetix_app_data_v1")
    }

    @MainActor
    func testNonFatalDeduplicationPreventsFloodingWithinCooldownWindow() {
        var currentNow = Date(timeIntervalSince1970: 1_000)
        let (_, diagnostics, backend, _) = makeService(dedupCooldown: 300, nowProvider: { currentNow })

        diagnostics.record(source: "firestore.push", message: "Network offline")
        currentNow = currentNow.addingTimeInterval(60)
        diagnostics.record(source: "firestore.push", message: "Network offline")

        XCTAssertEqual(backend.breadcrumbs.count, 2)
        XCTAssertEqual(backend.nonFatals.count, 1)

        // After cooldown expires, identical error is recorded again.
        currentNow = currentNow.addingTimeInterval(300)
        diagnostics.record(source: "firestore.push", message: "Network offline")
        XCTAssertEqual(backend.nonFatals.count, 2)
    }

    @MainActor
    func testInfoAndMergeDiagnosticsLogBreadcrumbWithoutRecordingNonFatal() {
        let (_, diagnostics, backend, _) = makeService()

        diagnostics.record(source: "firestore.merge", message: "Merged 2 workouts")
        diagnostics.record(source: "persistence.recovered", message: "Restored from backup")

        XCTAssertEqual(backend.breadcrumbs.count, 2)
        XCTAssertTrue(backend.nonFatals.isEmpty)
    }

    @MainActor
    func testDisablingCrashReportingPersistsPreferenceAndSuppressesReporting() {
        let persistence = makePersistence()
        let backend = MockCrashReportingBackend()
        let (service, diagnostics, _, _) = makeService(persistence: persistence, backend: backend)

        XCTAssertTrue(service.isEnabled)
        service.setEnabled(false)

        XCTAssertFalse(service.isEnabled)
        XCTAssertFalse(backend.isCollectionEnabled)
        XCTAssertFalse(persistence.loadCrashReportingEnabled())

        diagnostics.record(source: "persistence.error", message: "Should be suppressed")
        XCTAssertTrue(backend.breadcrumbs.isEmpty)
        XCTAssertTrue(backend.nonFatals.isEmpty)

        // Persisted across reload
        let (reloaded, _, _, _) = makeService(persistence: persistence, backend: MockCrashReportingBackend())
        XCTAssertFalse(reloaded.isEnabled)
    }

    @MainActor
    func testAuthChangeSetsAndClearsAnonymizedUserIDWithoutEmail() {
        let backend = MockCrashReportingBackend()
        let (service, _, _, _) = makeService(backend: backend)

        service.setUserID("uid-12345")
        XCTAssertEqual(backend.lastUserID, "uid-12345")

        service.setUserID(nil)
        XCTAssertNil(backend.lastUserID)

        service.updateContext(
            syncStatus: .synced(Date()),
            workoutCount: 12,
            hasPendingSync: false,
            languageCode: "vi"
        )
        XCTAssertEqual(backend.customValues["sync_status"], "synced")
        XCTAssertEqual(backend.customValues["workout_count"], "12")
        XCTAssertEqual(backend.customValues["has_pending_sync"], "false")
        XCTAssertEqual(backend.customValues["app_language"], "vi")
    }

    @MainActor
    func testMetricKitSummaryRecordsDiagnosticAndNonFatalForCrashesAndHangs() {
        let (service, diagnostics, backend, _) = makeService()

        service.handleMetricKitSummary(
            MetricKitSummary(crashCount: 1, hangCount: 2, cpuExceptionCount: 0, diskWriteExceptionCount: 1)
        )

        XCTAssertEqual(service.metricKitDiagnosticsReceivedCount, 1)
        XCTAssertTrue(diagnostics.entries.contains(where: { $0.source == "metrickit.diagnostic" }))
        XCTAssertEqual(backend.nonFatals.count, 1)
        XCTAssertEqual(backend.nonFatals[0].domain, "FitTrack.MetricKit")
        XCTAssertEqual(backend.nonFatals[0].userInfo["crashes"], "1")
        XCTAssertEqual(backend.nonFatals[0].userInfo["hangs"], "2")
    }

    @MainActor
    func testSendTestNonFatalReportRecordsTaggedEvent() {
        let (service, diagnostics, backend, _) = makeService()

        service.sendTestNonFatalReport()

        XCTAssertTrue(diagnostics.entries.contains(where: { $0.source == "crashlytics.test" }))
        XCTAssertEqual(backend.nonFatals.count, 1)
        XCTAssertEqual(backend.nonFatals[0].domain, "FitTrack.TestNonFatal")
        XCTAssertEqual(backend.nonFatals[0].code, 9001)
    }

    @MainActor
    func testNonFatalDedupHandlesClockRollback() {
        var currentNow = Date(timeIntervalSince1970: 1_765_000_500)
        let (service, diagnostics, backend, _) = makeService(dedupCooldown: 300, nowProvider: { currentNow })

        diagnostics.record(source: "firestore.push", message: "First failure")
        XCTAssertEqual(backend.nonFatals.count, 1)

        // Clock moves backward by 100s -> negative elapsed must NOT suppress forever
        currentNow = currentNow.addingTimeInterval(-100)
        diagnostics.record(source: "firestore.push", message: "First failure")
        XCTAssertEqual(backend.nonFatals.count, 2)
    }
}
