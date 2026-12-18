import Foundation
import os

public enum StorageKeys {
    public static let appData = "kinetix_app_data_v1"
    public static let unitPreferences = "fittrack_unit_preferences"
    public static let theme = "kinetix_theme_v1"
    public static let uiSoundEnabled = "fittrack_ui_sound_enabled"
    public static let routines = "fittrack_routines_v1"
    public static let activeDraft = "active_workout_draft_v1"
    public static let userProfile = "fittrack_user_profile_v1"
    public static let homeBentoLayout = "fittrack_home_bento_layout_v1"
    public static let appLanguage = "fittrack_app_language_v1"
    public static let workoutMusicBarEnabled = "fittrack_workout_music_bar_enabled"
    public static let workoutMusicBarExpanded = "fittrack_workout_music_bar_expanded"
    public static let lastMusicAppShortcut = "fittrack_last_music_app_shortcut"
    public static let pedometerHistory = "fittrack_pedometer_history_v1"
    public static let deletedDefaultExerciseIDs = "fittrack_deleted_default_exercises_v1"
    public static let activeProgramState = "fittrack_active_program_state_v1"
    public static let programCoachState = "fittrack_program_coach_state_v1"
    public static let programExerciseOverrides = "fittrack_program_exercise_overrides_v1"
    public static let injuryProfile = "fittrack_injury_profile_v1"
    public static let onboardingCompleted = "fittrack_onboarding_completed_v1"
    public static let onboardingSurvey = "fittrack_onboarding_survey_v1"
    public static let syncState = "fittrack_sync_state_v1"
    public static let crashReportingEnabled = "fittrack_crash_reporting_enabled"
    public static let diagnosticsLog = "fittrack_diagnostics_log_v1"
}

public struct PersistedSyncState: Codable, Equatable, Sendable {
    public var accountUID: String?
    public var baseAppData: AppData?
    public var hasPendingAppDataSync: Bool
    public var hasPendingUnitPrefsSync: Bool
    public var hasPendingPedometerSync: Bool
    public var lastLocalAppDataMutationMs: Int64
    public var lastKnownRemoteAppDataUpdatedAtMs: Int64?
    public var lastSuccessfulSyncDate: Date?

    public init(
        accountUID: String? = nil,
        baseAppData: AppData? = nil,
        hasPendingAppDataSync: Bool = false,
        hasPendingUnitPrefsSync: Bool = false,
        hasPendingPedometerSync: Bool = false,
        lastLocalAppDataMutationMs: Int64 = 0,
        lastKnownRemoteAppDataUpdatedAtMs: Int64? = nil,
        lastSuccessfulSyncDate: Date? = nil
    ) {
        self.accountUID = accountUID
        self.baseAppData = baseAppData
        self.hasPendingAppDataSync = hasPendingAppDataSync
        self.hasPendingUnitPrefsSync = hasPendingUnitPrefsSync
        self.hasPendingPedometerSync = hasPendingPedometerSync
        self.lastLocalAppDataMutationMs = lastLocalAppDataMutationMs
        self.lastKnownRemoteAppDataUpdatedAtMs = lastKnownRemoteAppDataUpdatedAtMs
        self.lastSuccessfulSyncDate = lastSuccessfulSyncDate
    }

    public static let empty = PersistedSyncState()
}

public final class LocalPersistence: Sendable {
    public static let maxQuarantinedFiles = 10

    private struct EventState: Sendable {
        var buffered: [PersistenceEvent] = []
        var handler: (@Sendable (PersistenceEvent) -> Void)?
    }

    private let baseDirectory: URL
    private let userDefaultsSuiteName: String?
    private let eventState = OSAllocatedUnfairLock(initialState: EventState())

    private var userDefaults: UserDefaults {
        userDefaultsSuiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public init(
        fileManager: FileManager = .default,
        baseDirectory: URL? = nil,
        userDefaultsSuiteName: String? = nil
    ) {
        self.userDefaultsSuiteName = userDefaultsSuiteName
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.baseDirectory = appSupport.appendingPathComponent("FitTrack", isDirectory: true)
        }
    }

    // MARK: - Event Logging Bridge

    public func drainBufferedEvents() -> [PersistenceEvent] {
        eventState.withLock { state in
            let drained = state.buffered
            state.buffered.removeAll()
            return drained
        }
    }

    public func attachEventHandler(_ handler: @escaping @Sendable (PersistenceEvent) -> Void) {
        let pending = eventState.withLock { state -> [PersistenceEvent] in
            state.handler = handler
            let drained = state.buffered
            state.buffered.removeAll()
            return drained
        }
        for event in pending {
            handler(event)
        }
    }

    private func recordEvent(
        severity: PersistenceEventSeverity,
        key: String,
        operation: String,
        message: String
    ) {
        let event = PersistenceEvent(
            timestamp: Date(),
            severity: severity,
            key: key,
            operation: operation,
            message: message
        )
        let activeHandler = eventState.withLock { state -> (@Sendable (PersistenceEvent) -> Void)? in
            if let handler = state.handler {
                return handler
            }
            state.buffered.append(event)
            if state.buffered.count > 50 {
                state.buffered.removeFirst(state.buffered.count - 50)
            }
            return nil
        }
        activeHandler?(event)
    }

    // MARK: - File, Backup & Quarantine Helpers

    private func fileURL(for key: String) -> URL {
        baseDirectory.appendingPathComponent("\(key).json", isDirectory: false)
    }

    public var diagnosticsLogURL: URL {
        fileURL(for: StorageKeys.diagnosticsLog)
    }

    private func backupURL(for key: String) -> URL {
        baseDirectory.appendingPathComponent("\(key).bak.json", isDirectory: false)
    }

    private var quarantineDirectoryURL: URL {
        baseDirectory.appendingPathComponent("Quarantine", isDirectory: true)
    }

    @discardableResult
    private func ensureDirectory(at url: URL, key: String) -> Bool {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDir) {
            if isDir.boolValue {
                return true
            }
            recordEvent(
                severity: .error,
                key: key,
                operation: "mkdir",
                message: "Expected directory at \(url.lastPathComponent) but found a file."
            )
            return false
        }
        do {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            return true
        } catch {
            recordEvent(
                severity: .error,
                key: key,
                operation: "mkdir",
                message: "Failed to create storage directory: \(error.localizedDescription)"
            )
            return false
        }
    }

    private func quarantineFile(at sourceURL: URL, key: String) -> String? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourceURL.path) else { return nil }
        guard ensureDirectory(at: quarantineDirectoryURL, key: key) else { return nil }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate, .withTime]
        let slug = formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let shortID = String(UUID().uuidString.prefix(6))
        let destName = "\(key)-\(slug)-\(shortID).corrupt.json"
        let destURL = quarantineDirectoryURL.appendingPathComponent(destName, isDirectory: false)

        do {
            try fm.moveItem(at: sourceURL, to: destURL)
        } catch {
            do {
                let bytes = try Data(contentsOf: sourceURL)
                try bytes.write(to: destURL, options: .atomic)
                try fm.removeItem(at: sourceURL)
            } catch {
                recordEvent(
                    severity: .error,
                    key: key,
                    operation: "quarantine",
                    message: "Failed to quarantine corrupt file: \(error.localizedDescription)"
                )
                return nil
            }
        }

        recordEvent(
            severity: .warning,
            key: key,
            operation: "quarantine",
            message: "Quarantined unreadable file to \(destName)."
        )
        pruneQuarantineDirectory(maxFiles: Self.maxQuarantinedFiles)
        return destURL.path
    }

    private func pruneQuarantineDirectory(maxFiles: Int) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: quarantineDirectoryURL.path) else { return }
        do {
            let urls = try fm.contentsOfDirectory(
                at: quarantineDirectoryURL,
                includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey],
                options: [.skipsHiddenFiles]
            )
            guard urls.count > maxFiles else { return }
            let sorted = urls.sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if lDate != rDate {
                    return lDate > rDate
                }
                return lhs.lastPathComponent > rhs.lastPathComponent
            }
            for stale in sorted.dropFirst(maxFiles) {
                do {
                    try fm.removeItem(at: stale)
                } catch {
                    recordEvent(
                        severity: .warning,
                        key: "quarantine",
                        operation: "prune",
                        message: "Failed to prune old quarantined file \(stale.lastPathComponent): \(error.localizedDescription)"
                    )
                }
            }
        } catch {
            recordEvent(
                severity: .warning,
                key: "quarantine",
                operation: "prune",
                message: "Failed to list quarantine directory: \(error.localizedDescription)"
            )
        }
    }

    @discardableResult
    private func writeAtomically(_ data: Data, forKey key: String) -> Bool {
        guard ensureDirectory(at: baseDirectory, key: key) else { return false }
        do {
            try data.write(to: fileURL(for: key), options: .atomic)
            return true
        } catch {
            recordEvent(
                severity: .error,
                key: key,
                operation: "write",
                message: "Failed to write file: \(error.localizedDescription)"
            )
            return false
        }
    }

    @discardableResult
    private func writeAtomicallyWithBackup(
        _ data: Data,
        forKey key: String,
        validateExisting: ((Data) -> Bool)? = nil
    ) -> Bool {
        guard ensureDirectory(at: baseDirectory, key: key) else { return false }
        let primary = fileURL(for: key)
        let backup = backupURL(for: key)
        let fm = FileManager.default

        if fm.fileExists(atPath: primary.path) {
            do {
                let existing = try Data(contentsOf: primary)
                if !existing.isEmpty && (validateExisting?(existing) ?? true) {
                    try existing.write(to: backup, options: .atomic)
                }
            } catch {
                recordEvent(
                    severity: .warning,
                    key: key,
                    operation: "backup",
                    message: "Could not rotate previous snapshot to backup: \(error.localizedDescription)"
                )
            }
        }

        do {
            try data.write(to: primary, options: .atomic)
            return true
        } catch {
            recordEvent(
                severity: .error,
                key: key,
                operation: "write",
                message: "Failed to write file: \(error.localizedDescription)"
            )
            return false
        }
    }

    private func removeFile(at url: URL, key: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        do {
            try fm.removeItem(at: url)
        } catch {
            recordEvent(
                severity: .error,
                key: key,
                operation: "delete",
                message: "Failed to remove \(url.lastPathComponent): \(error.localizedDescription)"
            )
        }
    }

    private func removeFileAndBackup(forKey key: String) {
        removeFile(at: fileURL(for: key), key: key)
        removeFile(at: backupURL(for: key), key: key)
    }

    private func readAndDecodeWithBackup<T>(
        forKey key: String,
        decode: (Data) throws -> T
    ) -> PersistenceLoadOutcome<T> {
        let fm = FileManager.default
        let primary = fileURL(for: key)
        let backup = backupURL(for: key)
        let primaryExists = fm.fileExists(atPath: primary.path)
        let backupExists = fm.fileExists(atPath: backup.path)

        guard primaryExists || backupExists else {
            return .missing
        }

        var lastQuarantined: String?
        var lastReason = ""

        if primaryExists {
            do {
                let data = try Data(contentsOf: primary)
                let decoded = try decode(data)
                return .loaded(decoded)
            } catch {
                lastReason = error.localizedDescription
                recordEvent(
                    severity: .error,
                    key: key,
                    operation: "read",
                    message: "Primary file unreadable or corrupt: \(error.localizedDescription)"
                )
                lastQuarantined = quarantineFile(at: primary, key: key)
            }
        }

        if backupExists {
            do {
                let backupData = try Data(contentsOf: backup)
                let decoded = try decode(backupData)
                let restored = writeAtomically(backupData, forKey: key)
                recordEvent(
                    severity: .recovered,
                    key: key,
                    operation: "recover",
                    message: restored
                        ? "Restored primary file from safety backup."
                        : "Decoded from safety backup; primary restore write failed."
                )
                return .recoveredFromBackup(decoded, quarantinedPath: lastQuarantined)
            } catch {
                lastReason = error.localizedDescription
                recordEvent(
                    severity: .error,
                    key: key,
                    operation: "recover",
                    message: "Safety backup is also unreadable: \(error.localizedDescription)"
                )
                let backupQuarantined = quarantineFile(at: backup, key: "\(key).bak")
                return .corruptedUnrecoverable(
                    quarantinedPath: lastQuarantined ?? backupQuarantined,
                    reason: lastReason
                )
            }
        }

        return .corruptedUnrecoverable(quarantinedPath: lastQuarantined, reason: lastReason)
    }

    private func readAndDecode<T>(
        forKey key: String,
        decode: (Data) throws -> T
    ) -> T? {
        let fm = FileManager.default
        let url = fileURL(for: key)
        guard fm.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return try decode(data)
        } catch {
            recordEvent(
                severity: .error,
                key: key,
                operation: "read",
                message: "File unreadable or corrupt: \(error.localizedDescription)"
            )
            _ = quarantineFile(at: url, key: key)
            return nil
        }
    }

    private static func makeStorageError(_ message: String) -> NSError {
        NSError(domain: "FitTrackPersistence", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    // MARK: - Storage Health & Maintenance

    public func clearBackup(forKey key: String) {
        removeFile(at: backupURL(for: key), key: key)
    }

    public func storageHealthSummary() -> LocalStorageHealthSummary {
        let fm = FileManager.default
        let primary = fileURL(for: StorageKeys.appData)
        let backup = backupURL(for: StorageKeys.appData)

        var primaryBytes: Int?
        if fm.fileExists(atPath: primary.path) {
            do {
                let attrs = try fm.attributesOfItem(atPath: primary.path)
                if let size = attrs[.size] as? NSNumber {
                    primaryBytes = size.intValue
                }
            } catch {
                recordEvent(
                    severity: .warning,
                    key: StorageKeys.appData,
                    operation: "stat",
                    message: "Could not inspect primary file size: \(error.localizedDescription)"
                )
            }
        }

        let hasBackup = fm.fileExists(atPath: backup.path)
        var backupModifiedAt: Date?
        if hasBackup {
            do {
                let attrs = try fm.attributesOfItem(atPath: backup.path)
                backupModifiedAt = attrs[.modificationDate] as? Date
            } catch {
                recordEvent(
                    severity: .warning,
                    key: StorageKeys.appData,
                    operation: "stat",
                    message: "Could not inspect backup timestamp: \(error.localizedDescription)"
                )
            }
        }

        var quarantinedCount = 0
        if fm.fileExists(atPath: quarantineDirectoryURL.path) {
            do {
                let files = try fm.contentsOfDirectory(
                    at: quarantineDirectoryURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
                quarantinedCount = files.count
            } catch {
                recordEvent(
                    severity: .warning,
                    key: "quarantine",
                    operation: "list",
                    message: "Could not inspect quarantine directory: \(error.localizedDescription)"
                )
            }
        }

        return LocalStorageHealthSummary(
            primaryAppDataBytes: primaryBytes,
            hasAppDataBackup: hasBackup,
            appDataBackupModifiedAt: backupModifiedAt,
            quarantinedFileCount: quarantinedCount
        )
    }

    @discardableResult
    public func clearQuarantine() -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: quarantineDirectoryURL.path) else { return 0 }
        var removed = 0
        do {
            let files = try fm.contentsOfDirectory(
                at: quarantineDirectoryURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            for file in files {
                do {
                    try fm.removeItem(at: file)
                    removed += 1
                } catch {
                    recordEvent(
                        severity: .error,
                        key: "quarantine",
                        operation: "delete",
                        message: "Failed to delete quarantined file \(file.lastPathComponent): \(error.localizedDescription)"
                    )
                }
            }
        } catch {
            recordEvent(
                severity: .error,
                key: "quarantine",
                operation: "list",
                message: "Failed to list quarantine directory: \(error.localizedDescription)"
            )
        }
        return removed
    }

    // MARK: - AppData (Backed Up)

    public func loadAppDataWithRecovery() -> PersistenceLoadOutcome<AppData> {
        readAndDecodeWithBackup(forKey: StorageKeys.appData) { data in
            guard let raw = String(data: data, encoding: .utf8) else {
                throw Self.makeStorageError("AppData file is not valid UTF-8.")
            }
            switch AppDataValidator.validateAndParse(raw) {
            case .success(let parsed):
                return parsed
            case .failure(let err):
                throw err
            }
        }
    }

    public func loadAppData() -> AppData? {
        loadAppDataWithRecovery().value
    }

    public func saveAppData(_ data: AppData) {
        do {
            let json = try AppDataValidator.serializeCompactJSON(data)
            guard let bytes = json.data(using: .utf8) else {
                recordEvent(
                    severity: .error,
                    key: StorageKeys.appData,
                    operation: "encode",
                    message: "Failed to convert AppData JSON to UTF-8."
                )
                return
            }
            writeAtomicallyWithBackup(bytes, forKey: StorageKeys.appData) { existingData in
                guard let raw = String(data: existingData, encoding: .utf8) else { return false }
                if case .success = AppDataValidator.validateAndParse(raw) {
                    return true
                }
                return false
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.appData,
                operation: "encode",
                message: "Failed to encode AppData: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Active Workout Draft (Backed Up)

    public func loadActiveDraft() -> ActiveWorkoutDraft? {
        readAndDecodeWithBackup(forKey: StorageKeys.activeDraft) { data in
            try JSONDecoder().decode(ActiveWorkoutDraft.self, from: data)
        }.value
    }

    public func saveActiveDraft(_ draft: ActiveWorkoutDraft?) {
        guard let draft else {
            removeFileAndBackup(forKey: StorageKeys.activeDraft)
            return
        }
        do {
            let data = try JSONEncoder().encode(draft)
            writeAtomicallyWithBackup(data, forKey: StorageKeys.activeDraft) { existing in
                do {
                    _ = try JSONDecoder().decode(ActiveWorkoutDraft.self, from: existing)
                    return true
                } catch {
                    return false
                }
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.activeDraft,
                operation: "encode",
                message: "Failed to encode ActiveWorkoutDraft: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Routines (Backed Up)

    public func loadRoutines() -> [RoutineTemplate] {
        let outcome = readAndDecodeWithBackup(forKey: StorageKeys.routines) { data in
            let decoded = try JSONDecoder().decode([RoutineTemplate].self, from: data)
            if decoded.isEmpty {
                throw Self.makeStorageError("Routines array is empty.")
            }
            return decoded
        }
        return outcome.value ?? RoutineTemplate.defaults
    }

    public func saveRoutines(_ routines: [RoutineTemplate]) {
        do {
            let data = try JSONEncoder().encode(routines)
            writeAtomicallyWithBackup(data, forKey: StorageKeys.routines) { existing in
                do {
                    let decoded = try JSONDecoder().decode([RoutineTemplate].self, from: existing)
                    return !decoded.isEmpty
                } catch {
                    return false
                }
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.routines,
                operation: "encode",
                message: "Failed to encode routines: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Deleted Default Exercises & Active Program State

    public func loadDeletedDefaultExerciseIDs() -> Set<String> {
        let decoded = readAndDecode(forKey: StorageKeys.deletedDefaultExerciseIDs) { data in
            try JSONDecoder().decode([String].self, from: data)
        }
        return decoded.map(Set.init) ?? []
    }

    public func saveDeletedDefaultExerciseIDs(_ ids: Set<String>) {
        if ids.isEmpty {
            removeFile(at: fileURL(for: StorageKeys.deletedDefaultExerciseIDs), key: StorageKeys.deletedDefaultExerciseIDs)
            return
        }
        do {
            let data = try JSONEncoder().encode(Array(ids).sorted())
            writeAtomically(data, forKey: StorageKeys.deletedDefaultExerciseIDs)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.deletedDefaultExerciseIDs,
                operation: "encode",
                message: "Failed to encode deleted default exercise IDs: \(error.localizedDescription)"
            )
        }
    }

    public func loadActiveProgramState() -> ActiveProgramState? {
        readAndDecode(forKey: StorageKeys.activeProgramState) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(ActiveProgramState.self, from: data)
        }
    }

    public func saveActiveProgramState(_ state: ActiveProgramState?) {
        guard let state else {
            removeFile(at: fileURL(for: StorageKeys.activeProgramState), key: StorageKeys.activeProgramState)
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            writeAtomically(data, forKey: StorageKeys.activeProgramState)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.activeProgramState,
                operation: "encode",
                message: "Failed to encode active program state: \(error.localizedDescription)"
            )
        }
    }

    public func loadProgramCoachState() -> ProgramCoachState {
        let decoded = readAndDecode(forKey: StorageKeys.programCoachState) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(ProgramCoachState.self, from: data)
        }
        return decoded ?? .empty
    }

    public func saveProgramCoachState(_ state: ProgramCoachState) {
        if state.isEmpty {
            removeFile(at: fileURL(for: StorageKeys.programCoachState), key: StorageKeys.programCoachState)
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            writeAtomically(data, forKey: StorageKeys.programCoachState)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.programCoachState,
                operation: "encode",
                message: "Failed to encode program coach state: \(error.localizedDescription)"
            )
        }
    }

    public func loadProgramExerciseOverrides() -> [String: [String: String]] {
        let decoded = readAndDecode(forKey: StorageKeys.programExerciseOverrides) { data in
            try JSONDecoder().decode([String: [String: String]].self, from: data)
        }
        return decoded ?? [:]
    }

    public func saveProgramExerciseOverrides(_ overrides: [String: [String: String]]) {
        if overrides.isEmpty {
            removeFile(at: fileURL(for: StorageKeys.programExerciseOverrides), key: StorageKeys.programExerciseOverrides)
            return
        }
        do {
            let data = try JSONEncoder().encode(overrides)
            writeAtomically(data, forKey: StorageKeys.programExerciseOverrides)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.programExerciseOverrides,
                operation: "encode",
                message: "Failed to encode program exercise overrides: \(error.localizedDescription)"
            )
        }
    }

    public func loadInjuryProfile() -> InjuryProfile {
        let decoded = readAndDecode(forKey: StorageKeys.injuryProfile) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(InjuryProfile.self, from: data)
        }
        return decoded ?? .none
    }

    public func saveInjuryProfile(_ profile: InjuryProfile) {
        if !profile.isActive {
            removeFile(at: fileURL(for: StorageKeys.injuryProfile), key: StorageKeys.injuryProfile)
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(profile)
            writeAtomically(data, forKey: StorageKeys.injuryProfile)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.injuryProfile,
                operation: "encode",
                message: "Failed to encode injury profile: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - UserProfile (Backed Up)

    public func loadUserProfile() -> UserProfile {
        let outcome = readAndDecodeWithBackup(forKey: StorageKeys.userProfile) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(UserProfile.self, from: data)
        }
        return outcome.value ?? .default
    }

    public func saveUserProfile(_ profile: UserProfile) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(profile)
            writeAtomicallyWithBackup(data, forKey: StorageKeys.userProfile) { existing in
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                do {
                    _ = try decoder.decode(UserProfile.self, from: existing)
                    return true
                } catch {
                    return false
                }
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.userProfile,
                operation: "encode",
                message: "Failed to encode user profile: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Onboarding State & Survey

    public func loadOnboardingCompleted() -> Bool {
        userDefaults.bool(forKey: StorageKeys.onboardingCompleted)
    }

    public func saveOnboardingCompleted(_ completed: Bool) {
        userDefaults.set(completed, forKey: StorageKeys.onboardingCompleted)
    }

    public func loadOnboardingSurvey() -> OnboardingSurveyInput? {
        readAndDecode(forKey: StorageKeys.onboardingSurvey) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(OnboardingSurveyInput.self, from: data)
        }
    }

    public func saveOnboardingSurvey(_ survey: OnboardingSurveyInput?) {
        guard let survey else {
            removeFile(at: fileURL(for: StorageKeys.onboardingSurvey), key: StorageKeys.onboardingSurvey)
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(survey)
            writeAtomically(data, forKey: StorageKeys.onboardingSurvey)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.onboardingSurvey,
                operation: "encode",
                message: "Failed to encode onboarding survey: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - UserDefaults Preferences

    public func loadUnitPreferences() -> UnitPreferences {
        guard let raw = userDefaults.string(forKey: StorageKeys.unitPreferences),
              let data = raw.data(using: .utf8) else {
            return .default
        }
        do {
            return try JSONDecoder().decode(UnitPreferences.self, from: data)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.unitPreferences,
                operation: "decode",
                message: "Failed to decode unit preferences: \(error.localizedDescription)"
            )
            return .default
        }
    }

    public func saveUnitPreferences(_ prefs: UnitPreferences) {
        do {
            let data = try JSONEncoder().encode(prefs)
            guard let raw = String(data: data, encoding: .utf8) else {
                recordEvent(
                    severity: .error,
                    key: StorageKeys.unitPreferences,
                    operation: "encode",
                    message: "Failed to convert unit preferences JSON to UTF-8."
                )
                return
            }
            userDefaults.set(raw, forKey: StorageKeys.unitPreferences)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.unitPreferences,
                operation: "encode",
                message: "Failed to encode unit preferences: \(error.localizedDescription)"
            )
        }
    }

    public func loadAppearance() -> AppAppearance {
        guard let raw = userDefaults.string(forKey: StorageKeys.theme),
              let appearance = AppAppearance(rawValue: raw) else {
            return .system
        }
        return appearance
    }

    public func saveAppearance(_ appearance: AppAppearance) {
        userDefaults.set(appearance.rawValue, forKey: StorageKeys.theme)
    }

    public func loadAppLanguage() -> AppLanguage {
        guard let raw = userDefaults.string(forKey: StorageKeys.appLanguage),
              let language = AppLanguage(rawValue: raw) else {
            return .system
        }
        return language
    }

    public func saveAppLanguage(_ language: AppLanguage) {
        userDefaults.set(language.rawValue, forKey: StorageKeys.appLanguage)
    }

    public func loadUISoundEnabled() -> Bool {
        if userDefaults.object(forKey: StorageKeys.uiSoundEnabled) == nil {
            return true
        }
        return userDefaults.bool(forKey: StorageKeys.uiSoundEnabled)
    }

    public func saveUISoundEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: StorageKeys.uiSoundEnabled)
    }

    public func loadCrashReportingEnabled() -> Bool {
        if userDefaults.object(forKey: StorageKeys.crashReportingEnabled) == nil {
            return true
        }
        return userDefaults.bool(forKey: StorageKeys.crashReportingEnabled)
    }

    public func saveCrashReportingEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: StorageKeys.crashReportingEnabled)
    }

    public func loadWorkoutMusicBarEnabled() -> Bool {
        if userDefaults.object(forKey: StorageKeys.workoutMusicBarEnabled) == nil {
            return true
        }
        return userDefaults.bool(forKey: StorageKeys.workoutMusicBarEnabled)
    }

    public func saveWorkoutMusicBarEnabled(_ enabled: Bool) {
        userDefaults.set(enabled, forKey: StorageKeys.workoutMusicBarEnabled)
    }

    public func loadWorkoutMusicBarExpanded() -> Bool {
        userDefaults.bool(forKey: StorageKeys.workoutMusicBarExpanded)
    }

    public func saveWorkoutMusicBarExpanded(_ expanded: Bool) {
        userDefaults.set(expanded, forKey: StorageKeys.workoutMusicBarExpanded)
    }

    public func loadLastMusicAppShortcut() -> String? {
        userDefaults.string(forKey: StorageKeys.lastMusicAppShortcut)
    }

    public func saveLastMusicAppShortcut(_ rawValue: String?) {
        if let rawValue {
            userDefaults.set(rawValue, forKey: StorageKeys.lastMusicAppShortcut)
        } else {
            userDefaults.removeObject(forKey: StorageKeys.lastMusicAppShortcut)
        }
    }

    // MARK: - Home Bento Layout

    public func loadHomeBentoLayout() -> [HomeBentoItem] {
        guard let data = userDefaults.data(forKey: StorageKeys.homeBentoLayout) else {
            return HomeBentoItem.defaultLayout
        }
        do {
            let decoded = try JSONDecoder().decode([HomeBentoItem].self, from: data)
            return decoded.isEmpty ? HomeBentoItem.defaultLayout : decoded
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.homeBentoLayout,
                operation: "decode",
                message: "Failed to decode Home bento layout: \(error.localizedDescription)"
            )
            return HomeBentoItem.defaultLayout
        }
    }

    public func saveHomeBentoLayout(_ items: [HomeBentoItem]) {
        do {
            let data = try JSONEncoder().encode(items)
            userDefaults.set(data, forKey: StorageKeys.homeBentoLayout)
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.homeBentoLayout,
                operation: "encode",
                message: "Failed to encode Home bento layout: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Pedometer History (Backed Up)

    public func loadPedometerHistory() -> PedometerHistoryPayload {
        let outcome = readAndDecodeWithBackup(forKey: StorageKeys.pedometerHistory) { data in
            guard let raw = String(data: data, encoding: .utf8),
                  let parsed = PedometerHistoryPayload.parseJSON(raw) else {
                throw Self.makeStorageError("Pedometer history JSON is invalid.")
            }
            return parsed
        }
        return outcome.value ?? PedometerHistoryPayload()
    }

    public func savePedometerHistory(_ payload: PedometerHistoryPayload) {
        do {
            let json = try PedometerHistoryPayload.serializeCompactJSON(payload)
            guard let bytes = json.data(using: .utf8) else {
                recordEvent(
                    severity: .error,
                    key: StorageKeys.pedometerHistory,
                    operation: "encode",
                    message: "Failed to convert pedometer history JSON to UTF-8."
                )
                return
            }
            writeAtomicallyWithBackup(bytes, forKey: StorageKeys.pedometerHistory) { existing in
                guard let raw = String(data: existing, encoding: .utf8) else { return false }
                return PedometerHistoryPayload.parseJSON(raw) != nil
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.pedometerHistory,
                operation: "encode",
                message: "Failed to encode pedometer history: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Cloud Sync State (Backed Up)

    public func loadSyncState() -> PersistedSyncState {
        let outcome = readAndDecodeWithBackup(forKey: StorageKeys.syncState) { data in
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(PersistedSyncState.self, from: data)
        }
        return outcome.value ?? .empty
    }

    public func saveSyncState(_ state: PersistedSyncState) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            writeAtomicallyWithBackup(data, forKey: StorageKeys.syncState) { existing in
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                do {
                    _ = try decoder.decode(PersistedSyncState.self, from: existing)
                    return true
                } catch {
                    return false
                }
            }
        } catch {
            recordEvent(
                severity: .error,
                key: StorageKeys.syncState,
                operation: "encode",
                message: "Failed to encode sync state: \(error.localizedDescription)"
            )
        }
    }
}
