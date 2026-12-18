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

    @MainActor
    func testDiagnosticsLogPersistsAcrossInstancesAndSurvivesRestart() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack-diag-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
        }
        let logURL = dir.appendingPathComponent("diag.json")

        let session1 = DiagnosticsLog(storageURL: logURL, maxEntries: 50, sessionID: "SESS1111")
        session1.record(source: "persistence.error", message: "Disk write failed")
        session1.record(source: "app.lifecycle", message: "Launched")
        session1.flushToDisk()

        let session2 = DiagnosticsLog(storageURL: logURL, maxEntries: 50, sessionID: "SESS2222")
        XCTAssertEqual(session2.entries.count, 2)
        XCTAssertEqual(session2.entries[0].source, "app.lifecycle")
        XCTAssertEqual(session2.entries[0].sessionID, "SESS1111")
        XCTAssertEqual(session2.entries[1].severity, .error)
        XCTAssertEqual(session2.totalErrorCount, 1)
        XCTAssertEqual(session2.currentSessionErrorCount, 0)

        session2.clear()
        XCTAssertTrue(session2.entries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: logURL.path))
    }

    @MainActor
    func testDiagnosticsLogIgnoresCorruptLogFileGracefully() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fittrack-diag-corrupt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: dir)
        }
        let logURL = dir.appendingPathComponent("diag.json")
        try Data("not valid json {{{".utf8).write(to: logURL)

        let log = DiagnosticsLog(storageURL: logURL, sessionID: "SESS3333")
        XCTAssertTrue(log.entries.isEmpty)

        log.record(source: "audio.error", message: "Audio session failed")
        let reloaded = DiagnosticsLog(storageURL: logURL, sessionID: "SESS4444")
        XCTAssertEqual(reloaded.entries.count, 1)
        XCTAssertEqual(reloaded.entries[0].source, "audio.error")
    }

    func testDiagnosticSanitizerRedactsEmailsTokensAndAPIKeys() {
        let raw = "User john.doe@example.com failed with Bearer abc.def.ghi and AIzaSyDummyKeyValue123456789012 and sk-test1234567890abcdef and api_key=mySecret123"
        let clean = DiagnosticSanitizer.sanitize(raw)

        XCTAssertFalse(clean.contains("john.doe@example.com"))
        XCTAssertFalse(clean.contains("abc.def.ghi"))
        XCTAssertFalse(clean.contains("AIzaSyDummyKeyValue123456789012"))
        XCTAssertFalse(clean.contains("sk-test1234567890abcdef"))
        XCTAssertFalse(clean.contains("mySecret123"))
        XCTAssertTrue(clean.contains("[redacted-email]"))
        XCTAssertTrue(clean.contains("[redacted-token]"))
        XCTAssertTrue(clean.contains("[redacted-key]"))
    }

    @MainActor
    func testBugReportGeneratorRendersStructuredMarkdownAndWritesFile() throws {
        let entry = DiagnosticEntry(
            sessionID: "OLD12345",
            severity: .error,
            source: "firestore.push",
            message: "Permission denied for user@example.com",
            file: "SyncCoordinator.swift",
            line: 642
        )
        let snapshot = BugReportSnapshot(
            appVersion: "2.2.50",
            buildNumber: "50",
            bundleID: "com.minh.fittrack.native",
            deviceModel: "iPhone16,1",
            osVersion: "Version 26.0",
            appLanguage: "en",
            systemLocale: "en_US",
            currentSessionID: "CUR99999",
            supportID: "FT-CUR9-UID1",
            isFirebaseConfigured: true,
            syncStatusLabel: "error: offline",
            hasPendingSync: true,
            crashReportingStatus: "Crashlytics + MetricKit",
            storageHealth: LocalStorageHealthSummary(
                primaryAppDataBytes: 2048,
                hasAppDataBackup: true,
                appDataBackupModifiedAt: Date(),
                quarantinedFileCount: 0
            ),
            workoutCount: 15,
            exerciseCount: 112,
            bodyweightCount: 4,
            hasActiveDraft: false,
            userNote: "Sync failed after workout",
            entries: [entry]
        )

        let markdown = BugReportGenerator.renderMarkdown(from: snapshot)
        XCTAssertTrue(markdown.contains("# FitTrack Bug Report"))
        XCTAssertTrue(markdown.contains("FT-CUR9-UID1"))
        XCTAssertTrue(markdown.contains("Sync failed after workout"))
        XCTAssertTrue(markdown.contains("## Errors & Warnings (1)"))
        XCTAssertTrue(markdown.contains("[prev:OLD12345]"))
        XCTAssertTrue(markdown.contains("(SyncCoordinator.swift:642)"))
        XCTAssertTrue(markdown.contains("[redacted-email]"))
        XCTAssertFalse(markdown.contains("user@example.com"))

        let fileURL = try BugReportGenerator.writeTemporaryReportFile(from: snapshot)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: fileURL)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        let diskText = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertEqual(diskText, markdown)
    }

    @MainActor
    func testServiceDiagnosticCallbacksForwardErrorsToDiagnosticsLog() {
        let diag = DiagnosticsLog()
        let updateChecker = UpdateCheckerService()
        updateChecker.onDiagnostic = { severity, source, message, file, line in
            diag.record(source: source, message: message, severity: severity, file: file, line: line)
        }
        updateChecker.onDiagnostic?(.warning, "update.error", "Simulated offline", "UpdateCheckerService.swift", 287)

        XCTAssertEqual(diag.entries.count, 1)
        XCTAssertEqual(diag.entries[0].source, "update.error")
        XCTAssertEqual(diag.entries[0].severity, .warning)
        XCTAssertEqual(diag.entries[0].locationLabel, "UpdateCheckerService.swift:287")
    }
}
