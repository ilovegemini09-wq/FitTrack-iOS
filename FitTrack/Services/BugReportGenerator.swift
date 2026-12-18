import CoreTransferable
import Foundation
import UniformTypeIdentifiers

public struct BugReportSnapshot: Sendable {
    public let generatedAt: Date
    public let appVersion: String
    public let buildNumber: String
    public let bundleID: String
    public let deviceModel: String
    public let osVersion: String
    public let appLanguage: String
    public let systemLocale: String
    public let currentSessionID: String
    public let supportID: String
    public let isFirebaseConfigured: Bool
    public let syncStatusLabel: String
    public let hasPendingSync: Bool
    public let crashReportingStatus: String
    public let storageHealth: LocalStorageHealthSummary
    public let workoutCount: Int
    public let exerciseCount: Int
    public let bodyweightCount: Int
    public let hasActiveDraft: Bool
    public let userNote: String?
    public let entries: [DiagnosticEntry]

    public init(
        generatedAt: Date = Date(),
        appVersion: String,
        buildNumber: String,
        bundleID: String,
        deviceModel: String = BugReportGenerator.deviceModelIdentifier(),
        osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
        appLanguage: String,
        systemLocale: String = Locale.current.identifier,
        currentSessionID: String,
        supportID: String,
        isFirebaseConfigured: Bool,
        syncStatusLabel: String,
        hasPendingSync: Bool,
        crashReportingStatus: String,
        storageHealth: LocalStorageHealthSummary,
        workoutCount: Int,
        exerciseCount: Int,
        bodyweightCount: Int,
        hasActiveDraft: Bool,
        userNote: String? = nil,
        entries: [DiagnosticEntry]
    ) {
        self.generatedAt = generatedAt
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.bundleID = bundleID
        self.deviceModel = deviceModel
        self.osVersion = osVersion
        self.appLanguage = appLanguage
        self.systemLocale = systemLocale
        self.currentSessionID = currentSessionID
        self.supportID = supportID
        self.isFirebaseConfigured = isFirebaseConfigured
        self.syncStatusLabel = syncStatusLabel
        self.hasPendingSync = hasPendingSync
        self.crashReportingStatus = crashReportingStatus
        self.storageHealth = storageHealth
        self.workoutCount = workoutCount
        self.exerciseCount = exerciseCount
        self.bodyweightCount = bodyweightCount
        self.hasActiveDraft = hasActiveDraft
        self.userNote = userNote
        self.entries = entries
    }
}

public enum BugReportGenerator: Sendable {
    public static func makeSupportID(uid: String?, sessionID: String) -> String {
        let cleanSession = sessionID.trimmingCharacters(in: .whitespacesAndNewlines)
        let sessionPrefix = cleanSession.isEmpty ? "0000" : String(cleanSession.prefix(4)).uppercased()
        if let uid, !uid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let uidPrefix = String(uid.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4)).uppercased()
            return "FT-\(sessionPrefix)-\(uidPrefix)"
        }
        return "FT-\(cleanSession.isEmpty ? "0000" : cleanSession.uppercased())"
    }

    public static func deviceModelIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "unknown" : identifier
    }

    public static func defaultFilename(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "fittrack-bug-report-\(formatter.string(from: date)).txt"
    }

    public static func renderMarkdown(
        from snapshot: BugReportSnapshot,
        maxErrors: Int = 50,
        maxTimeline: Int = 40
    ) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        var lines: [String] = []
        lines.append("# FitTrack Bug Report")
        lines.append("- **Generated:** \(iso.string(from: snapshot.generatedAt))")
        lines.append("- **Support ID:** `\(snapshot.supportID)`")
        lines.append("- **App:** v\(snapshot.appVersion) (build \(snapshot.buildNumber)) · `\(snapshot.bundleID)`")
        lines.append("- **Device:** `\(snapshot.deviceModel)` · \(snapshot.osVersion)")
        lines.append("- **Language / Locale:** `\(snapshot.appLanguage)` / `\(snapshot.systemLocale)`")
        lines.append("- **Session ID:** `\(snapshot.currentSessionID)`")
        lines.append("- **Cloud Sync:** \(snapshot.syncStatusLabel) (Firebase: \(snapshot.isFirebaseConfigured ? "yes" : "no"), pending: \(snapshot.hasPendingSync ? "yes" : "no"))")
        lines.append("- **Crash Reporting:** \(snapshot.crashReportingStatus)")

        let primaryBytes = snapshot.storageHealth.primaryAppDataBytes ?? 0
        let primaryKB = String(format: "%.1f KB", Double(primaryBytes) / 1024.0)
        let quotaPct = Int((snapshot.storageHealth.cloudPayloadUsageRatio * 100.0).rounded())
        lines.append("- **Storage:** \(primaryKB) / 1024 KB (\(quotaPct)%) · backup: \(snapshot.storageHealth.hasAppDataBackup ? "yes" : "no") · quarantined: \(snapshot.storageHealth.quarantinedFileCount)")
        lines.append("- **Data:** \(snapshot.workoutCount) workouts, \(snapshot.exerciseCount) exercises, \(snapshot.bodyweightCount) weigh-ins, activeDraft: \(snapshot.hasActiveDraft ? "yes" : "no")")

        if let note = snapshot.userNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            lines.append("")
            lines.append("## User Note")
            lines.append(note)
        }

        let issueEntries = snapshot.entries.filter { $0.severity == .error || $0.severity == .warning }
        lines.append("")
        lines.append("## Errors & Warnings (\(issueEntries.count))")
        if issueEntries.isEmpty {
            lines.append("- None recorded.")
        } else {
            for entry in issueEntries.prefix(maxErrors) {
                lines.append(formatEntryLine(entry, currentSessionID: snapshot.currentSessionID, iso: iso))
            }
        }

        lines.append("")
        lines.append("## Recent Timeline (\(min(snapshot.entries.count, maxTimeline)) of \(snapshot.entries.count))")
        if snapshot.entries.isEmpty {
            lines.append("- No diagnostic events recorded.")
        } else {
            for entry in snapshot.entries.prefix(maxTimeline) {
                lines.append(formatEntryLine(entry, currentSessionID: snapshot.currentSessionID, iso: iso))
            }
        }

        return DiagnosticSanitizer.sanitize(lines.joined(separator: "\n"))
    }

    public static func writeTemporaryReportFile(from snapshot: BugReportSnapshot) throws -> URL {
        let filename = defaultFilename(for: snapshot.generatedAt)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename, isDirectory: false)
        let text = renderMarkdown(from: snapshot)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func formatEntryLine(
        _ entry: DiagnosticEntry,
        currentSessionID: String,
        iso: ISO8601DateFormatter
    ) -> String {
        let sev = entry.severity.rawValue.uppercased()
        let sessionTag: String
        if entry.sessionID.isEmpty {
            sessionTag = ""
        } else if entry.sessionID != currentSessionID {
            sessionTag = " [prev:\(entry.sessionID)]"
        } else {
            sessionTag = " [\(entry.sessionID)]"
        }
        let locationTag = entry.locationLabel.map { " (\($0))" } ?? ""
        return "- [\(iso.string(from: entry.timestamp))] [\(sev)]\(sessionTag) [\(entry.source)]\(locationTag) \(entry.message)"
    }
}

public struct BugReportShareFile: Transferable, Sendable {
    public let filename: String
    public let content: String

    public init(filename: String, content: String) {
        self.filename = filename
        self.content = content
    }

    public init(snapshot: BugReportSnapshot) {
        self.filename = BugReportGenerator.defaultFilename(for: snapshot.generatedAt)
        self.content = BugReportGenerator.renderMarkdown(from: snapshot)
    }

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { item in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(item.filename, isDirectory: false)
            try item.content.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}
