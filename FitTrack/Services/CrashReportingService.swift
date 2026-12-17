@preconcurrency import FirebaseCore
@preconcurrency import FirebaseCrashlytics
import Foundation
@preconcurrency import MetricKit
import Observation
import os

@MainActor
public protocol CrashReportingBackend: AnyObject {
    var isAvailable: Bool { get }
    var isCollectionEnabled: Bool { get set }
    func logBreadcrumb(_ message: String)
    func recordNonFatal(domain: String, code: Int, message: String, userInfo: [String: String])
    func setCustomValue(_ value: String, forKey key: String)
    func setUserID(_ uid: String?)
}

@MainActor
public final class FirebaseCrashlyticsBackend: CrashReportingBackend {
    public init() {}

    public var isAvailable: Bool {
        FirebaseApp.app() != nil
    }

    public var isCollectionEnabled: Bool {
        get {
            guard isAvailable else { return false }
            return Crashlytics.crashlytics().isCrashlyticsCollectionEnabled()
        }
        set {
            guard isAvailable else { return }
            Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(newValue)
        }
    }

    public func logBreadcrumb(_ message: String) {
        guard isAvailable else { return }
        Crashlytics.crashlytics().log(message)
    }

    public func recordNonFatal(domain: String, code: Int, message: String, userInfo: [String: String]) {
        guard isAvailable else { return }
        var info: [String: Any] = [NSLocalizedDescriptionKey: message]
        for (k, v) in userInfo {
            info[k] = v
        }
        let error = NSError(domain: domain, code: code, userInfo: info)
        Crashlytics.crashlytics().record(error: error)
    }

    public func setCustomValue(_ value: String, forKey key: String) {
        guard isAvailable else { return }
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }

    public func setUserID(_ uid: String?) {
        guard isAvailable else { return }
        Crashlytics.crashlytics().setUserID(uid ?? "")
    }
}

public struct MetricKitSummary: Equatable, Sendable {
    public let crashCount: Int
    public let hangCount: Int
    public let cpuExceptionCount: Int
    public let diskWriteExceptionCount: Int

    public init(
        crashCount: Int = 0,
        hangCount: Int = 0,
        cpuExceptionCount: Int = 0,
        diskWriteExceptionCount: Int = 0
    ) {
        self.crashCount = crashCount
        self.hangCount = hangCount
        self.cpuExceptionCount = cpuExceptionCount
        self.diskWriteExceptionCount = diskWriteExceptionCount
    }

    public var hasAnyIssues: Bool {
        crashCount > 0 || hangCount > 0 || cpuExceptionCount > 0 || diskWriteExceptionCount > 0
    }

    public var summaryMessage: String {
        "MetricKit diagnostics: crashes=\(crashCount), hangs=\(hangCount), cpuExceptions=\(cpuExceptionCount), diskWriteExceptions=\(diskWriteExceptionCount)"
    }
}

private final class MetricKitSubscriber: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    private let onDiagnostics: @MainActor @Sendable (MetricKitSummary) -> Void
    private let isStarted = OSAllocatedUnfairLock<Bool>(initialState: false)

    init(onDiagnostics: @escaping @MainActor @Sendable (MetricKitSummary) -> Void) {
        self.onDiagnostics = onDiagnostics
        super.init()
    }

    deinit {
        stop()
    }

    func start() {
        let shouldAdd = isStarted.withLock { started -> Bool in
            guard !started else { return false }
            started = true
            return true
        }
        if shouldAdd {
            MXMetricManager.shared.add(self)
        }
    }

    func stop() {
        let shouldRemove = isStarted.withLock { started -> Bool in
            guard started else { return false }
            started = false
            return true
        }
        if shouldRemove {
            MXMetricManager.shared.remove(self)
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard !payloads.isEmpty else { return }
        var crashes = 0
        var hangs = 0
        var cpuExceptions = 0
        var diskWrites = 0

        for payload in payloads {
            crashes += payload.crashDiagnostics?.count ?? 0
            hangs += payload.hangDiagnostics?.count ?? 0
            cpuExceptions += payload.cpuExceptionDiagnostics?.count ?? 0
            diskWrites += payload.diskWriteExceptionDiagnostics?.count ?? 0
        }

        let summary = MetricKitSummary(
            crashCount: crashes,
            hangCount: hangs,
            cpuExceptionCount: cpuExceptions,
            diskWriteExceptionCount: diskWrites
        )
        guard summary.hasAnyIssues else { return }

        Task { @MainActor in
            onDiagnostics(summary)
        }
    }
}

@MainActor
@Observable
public final class CrashReportingService {
    public private(set) var isEnabled: Bool
    public private(set) var isFirebaseCrashlyticsActive: Bool
    public private(set) var metricKitDiagnosticsReceivedCount: Int = 0

    private let persistence: LocalPersistence
    private let diagnostics: DiagnosticsLog
    private let backend: any CrashReportingBackend
    private let dedupCooldown: TimeInterval
    private let nowProvider: () -> Date
    nonisolated(unsafe) private var metricKitSubscriber: MetricKitSubscriber?
    private var lastNonFatalAtByKey: [String: Date] = [:]

    deinit {
        metricKitSubscriber?.stop()
    }

    public init(
        persistence: LocalPersistence,
        diagnostics: DiagnosticsLog,
        backend: (any CrashReportingBackend)? = nil,
        dedupCooldown: TimeInterval = 300,
        enableMetricKit: Bool = true,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.persistence = persistence
        self.diagnostics = diagnostics
        let resolvedBackend = backend ?? FirebaseCrashlyticsBackend()
        self.backend = resolvedBackend
        self.dedupCooldown = dedupCooldown
        self.nowProvider = nowProvider

        let enabled = persistence.loadCrashReportingEnabled()
        self.isEnabled = enabled
        self.isFirebaseCrashlyticsActive = resolvedBackend.isAvailable && enabled
        resolvedBackend.isCollectionEnabled = enabled

        if enableMetricKit {
            let subscriber = MetricKitSubscriber { [weak self] summary in
                self?.handleMetricKitSummary(summary)
            }
            subscriber.start()
            self.metricKitSubscriber = subscriber
        }
    }

    public func configureIfFirebaseReady() {
        backend.isCollectionEnabled = isEnabled
        isFirebaseCrashlyticsActive = backend.isAvailable && isEnabled
    }

    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        persistence.saveCrashReportingEnabled(enabled)
        backend.isCollectionEnabled = enabled
        isFirebaseCrashlyticsActive = backend.isAvailable && enabled
    }

    public func setUserID(_ uid: String?) {
        guard isEnabled else { return }
        backend.setUserID(uid)
    }

    public func updateContext(
        syncStatus: CloudSyncStatus,
        workoutCount: Int,
        hasPendingSync: Bool,
        languageCode: String
    ) {
        guard isEnabled else { return }
        backend.setCustomValue(Self.syncStatusLabel(syncStatus), forKey: "sync_status")
        backend.setCustomValue("\(workoutCount)", forKey: "workout_count")
        backend.setCustomValue(hasPendingSync ? "true" : "false", forKey: "has_pending_sync")
        backend.setCustomValue(languageCode, forKey: "app_language")
    }

    public func handleDiagnosticEntry(_ entry: DiagnosticEntry) {
        guard isEnabled else { return }
        backend.logBreadcrumb("[\(entry.source)] \(entry.message)")

        guard Self.shouldRecordNonFatal(source: entry.source) else { return }
        let dedupKey = "\(entry.source)|\(entry.message)"
        let now = nowProvider()
        if let last = lastNonFatalAtByKey[dedupKey] {
            let elapsed = now.timeIntervalSince(last)
            if elapsed >= 0 && elapsed < dedupCooldown {
                return
            }
        }
        if lastNonFatalAtByKey.count >= 100 && lastNonFatalAtByKey[dedupKey] == nil {
            lastNonFatalAtByKey = lastNonFatalAtByKey.filter { _, ts in
                let age = now.timeIntervalSince(ts)
                return age >= 0 && age < dedupCooldown
            }
            if lastNonFatalAtByKey.count >= 100 {
                lastNonFatalAtByKey.removeAll()
            }
        }
        lastNonFatalAtByKey[dedupKey] = now

        backend.recordNonFatal(
            domain: "FitTrack.\(entry.source)",
            code: Self.errorCode(for: entry.source),
            message: entry.message,
            userInfo: ["source": entry.source]
        )
    }

    public func handleMetricKitSummary(_ summary: MetricKitSummary) {
        metricKitDiagnosticsReceivedCount += 1
        diagnostics.record(source: "metrickit.diagnostic", message: summary.summaryMessage)

        guard isEnabled else { return }
        if summary.crashCount > 0 || summary.hangCount > 0 {
            backend.recordNonFatal(
                domain: "FitTrack.MetricKit",
                code: summary.crashCount > 0 ? 5001 : 5002,
                message: summary.summaryMessage,
                userInfo: [
                    "crashes": "\(summary.crashCount)",
                    "hangs": "\(summary.hangCount)",
                    "cpuExceptions": "\(summary.cpuExceptionCount)",
                    "diskWriteExceptions": "\(summary.diskWriteExceptionCount)",
                ]
            )
        }
    }

    public func sendTestNonFatalReport() {
        let message = "Manual non-fatal diagnostics verification event"
        diagnostics.record(source: "crashlytics.test", message: message)
        guard isEnabled else { return }
        backend.logBreadcrumb("[crashlytics.test] \(message)")
        backend.recordNonFatal(
            domain: "FitTrack.TestNonFatal",
            code: 9001,
            message: message,
            userInfo: ["trigger": "diagnostics_sheet"]
        )
    }

    public func statusText(locale: Locale = AppLocalization.currentLocale) -> String {
        guard isEnabled else {
            return L10n.string("Disabled", locale: locale)
        }
        if isFirebaseCrashlyticsActive {
            return L10n.string("Crashlytics + MetricKit", locale: locale)
        }
        return L10n.string("MetricKit Only", locale: locale)
    }

    // MARK: - Helpers

    private static func shouldRecordNonFatal(source: String) -> Bool {
        if source == "persistence.error"
            || source == "firestore.push"
            || source == "firestore.push.pedometer"
            || source == "firestore.payload_limit" {
            return true
        }
        return source.hasPrefix("firestore.listener.")
    }

    private static func errorCode(for source: String) -> Int {
        switch source {
        case "persistence.error":
            return 1001
        case "firestore.push":
            return 2001
        case "firestore.push.pedometer":
            return 2002
        case "firestore.payload_limit":
            return 2003
        default:
            return source.hasPrefix("firestore.listener.") ? 2004 : 1000
        }
    }

    private static func syncStatusLabel(_ status: CloudSyncStatus) -> String {
        switch status {
        case .disabled: return "disabled"
        case .signedOut: return "signed_out"
        case .synced: return "synced"
        case .syncing: return "syncing"
        case .pendingOffline: return "pending_offline"
        case .error: return "error"
        }
    }
}
