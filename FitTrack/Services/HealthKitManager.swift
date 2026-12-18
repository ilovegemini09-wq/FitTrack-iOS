import Foundation
@preconcurrency import HealthKit
import Observation

// MARK: - Sendable HealthKit Value Types

public enum HealthKitAuthRequestStatus: Equatable, Sendable {
    case unknown
    case shouldRequest
    case unnecessary
}

public enum ActivityDataSource: String, Codable, Equatable, Sendable {
    case healthKit
    case coreMotion
    case loggedWorkout
    case none

    public var localizedTitle: String {
        switch self {
        case .healthKit: return L10n.string("Apple Health")
        case .coreMotion: return L10n.string("Motion & Fitness")
        case .loggedWorkout: return L10n.string("Treadmill Workout")
        case .none: return L10n.string("None")
        }
    }
}

public struct HealthKitDailySnapshot: Equatable, Sendable {
    public let dateKey: String
    public let steps: Double?
    public let walkingRunningDistanceKm: Double?
    public let activeEnergyKcal: Double?
    public let floorsAscended: Int?
    public let source: ActivityDataSource
    public let sensorSteps: Double?
    public let treadmillSteps: Double?

    public init(
        dateKey: String = DateKey.format(Date()),
        steps: Double? = nil,
        walkingRunningDistanceKm: Double? = nil,
        activeEnergyKcal: Double? = nil,
        floorsAscended: Int? = nil,
        source: ActivityDataSource = .healthKit,
        sensorSteps: Double? = nil,
        treadmillSteps: Double? = nil
    ) {
        self.dateKey = dateKey
        self.steps = steps
        self.walkingRunningDistanceKm = walkingRunningDistanceKm
        self.activeEnergyKcal = activeEnergyKcal
        self.floorsAscended = floorsAscended
        self.source = source
        self.sensorSteps = sensorSteps
        self.treadmillSteps = treadmillSteps
    }

    public var hasAnyValue: Bool {
        (steps ?? 0) > 0
            || (walkingRunningDistanceKm ?? 0) > 0
            || (activeEnergyKcal ?? 0) > 0
            || (floorsAscended ?? 0) > 0
            || (treadmillSteps ?? 0) > 0
    }
}

// MARK: - Unified Activity Snapshot Resolver (HealthKit-First + CoreMotion Fallback)

public enum ActivitySnapshotResolver: Sendable {
    public static func resolveDay(
        dateKey: String,
        healthKitAuthorized: Bool,
        healthKitSnapshot: HealthKitDailySnapshot?,
        pedometerRecord: PedometerDailyRecord?,
        treadmillSteps: Double = 0
    ) -> HealthKitDailySnapshot {
        let extraTreadmill = (treadmillSteps.isFinite && treadmillSteps > 0) ? treadmillSteps.rounded() : 0

        let hkHasData = healthKitAuthorized && (
            (healthKitSnapshot?.steps ?? 0) > 0
                || (healthKitSnapshot?.walkingRunningDistanceKm ?? 0) > 0
                || (healthKitSnapshot?.activeEnergyKcal ?? 0) > 0
        )

        if hkHasData, let hk = healthKitSnapshot {
            let baseSteps = hk.steps
            let mergedSteps: Double? = if extraTreadmill > 0 {
                (baseSteps ?? 0) + extraTreadmill
            } else {
                baseSteps
            }
            return HealthKitDailySnapshot(
                dateKey: dateKey,
                steps: mergedSteps,
                walkingRunningDistanceKm: hk.walkingRunningDistanceKm,
                activeEnergyKcal: hk.activeEnergyKcal,
                floorsAscended: hk.floorsAscended ?? pedometerRecord?.floorsAscended,
                source: .healthKit,
                sensorSteps: baseSteps,
                treadmillSteps: extraTreadmill > 0 ? extraTreadmill : nil
            )
        }

        if let pm = pedometerRecord, pm.hasAnyValue {
            let baseSteps = pm.steps
            let mergedSteps = extraTreadmill > 0 ? (baseSteps + extraTreadmill) : baseSteps
            return HealthKitDailySnapshot(
                dateKey: dateKey,
                steps: mergedSteps,
                walkingRunningDistanceKm: pm.distanceKm,
                activeEnergyKcal: nil,
                floorsAscended: pm.floorsAscended,
                source: .coreMotion,
                sensorSteps: baseSteps,
                treadmillSteps: extraTreadmill > 0 ? extraTreadmill : nil
            )
        }

        if extraTreadmill > 0 {
            return HealthKitDailySnapshot(
                dateKey: dateKey,
                steps: extraTreadmill,
                walkingRunningDistanceKm: nil,
                activeEnergyKcal: nil,
                floorsAscended: nil,
                source: .loggedWorkout,
                sensorSteps: nil,
                treadmillSteps: extraTreadmill
            )
        }

        return HealthKitDailySnapshot(
            dateKey: dateKey,
            steps: nil,
            walkingRunningDistanceKm: nil,
            activeEnergyKcal: nil,
            floorsAscended: nil,
            source: .none
        )
    }

    public static func resolveHistory(
        healthKitAuthorized: Bool,
        healthKitDaily: [String: HealthKitDailySnapshot],
        pedometerHistory: [String: PedometerDailyRecord],
        treadmillStepsByDate: [String: Double] = [:]
    ) -> [String: HealthKitDailySnapshot] {
        let allKeys = Set(healthKitDaily.keys)
            .union(pedometerHistory.keys)
            .union(treadmillStepsByDate.keys)
        var resolved: [String: HealthKitDailySnapshot] = [:]
        resolved.reserveCapacity(allKeys.count)

        for key in allKeys {
            let snap = resolveDay(
                dateKey: key,
                healthKitAuthorized: healthKitAuthorized,
                healthKitSnapshot: healthKitDaily[key],
                pedometerRecord: pedometerHistory[key],
                treadmillSteps: treadmillStepsByDate[key] ?? 0
            )
            if snap.hasAnyValue {
                resolved[key] = snap
            }
        }
        return resolved
    }
}

public struct HealthKitBodyMeasurements: Equatable, Sendable {
    public let weightKg: Double?
    public let heightCm: Double?
    public let dateOfBirth: Date?
    public let gender: BiologicalSexOption?

    public init(
        weightKg: Double? = nil,
        heightCm: Double? = nil,
        dateOfBirth: Date? = nil,
        gender: BiologicalSexOption? = nil
    ) {
        self.weightKg = weightKg
        self.heightCm = heightCm
        self.dateOfBirth = dateOfBirth
        self.gender = gender
    }

    public var hasAnyValue: Bool {
        weightKg != nil || heightCm != nil || dateOfBirth != nil || (gender != nil && gender != .notSpecified)
    }
}

public struct WorkoutHealthMetrics: Equatable, Sendable {
    public let workoutId: String
    public let activeEnergyKcal: Double?
    public let averageHeartRateBpm: Double?
    public let minHeartRateBpm: Double?
    public let maxHeartRateBpm: Double?

    public init(
        workoutId: String,
        activeEnergyKcal: Double? = nil,
        averageHeartRateBpm: Double? = nil,
        minHeartRateBpm: Double? = nil,
        maxHeartRateBpm: Double? = nil
    ) {
        self.workoutId = workoutId
        self.activeEnergyKcal = activeEnergyKcal
        self.averageHeartRateBpm = averageHeartRateBpm
        self.minHeartRateBpm = minHeartRateBpm
        self.maxHeartRateBpm = maxHeartRateBpm
    }
}

public struct HealthKitSyncPayload: Equatable, Sendable {
    public let todaySnapshot: HealthKitDailySnapshot
    public let bodyMeasurements: HealthKitBodyMeasurements
    public let workoutMetrics: [String: WorkoutHealthMetrics]
    public let hasReadableData: Bool
    public let hadDatabaseAccessError: Bool

    public init(
        todaySnapshot: HealthKitDailySnapshot = HealthKitDailySnapshot(),
        bodyMeasurements: HealthKitBodyMeasurements = HealthKitBodyMeasurements(),
        workoutMetrics: [String: WorkoutHealthMetrics] = [:],
        hasReadableData: Bool = false,
        hadDatabaseAccessError: Bool = false
    ) {
        self.todaySnapshot = todaySnapshot
        self.bodyMeasurements = bodyMeasurements
        self.workoutMetrics = workoutMetrics
        self.hasReadableData = hasReadableData
        self.hadDatabaseAccessError = hadDatabaseAccessError
    }
}

public enum HealthKitSyncAttemptResult: Equatable, Sendable {
    case synced
    case needsSettingsPermission
    case missingEntitlement
    case unavailable
    case failed(String)
}

// MARK: - Protocol for Mockable Testing

public protocol HealthKitClientProtocol: Sendable {
    func isHealthDataAvailable() async -> Bool
    func authorizationRequestStatus() async -> HealthKitAuthRequestStatus
    func requestReadAuthorization() async throws
    func fetchSyncPayload(workouts: [WorkoutSession], now: Date) async -> HealthKitSyncPayload
    func fetchWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics?
    func fetchDailyHistory(daysBack: Int, now: Date) async -> [HealthKitDailySnapshot]
}

// MARK: - Live Off-MainActor HealthKit Client

public actor LiveHealthKitClient: HealthKitClientProtocol {
    private var store: HKHealthStore?

    public init() {}

    private func getStore() -> HKHealthStore? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        if let store { return store }
        let created = HKHealthStore()
        self.store = created
        return created
    }

    private static var readObjectTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        let quantityIDs: [HKQuantityTypeIdentifier] = [
            .stepCount,
            .distanceWalkingRunning,
            .activeEnergyBurned,
            .heartRate,
            .bodyMass,
            .height,
        ]
        for identifier in quantityIDs {
            if let qType = HKQuantityType.quantityType(forIdentifier: identifier) {
                types.insert(qType)
            }
        }
        if let dobType = HKObjectType.characteristicType(forIdentifier: .dateOfBirth) {
            types.insert(dobType)
        }
        if let sexType = HKObjectType.characteristicType(forIdentifier: .biologicalSex) {
            types.insert(sexType)
        }
        return types
    }

    public func isHealthDataAvailable() async -> Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    public func authorizationRequestStatus() async -> HealthKitAuthRequestStatus {
        guard let store = getStore() else { return .unknown }
        do {
            let status = try await store.statusForAuthorizationRequest(
                toShare: Set<HKSampleType>(),
                read: Self.readObjectTypes
            )
            switch status {
            case .shouldRequest:
                return .shouldRequest
            case .unnecessary:
                return .unnecessary
            case .unknown:
                return .unknown
            @unknown default:
                return .unknown
            }
        } catch {
            return .unknown
        }
    }

    public func requestReadAuthorization() async throws {
        guard let store = getStore() else { return }
        try await store.requestAuthorization(
            toShare: Set<HKSampleType>(),
            read: Self.readObjectTypes
        )
    }

    public func fetchSyncPayload(workouts: [WorkoutSession], now: Date) async -> HealthKitSyncPayload {
        guard let store = getStore() else {
            return HealthKitSyncPayload(todaySnapshot: HealthKitDailySnapshot(dateKey: DateKey.format(now)))
        }

        let cal = Calendar(identifier: .gregorian)
        let startOfDay = cal.startOfDay(for: now)

        async let stepsTask = queryCumulativeSum(
            store: store,
            identifier: .stepCount,
            unit: .count(),
            start: startOfDay,
            end: now
        )
        async let distanceMetersTask = queryCumulativeSum(
            store: store,
            identifier: .distanceWalkingRunning,
            unit: .meter(),
            start: startOfDay,
            end: now
        )
        async let activeEnergyTask = queryCumulativeSum(
            store: store,
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            start: startOfDay,
            end: now
        )
        async let bodyTask = queryBodyMeasurements(store: store)

        let steps = await stepsTask
        let distanceKm = await distanceMetersTask.map { ($0 / 1000.0 * 100.0).rounded() / 100.0 }
        let activeEnergy = await activeEnergyTask

        let todaySnapshot = HealthKitDailySnapshot(
            dateKey: DateKey.format(now),
            steps: steps,
            walkingRunningDistanceKm: distanceKm,
            activeEnergyKcal: activeEnergy
        )
        let body = await bodyTask

        // Query HR & Active Energy for recent workouts (last 14 days, max 20 sessions)
        let cutoff = cal.date(byAdding: .day, value: -14, to: now) ?? startOfDay
        let cutoffKey = DateKey.format(cutoff)
        let recentWorkouts = workouts
            .filter { $0.date >= cutoffKey && $0.durationSec > 0 }
            .prefix(20)

        let workoutMetrics: [String: WorkoutHealthMetrics] = await withTaskGroup(
            of: (String, WorkoutHealthMetrics?).self
        ) { group in
            for session in recentWorkouts {
                group.addTask {
                    let metrics = await self.queryWorkoutMetrics(store: store, session: session)
                    return (session.id, metrics)
                }
            }
            var collected: [String: WorkoutHealthMetrics] = [:]
            for await (id, metrics) in group {
                if let metrics {
                    collected[id] = metrics
                }
            }
            return collected
        }

        var hasReadable = todaySnapshot.hasAnyValue || body.hasAnyValue || !workoutMetrics.isEmpty
        var hadDbError = false
        if !hasReadable {
            let probe = await probeAnyRecentActivitySample(store: store, now: now)
            hasReadable = probe.hasSamples
            hadDbError = probe.hadDatabaseAccessError
        }

        return HealthKitSyncPayload(
            todaySnapshot: todaySnapshot,
            bodyMeasurements: body,
            workoutMetrics: workoutMetrics,
            hasReadableData: hasReadable,
            hadDatabaseAccessError: hadDbError
        )
    }

    public func fetchWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics? {
        guard let store = getStore() else { return nil }
        return await queryWorkoutMetrics(store: store, session: session)
    }

    public func fetchDailyHistory(daysBack: Int, now: Date) async -> [HealthKitDailySnapshot] {
        guard let store = getStore() else { return [] }
        let clampedDays = max(1, min(730, daysBack))
        let cal = Calendar(identifier: .gregorian)
        let todayStart = cal.startOfDay(for: now)
        let startDate = cal.date(byAdding: .day, value: -(clampedDays - 1), to: todayStart) ?? todayStart

        async let stepsTask = queryDailyCollection(
            store: store,
            identifier: .stepCount,
            unit: .count(),
            anchorDate: todayStart,
            start: startDate,
            end: now
        )
        async let distMetersTask = queryDailyCollection(
            store: store,
            identifier: .distanceWalkingRunning,
            unit: .meter(),
            anchorDate: todayStart,
            start: startDate,
            end: now
        )
        async let activeTask = queryDailyCollection(
            store: store,
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            anchorDate: todayStart,
            start: startDate,
            end: now
        )

        let stepsRes = await stepsTask
        let distRes = await distMetersTask
        let activeRes = await activeTask

        if stepsRes.hadDatabaseAccessError || distRes.hadDatabaseAccessError || activeRes.hadDatabaseAccessError {
            return []
        }

        let stepsMap = stepsRes.values
        let distMap = distRes.values
        let activeMap = activeRes.values

        var result: [HealthKitDailySnapshot] = []
        result.reserveCapacity(clampedDays)
        for offset in 0..<clampedDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: startDate) else { continue }
            let key = DateKey.format(day)
            let distKm = distMap[key].map { ($0 / 1000.0 * 100.0).rounded() / 100.0 }
            result.append(
                HealthKitDailySnapshot(
                    dateKey: key,
                    steps: stepsMap[key],
                    walkingRunningDistanceKm: distKm,
                    activeEnergyKcal: activeMap[key]
                )
            )
        }
        return result
    }

    private static func isDatabaseInaccessible(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == HKErrorDomain && nsError.code == HKError.Code.errorDatabaseInaccessible.rawValue
    }

    private func queryDailyCollection(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        anchorDate: Date,
        start: Date,
        end: Date
    ) async -> (values: [String: Double], hadDatabaseAccessError: Bool) {
        guard let qType = HKQuantityType.quantityType(forIdentifier: identifier) else { return ([:], false) }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: qType, predicate: predicate),
            options: .cumulativeSum,
            anchorDate: anchorDate,
            intervalComponents: DateComponents(day: 1)
        )
        do {
            let collection = try await descriptor.result(for: store)
            var map: [String: Double] = [:]
            collection.enumerateStatistics(from: start, to: end) { stats, _ in
                if let val = stats.sumQuantity()?.doubleValue(for: unit) {
                    map[DateKey.format(stats.startDate)] = val
                }
            }
            return (map, false)
        } catch {
            return ([:], Self.isDatabaseInaccessible(error))
        }
    }

    // MARK: - Private Query Helpers

    private func queryCumulativeSum(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date,
        end: Date
    ) async -> Double? {
        guard let qType = HKQuantityType.quantityType(forIdentifier: identifier) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: qType, predicate: predicate),
            options: .cumulativeSum
        )
        do {
            let stats = try await descriptor.result(for: store)
            return stats?.sumQuantity()?.doubleValue(for: unit)
        } catch {
            return nil
        }
    }

    private func queryLatestQuantitySample(
        store: HKHealthStore,
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date? = nil,
        end: Date? = nil
    ) async -> Double? {
        guard let qType = HKQuantityType.quantityType(forIdentifier: identifier) else { return nil }
        let predicate: NSPredicate? = (start != nil || end != nil)
            ? HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            : nil
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: qType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        do {
            let samples = try await descriptor.result(for: store)
            return samples.first?.quantity.doubleValue(for: unit)
        } catch {
            return nil
        }
    }

    private func queryBodyMeasurements(store: HKHealthStore) async -> HealthKitBodyMeasurements {
        async let weightTask = queryLatestQuantitySample(store: store, identifier: .bodyMass, unit: .gramUnit(with: .kilo))
        async let heightTask = queryLatestQuantitySample(store: store, identifier: .height, unit: .meterUnit(with: .centi))

        let weightKg = await weightTask.map { UnitConverter.round1($0) }
        let heightCm = await heightTask.map { UnitConverter.round1($0) }

        var dob: Date?
        if let comps = try? store.dateOfBirthComponents() {
            dob = Calendar(identifier: .gregorian).date(from: comps)
        }

        var gender: BiologicalSexOption?
        if let bioSex = try? store.biologicalSex().biologicalSex {
            switch bioSex {
            case .male: gender = .male
            case .female: gender = .female
            case .other: gender = .other
            case .notSet: gender = nil
            @unknown default: gender = nil
            }
        }

        return HealthKitBodyMeasurements(
            weightKg: weightKg,
            heightCm: heightCm,
            dateOfBirth: dob,
            gender: gender
        )
    }

    private func queryWorkoutMetrics(store: HKHealthStore, session: WorkoutSession) async -> WorkoutHealthMetrics? {
        guard let window = Self.workoutDateWindow(for: session) else { return nil }

        async let activeEnergyTask = queryCumulativeSum(
            store: store,
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            start: window.start,
            end: window.end
        )
        async let hrStatsTask = queryHeartRateStats(store: store, start: window.start, end: window.end)

        let activeEnergy = await activeEnergyTask
        let hrStats = await hrStatsTask

        guard activeEnergy != nil || hrStats.avg != nil else {
            return nil
        }

        return WorkoutHealthMetrics(
            workoutId: session.id,
            activeEnergyKcal: activeEnergy,
            averageHeartRateBpm: hrStats.avg,
            minHeartRateBpm: hrStats.min,
            maxHeartRateBpm: hrStats.max
        )
    }

    private func queryHeartRateStats(
        store: HKHealthStore,
        start: Date,
        end: Date
    ) async -> (avg: Double?, min: Double?, max: Double?) {
        guard let hrType = HKQuantityType.quantityType(forIdentifier: .heartRate) else {
            return (nil, nil, nil)
        }
        let unit = HKUnit.count().unitDivided(by: .minute())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: hrType, predicate: predicate),
            options: [.discreteAverage, .discreteMin, .discreteMax]
        )
        do {
            let stats = try await descriptor.result(for: store)
            return (
                stats?.averageQuantity()?.doubleValue(for: unit),
                stats?.minimumQuantity()?.doubleValue(for: unit),
                stats?.maximumQuantity()?.doubleValue(for: unit)
            )
        } catch {
            return (nil, nil, nil)
        }
    }

    private func probeAnyRecentActivitySample(store: HKHealthStore, now: Date) async -> (hasSamples: Bool, hadDatabaseAccessError: Bool) {
        let thirtyDaysAgo = Calendar(identifier: .gregorian).date(byAdding: .day, value: -30, to: now) ?? now
        let probeIDs: [HKQuantityTypeIdentifier] = [
            .stepCount,
            .distanceWalkingRunning,
            .activeEnergyBurned,
            .heartRate,
        ]
        var sawDbError = false
        for identifier in probeIDs {
            if let qType = HKQuantityType.quantityType(forIdentifier: identifier) {
                let predicate = HKQuery.predicateForSamples(withStart: thirtyDaysAgo, end: now, options: .strictStartDate)
                let descriptor = HKSampleQueryDescriptor(
                    predicates: [.quantitySample(type: qType, predicate: predicate)],
                    sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
                    limit: 1
                )
                do {
                    let samples = try await descriptor.result(for: store)
                    if !samples.isEmpty {
                        return (true, false)
                    }
                } catch {
                    if Self.isDatabaseInaccessible(error) {
                        sawDbError = true
                    }
                }
            }
        }
        return (false, sawDbError)
    }

    public static func workoutDateWindow(for session: WorkoutSession) -> (start: Date, end: Date)? {
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]

        guard let start = isoFrac.date(from: session.startedAt) ?? isoBasic.date(from: session.startedAt) else {
            return nil
        }
        let duration = min(
            TimeInterval(CalorieEngine.maxTrackedWorkoutDurationSec),
            max(60, TimeInterval(session.durationSec))
        )
        return (start, start.addingTimeInterval(duration))
    }
}

// MARK: - Observable HealthKit Manager

@MainActor
@Observable
public final class HealthKitManager: Sendable {
    public private(set) var isHealthDataAvailable: Bool = false
    public private(set) var authorizationRequestStatus: HealthKitAuthRequestStatus = .unknown
    public private(set) var hasReadableHealthData: Bool = false
    public private(set) var todaySnapshot: HealthKitDailySnapshot = HealthKitDailySnapshot()
    public private(set) var dailyHistoryByDateKey: [String: HealthKitDailySnapshot] = [:]
    public private(set) var bodyMeasurements: HealthKitBodyMeasurements = HealthKitBodyMeasurements()
    public private(set) var workoutMetricsByID: [String: WorkoutHealthMetrics] = [:]
    public private(set) var isSyncing: Bool = false
    public private(set) var lastRefreshedAt: Date?
    private var loadedHistoryDays: Int = 0
    private var activeRefreshTask: Task<Void, Never>?

    private let client: any HealthKitClientProtocol

    /// Zero-clutter conditional button visibility:
    /// Shown only when HealthKit authorization hasn't been requested yet OR
    /// when a lightweight read-probe detects zero readable data (e.g. revoked in Settings).
    public var shouldShowSyncButton: Bool {
        guard isHealthDataAvailable else { return false }
        switch authorizationRequestStatus {
        case .shouldRequest, .unknown:
            return true
        case .unnecessary:
            return !hasReadableHealthData
        }
    }

    public init(client: any HealthKitClientProtocol = LiveHealthKitClient()) {
        self.client = client
    }

    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?

    public func refreshIfAuthorized(workouts: [WorkoutSession], now: Date = Date()) async {
        let available = await client.isHealthDataAvailable()
        isHealthDataAvailable = available
        guard available else {
            authorizationRequestStatus = .unknown
            hasReadableHealthData = false
            clearCachedData()
            return
        }

        let status = await client.authorizationRequestStatus()
        authorizationRequestStatus = status

        // Never cold-prompt the system sheet on launch/foreground when .shouldRequest
        guard status == .unnecessary else {
            hasReadableHealthData = false
            clearCachedData()
            return
        }

        await performDataRefresh(workouts: workouts, now: now)
    }

    @discardableResult
    public func requestAuthorizationAndRefresh(
        workouts: [WorkoutSession],
        now: Date = Date()
    ) async -> HealthKitSyncAttemptResult {
        let available = await client.isHealthDataAvailable()
        isHealthDataAvailable = available
        guard available else {
            return .unavailable
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            try await client.requestReadAuthorization()
        } catch {
            if Self.isEntitlementError(error) {
                onDiagnostic?(.warning, "healthkit.warning", "HealthKit missing entitlement: \(error.localizedDescription)", #fileID, #line)
                return .missingEntitlement
            }
            onDiagnostic?(.error, "healthkit.error", "HealthKit authorization failed: \(error.localizedDescription)", #fileID, #line)
            return .failed(error.localizedDescription)
        }

        authorizationRequestStatus = await client.authorizationRequestStatus()
        await performDataRefresh(workouts: workouts, now: now)

        if hasReadableHealthData {
            return .synced
        }
        return .needsSettingsPermission
    }

    public static func isEntitlementError(_ error: Error) -> Bool {
        let message = "\(error.localizedDescription) \(String(describing: error))".lowercased()
        return message.contains("com.apple.developer.healthkit") || message.contains("entitlement")
    }

    public func refreshWorkoutMetrics(for session: WorkoutSession) async -> WorkoutHealthMetrics? {
        guard await client.isHealthDataAvailable() else { return nil }
        let status = await client.authorizationRequestStatus()
        guard status == .unnecessary else { return nil }

        if let metrics = await client.fetchWorkoutMetrics(for: session) {
            workoutMetricsByID[session.id] = metrics
            hasReadableHealthData = true
            return metrics
        }
        return nil
    }

    public func ensureDailyHistory(daysBack: Int, now: Date = Date()) async {
        guard isHealthDataAvailable, authorizationRequestStatus == .unnecessary else { return }
        let targetDays = max(7, daysBack)
        guard targetDays > loadedHistoryDays || dailyHistoryByDateKey.isEmpty else { return }

        let history = await client.fetchDailyHistory(daysBack: targetDays, now: now)
        for snap in history {
            dailyHistoryByDateKey[snap.dateKey] = snap
        }
        if !history.isEmpty {
            loadedHistoryDays = max(loadedHistoryDays, targetDays)
        }
    }

    private func clearCachedData() {
        todaySnapshot = HealthKitDailySnapshot()
        dailyHistoryByDateKey = [:]
        bodyMeasurements = HealthKitBodyMeasurements()
        workoutMetricsByID = [:]
        loadedHistoryDays = 0
    }

    private func performDataRefresh(workouts: [WorkoutSession], now: Date) async {
        if let existing = activeRefreshTask {
            await existing.value
            return
        }
        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            await self.executeDataRefresh(workouts: workouts, now: now)
        }
        activeRefreshTask = task
        await task.value
        if activeRefreshTask == task {
            activeRefreshTask = nil
        }
    }

    private func executeDataRefresh(workouts: [WorkoutSession], now: Date) async {
        isSyncing = true
        defer { isSyncing = false }

        let payload = await client.fetchSyncPayload(workouts: workouts, now: now)
        if payload.hadDatabaseAccessError {
            return
        }

        if !payload.hasReadableData {
            hasReadableHealthData = false
            clearCachedData()
            return
        }

        todaySnapshot = payload.todaySnapshot
        dailyHistoryByDateKey[payload.todaySnapshot.dateKey] = payload.todaySnapshot
        bodyMeasurements = payload.bodyMeasurements
        for (id, metrics) in payload.workoutMetrics {
            workoutMetricsByID[id] = metrics
        }
        hasReadableHealthData = true
        lastRefreshedAt = now

        let daysToFetch = max(7, loadedHistoryDays)
        let recentHistory = await client.fetchDailyHistory(daysBack: daysToFetch, now: now)
        for snap in recentHistory {
            dailyHistoryByDateKey[snap.dateKey] = snap
        }
        if !recentHistory.isEmpty {
            loadedHistoryDays = max(loadedHistoryDays, daysToFetch)
        }
    }
}
