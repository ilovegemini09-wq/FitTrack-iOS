import Foundation
@preconcurrency import Network
import Observation

public enum CloudSyncStatus: Equatable, Sendable {
    case disabled
    case signedOut
    case synced(Date?)
    case syncing
    case pendingOffline
    case error(String)
}

public enum CloudSyncError: LocalizedError, Equatable, Sendable {
    case notSignedIn
    case payloadTooLarge(bytes: Int, maxBytes: Int)

    public var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return L10n.string("Sign in to sync your workout data to the cloud.")
        case .payloadTooLarge:
            return L10n.string("Cloud payload exceeds the 1 MB sync limit. Export a JSON backup in Settings.")
        }
    }
}

private final class NetworkReachabilityWatcher: @unchecked Sendable {
    private let monitor: NWPathMonitor
    private let queue = DispatchQueue(label: "com.minh.fittrack.sync.reachability")
    private var hasSeenPath = false
    private var wasSatisfied = false

    init(onBecameSatisfied: @escaping @MainActor @Sendable () -> Void) {
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let isSatisfied = (path.status == .satisfied)
            let shouldNotify = self.hasSeenPath && !self.wasSatisfied && isSatisfied
            self.hasSeenPath = true
            self.wasSatisfied = isSatisfied
            if shouldNotify {
                Task { @MainActor in
                    onBecameSatisfied()
                }
            }
        }
        monitor.start(queue: queue)
    }

    func stop() {
        monitor.cancel()
    }

    deinit {
        monitor.cancel()
    }
}

@MainActor
@Observable
public final class SyncCoordinator {
    nonisolated public static let payloadWarningBytes = 700_000
    nonisolated public static let payloadMaxBytes = 1_000_000
    nonisolated public static let pedometerMaxBytes = 250_000

    public private(set) var status: CloudSyncStatus
    public private(set) var persistedState: PersistedSyncState
    public private(set) var currentUID: String?

    public var hasPendingChanges: Bool {
        persistedState.hasPendingAppDataSync
            || persistedState.hasPendingUnitPrefsSync
            || persistedState.hasPendingPedometerSync
    }

    public var lastSuccessfulSyncDate: Date? {
        persistedState.lastSuccessfulSyncDate
    }

    private let transport: any CloudSyncTransport
    private let persistence: LocalPersistence
    private let diagnostics: DiagnosticsLog
    private let debounceDuration: Duration
    private let retryDelays: [Duration]
    private let readAppData: () -> AppData
    private let readUnitPreferences: () -> UnitPreferences
    private let readPedometerPayload: () -> PedometerHistoryPayload
    private var reachabilityWatcher: NetworkReachabilityWatcher?

    private var appDataGeneration: UInt64 = 0
    private var unitPrefsGeneration: UInt64 = 0
    private var pedometerGeneration: UInt64 = 0

    nonisolated(unsafe) private var pendingDebounceTask: Task<Void, Never>?
    nonisolated(unsafe) private var pendingRetryTask: Task<Void, Never>?
    nonisolated(unsafe) private var activeFlushTask: Task<Void, Error>?
    private var retryAttempt: Int = 0
    private var hasWarnedPayloadSize: Bool = false

    private var lastPushedAppDataJSON: String?
    private var lastPushedPedometerJSON: String?

    public init(
        transport: any CloudSyncTransport,
        persistence: LocalPersistence,
        diagnostics: DiagnosticsLog,
        debounceDuration: Duration = .milliseconds(350),
        retryDelays: [Duration] = [.seconds(5), .seconds(15), .seconds(45)],
        enableNetworkMonitor: Bool = true,
        readAppData: @escaping () -> AppData,
        readUnitPreferences: @escaping () -> UnitPreferences,
        readPedometerPayload: @escaping () -> PedometerHistoryPayload
    ) {
        self.transport = transport
        self.persistence = persistence
        self.diagnostics = diagnostics
        self.debounceDuration = debounceDuration
        self.retryDelays = retryDelays
        self.readAppData = readAppData
        self.readUnitPreferences = readUnitPreferences
        self.readPedometerPayload = readPedometerPayload

        let loaded = persistence.loadSyncState()
        self.persistedState = loaded
        self.status = transport.isConfigured ? .signedOut : .disabled

        if enableNetworkMonitor {
            self.reachabilityWatcher = NetworkReachabilityWatcher { [weak self] in
                self?.flushIfNeeded(immediate: true)
            }
        }
    }

    deinit {
        pendingDebounceTask?.cancel()
        pendingRetryTask?.cancel()
        activeFlushTask?.cancel()
    }

    public func refreshConfigurationStatus() {
        if !transport.isConfigured {
            status = .disabled
        } else if currentUID == nil {
            status = .signedOut
        }
    }

    // MARK: - Auth & Reset Lifecycle

    @discardableResult
    public func handleAuthChange(uid: String?) -> Bool {
        if uid != currentUID {
            cancelScheduledTasks()
        }

        currentUID = uid
        retryAttempt = 0

        guard transport.isConfigured else {
            status = .disabled
            return false
        }

        guard let uid else {
            status = .signedOut
            return false
        }

        var didSwitchAccount = false
        if let previousUID = persistedState.accountUID, previousUID != uid {
            didSwitchAccount = true
            persistedState.baseAppData = nil
            persistedState.lastKnownRemoteAppDataUpdatedAtMs = nil
            persistedState.hasPendingAppDataSync = false
            persistedState.hasPendingUnitPrefsSync = false
            persistedState.hasPendingPedometerSync = false
            persistedState.lastSuccessfulSyncDate = nil
            lastPushedAppDataJSON = nil
            lastPushedPedometerJSON = nil
        }

        persistedState.accountUID = uid
        persistence.saveSyncState(persistedState)

        if hasPendingChanges {
            if activeFlushTask == nil {
                status = .pendingOffline
                flushIfNeeded(immediate: true)
            }
        } else {
            status = .synced(persistedState.lastSuccessfulSyncDate)
        }
        return didSwitchAccount
    }

    public func handleSignedOutLocalReset() {
        cancelScheduledTasks()
        currentUID = nil
        persistedState.accountUID = nil
        persistedState.baseAppData = nil
        persistedState.lastKnownRemoteAppDataUpdatedAtMs = nil
        persistedState.hasPendingAppDataSync = false
        persistedState.hasPendingUnitPrefsSync = false
        persistedState.hasPendingPedometerSync = false
        persistedState.lastSuccessfulSyncDate = nil
        lastPushedAppDataJSON = nil
        lastPushedPedometerJSON = nil
        status = transport.isConfigured ? .signedOut : .disabled
        persistence.saveSyncState(persistedState)
    }

    // MARK: - Dirty Tracking & Push Scheduling

    public func markAppDataDirty(nowMs: Int64? = nil, updateLocalMutationTimestamp: Bool = true) {
        appDataGeneration &+= 1
        if updateLocalMutationTimestamp {
            persistedState.lastLocalAppDataMutationMs = nowMs ?? Self.currentEpochMs()
        }

        if currentUID != nil {
            persistedState.hasPendingAppDataSync = true
            retryAttempt = 0
            persistence.saveSyncState(persistedState)
            scheduleDebouncedFlush()
        } else {
            persistence.saveSyncState(persistedState)
        }
    }

    public func markUnitPreferencesDirty() {
        unitPrefsGeneration &+= 1
        guard currentUID != nil else { return }
        persistedState.hasPendingUnitPrefsSync = true
        retryAttempt = 0
        persistence.saveSyncState(persistedState)
        scheduleDebouncedFlush()
    }

    public func markPedometerDirty() {
        pedometerGeneration &+= 1
        guard currentUID != nil else { return }
        persistedState.hasPendingPedometerSync = true
        retryAttempt = 0
        persistence.saveSyncState(persistedState)
        scheduleDebouncedFlush()
    }

    public func flushIfNeeded(immediate: Bool = false) {
        guard transport.isConfigured, currentUID != nil, hasPendingChanges else { return }
        if immediate {
            pendingDebounceTask?.cancel()
            pendingDebounceTask = nil
            pendingRetryTask?.cancel()
            pendingRetryTask = nil
            startBackgroundFlush()
        } else {
            scheduleDebouncedFlush()
        }
    }

    public func flushManualSync() async throws {
        guard currentUID != nil else {
            throw CloudSyncError.notSignedIn
        }
        guard transport.isConfigured else { return }

        pendingDebounceTask?.cancel()
        pendingDebounceTask = nil
        pendingRetryTask?.cancel()
        pendingRetryTask = nil
        retryAttempt = 0

        persistedState.hasPendingAppDataSync = true
        persistedState.hasPendingUnitPrefsSync = true
        if !readPedometerPayload().days.isEmpty {
            persistedState.hasPendingPedometerSync = true
        }
        appDataGeneration &+= 1
        unitPrefsGeneration &+= 1
        pedometerGeneration &+= 1
        persistence.saveSyncState(persistedState)

        try await runSingleFlightFlush()
    }

    // MARK: - Remote Snapshot Handling

    public func processRemoteAppData(
        _ doc: RemoteCloudDocument,
        currentLocal: AppData,
        deletedDefaultExerciseIDs: Set<String>
    ) -> AppDataMergeResult? {
        // Skip echo of the exact payload we just pushed when nothing is pending.
        if doc.value == lastPushedAppDataJSON,
           !persistedState.hasPendingAppDataSync,
           persistedState.baseAppData != nil {
            if let remoteTs = doc.updatedAtMs {
                let currentKnown = persistedState.lastKnownRemoteAppDataUpdatedAtMs ?? 0
                if remoteTs > currentKnown {
                    persistedState.lastKnownRemoteAppDataUpdatedAtMs = remoteTs
                    persistence.saveSyncState(persistedState)
                }
            }
            return nil
        }

        // Ignore stale offline cache snapshots when we already have a sync base or pending local writes.
        if doc.isFromCache && (persistedState.hasPendingAppDataSync || persistedState.baseAppData != nil) {
            return nil
        }

        let parsedRemote: AppData
        switch AppDataValidator.validateAndParse(doc.value) {
        case .success(let parsed):
            parsedRemote = parsed
        case .failure(let err):
            diagnostics.record(
                source: "firestore.remote",
                message: "Skipped invalid remote AppData: \(err.localizedDescription)"
            )
            return nil
        }

        // Skip redundant re-delivery of an identical base snapshot when local state is clean.
        if !persistedState.hasPendingAppDataSync,
           let base = persistedState.baseAppData,
           parsedRemote == base {
            return nil
        }

        let remoteTs = doc.updatedAtMs ?? 0
        let localTs = persistedState.lastLocalAppDataMutationMs
        let preferLocal = localTs >= remoteTs
        let timestampsEqual = (doc.updatedAtMs != nil && localTs == remoteTs)

        let result = AppDataSyncMerger.merge(
            base: persistedState.baseAppData,
            local: currentLocal,
            remote: parsedRemote,
            preferLocalOnConflict: preferLocal,
            timestampsEqual: timestampsEqual,
            deletedDefaultExerciseIDs: deletedDefaultExerciseIDs
        )

        if result.stats.hasNonTrivialMerge {
            diagnostics.record(
                source: "firestore.merge",
                message: "Merged cloud update (local+\(result.stats.addedLocalCount), remote+\(result.stats.addedRemoteCount), deleted=\(result.stats.deletedCount), conflicts=\(result.stats.conflictCount), modifyBeatDelete=\(result.stats.modifyBeatDeleteCount))"
            )
        }

        if let remoteTs = doc.updatedAtMs {
            let existingTs = persistedState.lastKnownRemoteAppDataUpdatedAtMs ?? 0
            persistedState.lastKnownRemoteAppDataUpdatedAtMs = max(existingTs, remoteTs)
        }

        if result.needsCloudPush {
            persistedState.baseAppData = parsedRemote
            persistedState.hasPendingAppDataSync = true
            appDataGeneration &+= 1
            persistence.saveSyncState(persistedState)
            scheduleDebouncedFlush()
        } else {
            persistedState.baseAppData = result.merged
            persistedState.hasPendingAppDataSync = false
            persistedState.lastSuccessfulSyncDate = Date()
            if !hasPendingChanges {
                status = .synced(persistedState.lastSuccessfulSyncDate)
            }
            persistence.saveSyncState(persistedState)
        }

        return result
    }

    public func isNewerOrFreshPedometerSnapshot(_ doc: RemoteCloudDocument) -> Bool {
        if doc.value == lastPushedPedometerJSON && !persistedState.hasPendingPedometerSync {
            return false
        }
        return true
    }

    public func recordListenerError(key: String, message: String) {
        diagnostics.record(source: "firestore.listener.\(key)", message: message)
        if !hasPendingChanges {
            if Self.isOfflineErrorMessage(message) {
                status = .pendingOffline
            } else {
                status = .error(message)
            }
        }
    }

    // MARK: - Serialized Single-Flight Worker

    private func scheduleDebouncedFlush() {
        guard transport.isConfigured, currentUID != nil else { return }
        pendingDebounceTask?.cancel()
        pendingRetryTask?.cancel()
        pendingRetryTask = nil

        if status != .syncing {
            status = .pendingOffline
        }

        let delay = debounceDuration
        pendingDebounceTask = Task { @MainActor [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled, let self else { return }
            self.pendingDebounceTask = nil
            self.startBackgroundFlush()
        }
    }

    public nonisolated static func trimmedPedometerJSONForCloud(
        _ payload: PedometerHistoryPayload,
        maxBytes: Int = pedometerMaxBytes
    ) throws -> String {
        let initial = try PedometerHistoryPayload.serializeCompactJSON(payload)
        if initial.utf8.count <= maxBytes {
            return initial
        }
        let sortedOldest = payload.days.keys.sorted()
        var low = 1
        var high = sortedOldest.count
        var bestJSON: String?

        while low <= high {
            let dropCount = low + (high - low) / 2
            var keptDays: [String: PedometerDailyRecord] = [:]
            keptDays.reserveCapacity(sortedOldest.count - dropCount)
            for key in sortedOldest[dropCount...] {
                if let record = payload.days[key] {
                    keptDays[key] = record
                }
            }
            var candidatePayload = payload
            candidatePayload.days = keptDays
            let candidate = try PedometerHistoryPayload.serializeCompactJSON(candidatePayload)
            if candidate.utf8.count <= maxBytes {
                bestJSON = candidate
                high = dropCount - 1
            } else {
                low = dropCount + 1
            }
        }

        if let bestJSON {
            return bestJSON
        }
        var emptyPayload = payload
        emptyPayload.days = [:]
        return try PedometerHistoryPayload.serializeCompactJSON(emptyPayload)
    }

    private func startBackgroundFlush() {
        guard activeFlushTask == nil, let uid = currentUID, transport.isConfigured else { return }
        guard hasPendingChanges else {
            status = .synced(persistedState.lastSuccessfulSyncDate)
            return
        }

        let task = Task<Void, Error> { @MainActor [weak self] in
            guard let self else { return }
            try await self.performFlushPass(uid: uid)
        }
        activeFlushTask = task

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await task.value
                if self.activeFlushTask == task {
                    self.activeFlushTask = nil
                }
            } catch {
                if self.activeFlushTask == task {
                    self.activeFlushTask = nil
                }
                self.handleBackgroundFlushFailure(error)
            }
        }
    }

    private func runSingleFlightFlush() async throws {
        if let existing = activeFlushTask {
            _ = try? await existing.value
        }

        guard let uid = currentUID else {
            throw CloudSyncError.notSignedIn
        }
        guard transport.isConfigured else { return }
        guard hasPendingChanges else {
            status = .synced(persistedState.lastSuccessfulSyncDate)
            return
        }

        let task = Task<Void, Error> { @MainActor [weak self] in
            guard let self else { return }
            try await self.performFlushPass(uid: uid)
        }
        activeFlushTask = task
        defer {
            if activeFlushTask == task {
                activeFlushTask = nil
            }
        }
        try await task.value
    }

    private func performFlushPass(uid: String) async throws {
        while hasPendingChanges && currentUID == uid && !Task.isCancelled {
            if persistedState.hasPendingAppDataSync {
                let gen = appDataGeneration
                let snapshot = readAppData()
                let json = try AppDataValidator.serializeCompactJSON(snapshot)
                let byteCount = json.utf8.count

                if byteCount >= Self.payloadMaxBytes {
                    let err = CloudSyncError.payloadTooLarge(bytes: byteCount, maxBytes: Self.payloadMaxBytes)
                    diagnostics.record(
                        source: "firestore.payload_limit",
                        message: "AppData payload (\(byteCount) bytes) exceeds \(Self.payloadMaxBytes) byte limit."
                    )
                    status = .error(err.localizedDescription)
                    throw err
                }

                if byteCount >= Self.payloadWarningBytes && !hasWarnedPayloadSize {
                    hasWarnedPayloadSize = true
                    diagnostics.record(
                        source: "firestore.payload_warning",
                        message: "AppData payload is \(byteCount) bytes (approaching 1 MB Firestore limit)."
                    )
                }

                status = .syncing
                let pushTs = Self.currentEpochMs()
                lastPushedAppDataJSON = json
                try await transport.pushCloudData(
                    uid: uid,
                    key: StorageKeys.appData,
                    jsonValue: json,
                    updatedAtMs: pushTs
                )

                guard !Task.isCancelled, currentUID == uid else { return }
                persistedState.baseAppData = snapshot
                let existingRemoteTs = persistedState.lastKnownRemoteAppDataUpdatedAtMs ?? 0
                persistedState.lastKnownRemoteAppDataUpdatedAtMs = max(existingRemoteTs, pushTs)
                persistedState.lastSuccessfulSyncDate = Date()
                if appDataGeneration == gen {
                    persistedState.hasPendingAppDataSync = false
                }
                persistence.saveSyncState(persistedState)
            }

            if persistedState.hasPendingUnitPrefsSync {
                let gen = unitPrefsGeneration
                let prefs = readUnitPreferences()
                let encoded: Data
                do {
                    encoded = try JSONEncoder().encode(prefs)
                } catch {
                    diagnostics.record(
                        source: "firestore.encode",
                        message: "Failed to encode UnitPreferences: \(error.localizedDescription)"
                    )
                    throw error
                }
                if let json = String(data: encoded, encoding: .utf8) {
                    status = .syncing
                    let pushTs = Self.currentEpochMs()
                    try await transport.pushCloudData(
                        uid: uid,
                        key: StorageKeys.unitPreferences,
                        jsonValue: json,
                        updatedAtMs: pushTs
                    )
                    guard !Task.isCancelled, currentUID == uid else { return }
                    persistedState.lastSuccessfulSyncDate = Date()
                }
                if unitPrefsGeneration == gen {
                    persistedState.hasPendingUnitPrefsSync = false
                }
                persistence.saveSyncState(persistedState)
            }

            if persistedState.hasPendingPedometerSync {
                let gen = pedometerGeneration
                let payload = readPedometerPayload()
                if !payload.days.isEmpty {
                    let json: String
                    do {
                        json = try Self.trimmedPedometerJSONForCloud(payload)
                    } catch {
                        diagnostics.record(
                            source: "firestore.encode",
                            message: "Failed to encode PedometerHistoryPayload: \(error.localizedDescription)"
                        )
                        throw error
                    }
                    status = .syncing
                    let pushTs = Self.currentEpochMs()
                    lastPushedPedometerJSON = json
                    try await transport.pushCloudData(
                        uid: uid,
                        key: StorageKeys.pedometerHistory,
                        jsonValue: json,
                        updatedAtMs: pushTs
                    )
                    guard !Task.isCancelled, currentUID == uid else { return }
                    persistedState.lastSuccessfulSyncDate = Date()
                }
                if pedometerGeneration == gen {
                    persistedState.hasPendingPedometerSync = false
                }
                persistence.saveSyncState(persistedState)
            }
        }

        if currentUID == uid && !hasPendingChanges {
            retryAttempt = 0
            status = .synced(persistedState.lastSuccessfulSyncDate)
        }
    }

    private func handleBackgroundFlushFailure(_ error: Error) {
        if error is CancellationError || Task.isCancelled { return }
        guard currentUID != nil else { return }

        if case CloudSyncError.payloadTooLarge = error {
            status = .error(error.localizedDescription)
            return
        }

        diagnostics.record(source: "firestore.push", message: error.localizedDescription)
        persistence.saveSyncState(persistedState)

        if Self.isOfflineError(error) {
            status = .pendingOffline
        } else {
            status = .error(error.localizedDescription)
        }

        guard hasPendingChanges, retryAttempt < retryDelays.count else { return }
        let delay = retryDelays[retryAttempt]
        retryAttempt += 1

        pendingRetryTask?.cancel()
        pendingRetryTask = Task { @MainActor [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            guard !Task.isCancelled, let self else { return }
            self.pendingRetryTask = nil
            self.startBackgroundFlush()
        }
    }

    private func cancelScheduledTasks() {
        pendingDebounceTask?.cancel()
        pendingDebounceTask = nil
        pendingRetryTask?.cancel()
        pendingRetryTask = nil
        activeFlushTask?.cancel()
        activeFlushTask = nil
    }

    private static func currentEpochMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000.0)
    }

    private static func isOfflineError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return true
        }
        return isOfflineErrorMessage(error.localizedDescription)
    }

    private static func isOfflineErrorMessage(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("offline")
            || lower.contains("network")
            || lower.contains("internet")
            || lower.contains("unavailable")
            || lower.contains("timed out")
    }
}
