@preconcurrency import CoreMotion
import Foundation
import Observation
import os
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Sendable CoreMotion Pedometer Value Types

public enum PedometerAuthStatus: String, Equatable, Sendable {
    case unavailable
    case notDetermined
    case restricted
    case denied
    case authorized
}

public enum PedometerSyncAttemptResult: Equatable, Sendable {
    case synced
    case needsSettingsPermission
    case unavailable
    case failed(String)
}

public enum PedometerClientError: Error, Equatable, Sendable {
    case notAuthorized
}

public struct PedometerDailyRecord: Codable, Equatable, Sendable {
    public let dateKey: String
    public var steps: Double
    public var distanceKm: Double?
    public var floorsAscended: Int?
    public var updatedAtMs: Int64

    public init(
        dateKey: String,
        steps: Double = 0,
        distanceKm: Double? = nil,
        floorsAscended: Int? = nil,
        updatedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
    ) {
        self.dateKey = dateKey
        self.steps = max(0, steps)
        self.distanceKm = distanceKm.map { max(0, $0) }
        self.floorsAscended = floorsAscended.map { max(0, $0) }
        self.updatedAtMs = updatedAtMs
    }

    public var hasAnyValue: Bool {
        steps > 0 || (distanceKm ?? 0) > 0 || (floorsAscended ?? 0) > 0
    }
}

public struct PedometerHistoryPayload: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var days: [String: PedometerDailyRecord]

    public init(schemaVersion: Int = 1, days: [String: PedometerDailyRecord] = [:]) {
        self.schemaVersion = schemaVersion
        self.days = days
    }

    /// Merges incoming 7-day sensor buckets or remote history into existing unlimited history.
    /// Keeps all historical dates (>7 days), skips zero-only records, and merges overlapping
    /// dates monotonically using per-field max so multi-device or reinstall sync never loses steps.
    public static func merge(
        existing: PedometerHistoryPayload,
        incoming: [PedometerDailyRecord]
    ) -> (payload: PedometerHistoryPayload, didChange: Bool) {
        var next = existing
        var didChange = false

        for rawRecord in incoming where rawRecord.hasAnyValue {
            let key = rawRecord.dateKey
            guard isValidDateKey(key) else { continue }

            let normalizedSteps = rawRecord.steps.isFinite ? max(0, rawRecord.steps).rounded() : 0
            let normalizedDist: Double? = rawRecord.distanceKm.flatMap { val in
                guard val.isFinite, val > 0 else { return nil }
                return (val * 100.0).rounded() / 100.0
            }
            let normalizedFloors: Int? = rawRecord.floorsAscended.flatMap { $0 > 0 ? $0 : nil }

            let cleanIncoming = PedometerDailyRecord(
                dateKey: key,
                steps: normalizedSteps,
                distanceKm: normalizedDist,
                floorsAscended: normalizedFloors,
                updatedAtMs: rawRecord.updatedAtMs
            )
            guard cleanIncoming.hasAnyValue else { continue }

            if let current = next.days[key] {
                let mergedSteps = max(current.steps, cleanIncoming.steps)
                let mergedDist: Double? = switch (current.distanceKm, cleanIncoming.distanceKm) {
                case (.some(let a), .some(let b)): max(a, b)
                case (.some(let a), .none): a
                case (.none, .some(let b)): b
                case (.none, .none): nil
                }
                let mergedFloors: Int? = switch (current.floorsAscended, cleanIncoming.floorsAscended) {
                case (.some(let a), .some(let b)): max(a, b)
                case (.some(let a), .none): a
                case (.none, .some(let b)): b
                case (.none, .none): nil
                }

                let metricsIncreased = mergedSteps > current.steps
                    || (mergedDist ?? 0) > (current.distanceKm ?? 0)
                    || (mergedFloors ?? 0) > (current.floorsAscended ?? 0)

                if metricsIncreased {
                    let mergedRecord = PedometerDailyRecord(
                        dateKey: key,
                        steps: mergedSteps,
                        distanceKm: mergedDist,
                        floorsAscended: mergedFloors,
                        updatedAtMs: max(current.updatedAtMs, cleanIncoming.updatedAtMs)
                    )
                    next.days[key] = mergedRecord
                    didChange = true
                }
            } else {
                next.days[key] = cleanIncoming
                didChange = true
            }
        }

        return (next, didChange)
    }

    public static func merge(
        existing: PedometerHistoryPayload,
        remote: PedometerHistoryPayload
    ) -> (payload: PedometerHistoryPayload, didChange: Bool) {
        merge(existing: existing, incoming: Array(remote.days.values))
    }

    public static func serializeCompactJSON(_ payload: PedometerHistoryPayload) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)
        return String(decoding: data, as: UTF8.self)
    }

    public static func parseJSON(_ raw: String) -> PedometerHistoryPayload? {
        guard let data = raw.data(using: .utf8) else { return nil }
        let decoded: PedometerHistoryPayload
        do {
            decoded = try JSONDecoder().decode(PedometerHistoryPayload.self, from: data)
        } catch {
            Logger(subsystem: "com.minh.fittrack.native", category: "PedometerManager")
                .error("Failed to decode PedometerHistoryPayload: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        guard decoded.schemaVersion >= 1 else {
            return nil
        }
        var sanitizedDays: [String: PedometerDailyRecord] = [:]
        for (_, record) in decoded.days where isValidDateKey(record.dateKey) && record.hasAnyValue {
            sanitizedDays[record.dateKey] = record
        }
        return PedometerHistoryPayload(schemaVersion: decoded.schemaVersion, days: sanitizedDays)
    }

    private static func isValidDateKey(_ key: String) -> Bool {
        let parts = key.split(separator: "-")
        return key.count == 10 && parts.count == 3 && parts[0].count == 4 && parts[1].count == 2 && parts[2].count == 2
    }
}

// MARK: - Protocol for Mockable Testing

public protocol PedometerClientProtocol: Sendable {
    func isStepCountingAvailable() async -> Bool
    func isDistanceAvailable() async -> Bool
    func isFloorCountingAvailable() async -> Bool
    func authorizationStatus() async -> PedometerAuthStatus
    func queryDailyBuckets(daysBack: Int, now: Date) async throws -> [PedometerDailyRecord]
    func startLiveTodayUpdates(from startOfDay: Date, onUpdate: @escaping @Sendable (PedometerDailyRecord) -> Void) async
    func stopLiveUpdates() async
}

// MARK: - Live Off-MainActor CoreMotion Client

public actor LivePedometerClient: PedometerClientProtocol {
    private let pedometer = CMPedometer()

    public init() {}

    public func isStepCountingAvailable() async -> Bool {
        CMPedometer.isStepCountingAvailable()
    }

    public func isDistanceAvailable() async -> Bool {
        CMPedometer.isDistanceAvailable()
    }

    public func isFloorCountingAvailable() async -> Bool {
        CMPedometer.isFloorCountingAvailable()
    }

    public func authorizationStatus() async -> PedometerAuthStatus {
        guard CMPedometer.isStepCountingAvailable() else {
            return .unavailable
        }
        switch CMPedometer.authorizationStatus() {
        case .notDetermined:
            return .notDetermined
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .authorized:
            return .authorized
        @unknown default:
            return .notDetermined
        }
    }

    public static func dailyWindows(daysBack: Int, now: Date) -> [(dateKey: String, start: Date, end: Date)] {
        let clampedDays = max(1, min(7, daysBack))
        let cal = Calendar(identifier: .gregorian)
        let todayStart = cal.startOfDay(for: now)

        var windows: [(dateKey: String, start: Date, end: Date)] = []
        windows.reserveCapacity(clampedDays)

        for offset in -(clampedDays - 1)...0 {
            guard let dayDate = cal.date(byAdding: .day, value: offset, to: todayStart) else { continue }
            let dayStart = cal.startOfDay(for: dayDate)
            let dayEnd: Date = if offset == 0 {
                now
            } else {
                cal.date(byAdding: .day, value: 1, to: dayStart) ?? now
            }
            windows.append((dateKey: DateKey.format(dayStart), start: dayStart, end: dayEnd))
        }
        return windows
    }

    public func queryDailyBuckets(daysBack: Int, now: Date) async throws -> [PedometerDailyRecord] {
        guard CMPedometer.isStepCountingAvailable() else { return [] }
        let windows = Self.dailyWindows(daysBack: daysBack, now: now)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let distanceSupported = CMPedometer.isDistanceAvailable()
        let floorSupported = CMPedometer.isFloorCountingAvailable()

        var records: [PedometerDailyRecord] = []
        records.reserveCapacity(windows.count)

        for window in windows {
            try Task.checkCancellation()
            do {
                let record = try await queryDay(
                    dateKey: window.dateKey,
                    start: window.start,
                    end: window.end,
                    nowMs: nowMs,
                    distanceSupported: distanceSupported,
                    floorSupported: floorSupported
                )
                if let record, record.hasAnyValue {
                    records.append(record)
                }
            } catch PedometerClientError.notAuthorized {
                throw PedometerClientError.notAuthorized
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
        }
        return records
    }

    private func queryDay(
        dateKey: String,
        start: Date,
        end: Date,
        nowMs: Int64,
        distanceSupported: Bool,
        floorSupported: Bool
    ) async throws -> PedometerDailyRecord? {
        let authErrorDomain = CMErrorDomain
        let notAuthorizedCode = Int(CMErrorMotionActivityNotAuthorized.rawValue)

        return try await withCheckedThrowingContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, error in
                if let error {
                    let nsError = error as NSError
                    if nsError.domain == authErrorDomain && nsError.code == notAuthorizedCode {
                        continuation.resume(throwing: PedometerClientError.notAuthorized)
                        return
                    }
                    continuation.resume(throwing: error)
                    return
                }
                guard let data else {
                    continuation.resume(returning: nil)
                    return
                }
                let steps = max(0, data.numberOfSteps.doubleValue).rounded()
                let distKm: Double? = distanceSupported
                    ? data.distance.map { max(0, ($0.doubleValue / 1000.0 * 100.0).rounded() / 100.0) }
                    : nil
                let floors: Int? = floorSupported
                    ? data.floorsAscended.map { max(0, $0.intValue) }
                    : nil

                continuation.resume(
                    returning: PedometerDailyRecord(
                        dateKey: dateKey,
                        steps: steps,
                        distanceKm: distKm,
                        floorsAscended: floors,
                        updatedAtMs: nowMs
                    )
                )
            }
        }
    }

    public func startLiveTodayUpdates(
        from startOfDay: Date,
        onUpdate: @escaping @Sendable (PedometerDailyRecord) -> Void
    ) async {
        guard CMPedometer.isStepCountingAvailable() else { return }
        pedometer.stopUpdates()

        let dateKey = DateKey.format(startOfDay)
        let distanceSupported = CMPedometer.isDistanceAvailable()
        let floorSupported = CMPedometer.isFloorCountingAvailable()

        pedometer.startUpdates(from: startOfDay) { data, error in
            guard error == nil, let data else { return }
            guard DateKey.format(Date()) == dateKey else { return }
            let steps = max(0, data.numberOfSteps.doubleValue).rounded()
            let distKm: Double? = distanceSupported
                ? data.distance.map { max(0, ($0.doubleValue / 1000.0 * 100.0).rounded() / 100.0) }
                : nil
            let floors: Int? = floorSupported
                ? data.floorsAscended.map { max(0, $0.intValue) }
                : nil

            let record = PedometerDailyRecord(
                dateKey: dateKey,
                steps: steps,
                distanceKm: distKm,
                floorsAscended: floors,
                updatedAtMs: Int64(Date().timeIntervalSince1970 * 1000.0)
            )
            if record.hasAnyValue {
                onUpdate(record)
            }
        }
    }

    public func stopLiveUpdates() async {
        pedometer.stopUpdates()
    }
}

// MARK: - Observable Pedometer Manager

@MainActor
@Observable
public final class PedometerManager: Sendable {
    public private(set) var isStepCountingAvailable: Bool = false
    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?
    public private(set) var isDistanceAvailable: Bool = false
    public private(set) var isFloorCountingAvailable: Bool = false
    public private(set) var authorizationStatus: PedometerAuthStatus = .notDetermined
    public private(set) var historyPayload: PedometerHistoryPayload
    public private(set) var isSyncing: Bool = false
    public private(set) var lastRefreshedAt: Date?

    private var hasUnsavedLiveDelta: Bool = false
    private var activeRefreshTask: Task<Bool, Never>?
    nonisolated(unsafe) private var significantTimeObserver: NSObjectProtocol?
    private let client: any PedometerClientProtocol
    private let persistence: LocalPersistence

    public var dailyRecordsByDateKey: [String: PedometerDailyRecord] {
        historyPayload.days
    }

    public var storedDaysCount: Int {
        historyPayload.days.count
    }

    public func todayRecord(now: Date = Date()) -> PedometerDailyRecord? {
        historyPayload.days[DateKey.format(now)]
    }

    public init(
        client: any PedometerClientProtocol = LivePedometerClient(),
        persistence: LocalPersistence = LocalPersistence()
    ) {
        self.client = client
        self.persistence = persistence
        self.historyPayload = persistence.loadPedometerHistory()
        #if canImport(UIKit)
        self.significantTimeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.significantTimeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = await self?.refreshIfAuthorized(now: Date())
            }
        }
        #endif
    }

    deinit {
        if let significantTimeObserver {
            NotificationCenter.default.removeObserver(significantTimeObserver)
        }
    }

    /// Passive launch/foreground status check & refresh: never triggers a cold-start permission prompt.
    /// Returns `true` if local pedometer history changed and should be pushed to cloud when signed in.
    @discardableResult
    public func refreshIfAuthorized(now: Date = Date()) async -> Bool {
        async let stepAvail = client.isStepCountingAvailable()
        async let distAvail = client.isDistanceAvailable()
        async let floorAvail = client.isFloorCountingAvailable()
        async let statusTask = client.authorizationStatus()

        isStepCountingAvailable = await stepAvail
        isDistanceAvailable = await distAvail
        isFloorCountingAvailable = await floorAvail
        authorizationStatus = await statusTask

        guard isStepCountingAvailable, authorizationStatus == .authorized else {
            return false
        }

        return await performSevenDayRefresh(now: now)
    }

    /// Explicit user-triggered Motion & Fitness authorization & 7-day sync.
    @discardableResult
    public func requestAuthorizationAndRefresh(
        now: Date = Date()
    ) async -> (result: PedometerSyncAttemptResult, didChange: Bool) {
        isStepCountingAvailable = await client.isStepCountingAvailable()
        isDistanceAvailable = await client.isDistanceAvailable()
        isFloorCountingAvailable = await client.isFloorCountingAvailable()

        guard isStepCountingAvailable else {
            authorizationStatus = .unavailable
            return (.unavailable, false)
        }

        let initialStatus = await client.authorizationStatus()
        authorizationStatus = initialStatus
        if initialStatus == .denied || initialStatus == .restricted {
            return (.needsSettingsPermission, false)
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            let records = try await client.queryDailyBuckets(daysBack: 7, now: now)
            authorizationStatus = await client.authorizationStatus()

            if authorizationStatus == .denied || authorizationStatus == .restricted {
                return (.needsSettingsPermission, false)
            }

            let (merged, didChange) = PedometerHistoryPayload.merge(existing: historyPayload, incoming: records)
            if didChange {
                historyPayload = merged
                persistence.savePedometerHistory(merged)
            }
            hasUnsavedLiveDelta = false
            lastRefreshedAt = now
            await startLiveUpdatesIfAuthorized(now: now)
            return (.synced, didChange)
        } catch PedometerClientError.notAuthorized {
            authorizationStatus = await client.authorizationStatus()
            return (.needsSettingsPermission, false)
        } catch {
            authorizationStatus = await client.authorizationStatus()
            if authorizationStatus == .denied || authorizationStatus == .restricted {
                return (.needsSettingsPermission, false)
            }
            if !(error is CancellationError) {
                onDiagnostic?(.error, "pedometer.error", "Pedometer refresh failed: \(error.localizedDescription)", #fileID, #line)
            }
            return (.failed(error.localizedDescription), false)
        }
    }

    /// Remote Firestore hydration: merges monotonically into local history only (never echoes back).
    @discardableResult
    public func applyRemoteHistoryJSON(_ rawJSON: String) -> Bool {
        guard let remote = PedometerHistoryPayload.parseJSON(rawJSON) else {
            return false
        }
        let (merged, didChange) = PedometerHistoryPayload.merge(existing: historyPayload, remote: remote)
        if didChange {
            historyPayload = merged
            persistence.savePedometerHistory(merged)
        }
        return didChange
    }

    public func clearLocalHistory() {
        historyPayload = PedometerHistoryPayload()
        hasUnsavedLiveDelta = false
        persistence.savePedometerHistory(historyPayload)
    }

    /// Stops live foreground sensor streaming and flushes any unsaved live step delta to disk.
    /// Returns `true` if new data was flushed and should be synced to Firestore.
    @discardableResult
    public func handleEnteredBackground() async -> Bool {
        let flushed = hasUnsavedLiveDelta
        if flushed {
            persistence.savePedometerHistory(historyPayload)
            hasUnsavedLiveDelta = false
        }
        await client.stopLiveUpdates()
        return flushed
    }

    // MARK: - Private Helpers

    private func performSevenDayRefresh(now: Date) async -> Bool {
        if let existing = activeRefreshTask {
            return await existing.value
        }
        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            return await self.executeSevenDayRefresh(now: now)
        }
        activeRefreshTask = task
        let result = await task.value
        if activeRefreshTask == task {
            activeRefreshTask = nil
        }
        return result
    }

    private func executeSevenDayRefresh(now: Date) async -> Bool {
        isSyncing = true
        defer { isSyncing = false }

        do {
            let records = try await client.queryDailyBuckets(daysBack: 7, now: now)
            let (merged, didChange) = PedometerHistoryPayload.merge(existing: historyPayload, incoming: records)
            if didChange {
                historyPayload = merged
                persistence.savePedometerHistory(merged)
            }
            hasUnsavedLiveDelta = false
            lastRefreshedAt = now
            await startLiveUpdatesIfAuthorized(now: now)
            return didChange
        } catch PedometerClientError.notAuthorized {
            authorizationStatus = await client.authorizationStatus()
            return false
        } catch {
            if !(error is CancellationError) {
                onDiagnostic?(.error, "pedometer.error", "Pedometer sync failed: \(error.localizedDescription)", #fileID, #line)
            }
            return false
        }
    }

    private func startLiveUpdatesIfAuthorized(now: Date) async {
        guard isStepCountingAvailable, authorizationStatus == .authorized else { return }
        let startOfDay = Calendar(identifier: .gregorian).startOfDay(for: now)
        await client.startLiveTodayUpdates(from: startOfDay) { [weak self] record in
            Task { @MainActor [weak self] in
                self?.applyLiveUpdate(record)
            }
        }
    }

    @discardableResult
    public func applyLiveUpdate(_ record: PedometerDailyRecord, now: Date = Date()) -> Bool {
        guard record.dateKey == DateKey.format(now) else {
            Task { @MainActor [weak self] in
                _ = await self?.refreshIfAuthorized(now: Date())
            }
            return false
        }
        let (merged, didChange) = PedometerHistoryPayload.merge(existing: historyPayload, incoming: [record])
        if didChange {
            historyPayload = merged
            hasUnsavedLiveDelta = true
        }
        return didChange
    }
}
