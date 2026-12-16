import Foundation

public enum PersistenceEventSeverity: String, Codable, Equatable, Sendable {
    case warning
    case error
    case recovered
}

public struct PersistenceEvent: Equatable, Sendable {
    public let timestamp: Date
    public let severity: PersistenceEventSeverity
    public let key: String
    public let operation: String
    public let message: String

    public init(
        timestamp: Date = Date(),
        severity: PersistenceEventSeverity,
        key: String,
        operation: String,
        message: String
    ) {
        self.timestamp = timestamp
        self.severity = severity
        self.key = key
        self.operation = operation
        self.message = message
    }

    public var diagnosticSource: String {
        "persistence.\(severity.rawValue)"
    }

    public var diagnosticMessage: String {
        "[\(key):\(operation)] \(message)"
    }
}

public enum PersistenceLoadOutcome<Value> {
    case loaded(Value)
    case missing
    case recoveredFromBackup(Value, quarantinedPath: String?)
    case corruptedUnrecoverable(quarantinedPath: String?, reason: String)

    public var value: Value? {
        switch self {
        case .loaded(let v), .recoveredFromBackup(let v, _):
            return v
        case .missing, .corruptedUnrecoverable:
            return nil
        }
    }
}

extension PersistenceLoadOutcome: Equatable where Value: Equatable {}
extension PersistenceLoadOutcome: Sendable where Value: Sendable {}

public enum PersistenceRecoveryNotice: Identifiable, Equatable, Sendable {
    case recoveredFromBackup(workoutCount: Int)
    case corruptedUnrecoverable(quarantinedFileName: String?)

    public var id: String {
        switch self {
        case .recoveredFromBackup(let workoutCount):
            return "recovered-\(workoutCount)"
        case .corruptedUnrecoverable(let fileName):
            return "corrupted-\(fileName ?? "unknown")"
        }
    }

    public var title: String {
        switch self {
        case .recoveredFromBackup:
            return L10n.string("Data Restored from Backup")
        case .corruptedUnrecoverable:
            return L10n.string("Local Data File Corrupted")
        }
    }

    public var message: String {
        switch self {
        case .recoveredFromBackup(let workoutCount):
            if workoutCount > 0 {
                return L10n.format(
                    "FitTrack detected a corrupted local data file and automatically restored your %lld workouts from the safety backup.",
                    workoutCount
                )
            }
            return L10n.string("FitTrack detected a corrupted local data file and automatically restored your data from the safety backup.")
        case .corruptedUnrecoverable:
            return L10n.string("FitTrack could not read your local workout file. The original file was safely quarantined (not deleted). Sign in to Cloud Sync or import a JSON backup in Settings to restore your history.")
        }
    }
}

public struct LocalStorageHealthSummary: Equatable, Sendable {
    public let primaryAppDataBytes: Int?
    public let hasAppDataBackup: Bool
    public let appDataBackupModifiedAt: Date?
    public let quarantinedFileCount: Int

    public init(
        primaryAppDataBytes: Int?,
        hasAppDataBackup: Bool,
        appDataBackupModifiedAt: Date?,
        quarantinedFileCount: Int
    ) {
        self.primaryAppDataBytes = primaryAppDataBytes
        self.hasAppDataBackup = hasAppDataBackup
        self.appDataBackupModifiedAt = appDataBackupModifiedAt
        self.quarantinedFileCount = quarantinedFileCount
    }

    public var cloudPayloadUsageRatio: Double {
        let bytes = max(0, primaryAppDataBytes ?? 0)
        return Double(bytes) / Double(SyncCoordinator.payloadMaxBytes)
    }

    public var isApproachingCloudLimit: Bool {
        (primaryAppDataBytes ?? 0) >= SyncCoordinator.payloadWarningBytes
    }

    public var exceedsCloudLimit: Bool {
        (primaryAppDataBytes ?? 0) >= SyncCoordinator.payloadMaxBytes
    }
}
