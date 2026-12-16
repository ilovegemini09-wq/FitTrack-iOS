import Foundation

public struct AppDataMergeStats: Equatable, Sendable {
    public var addedLocalCount: Int = 0
    public var addedRemoteCount: Int = 0
    public var deletedCount: Int = 0
    public var conflictCount: Int = 0
    public var modifyBeatDeleteCount: Int = 0

    public init(
        addedLocalCount: Int = 0,
        addedRemoteCount: Int = 0,
        deletedCount: Int = 0,
        conflictCount: Int = 0,
        modifyBeatDeleteCount: Int = 0
    ) {
        self.addedLocalCount = addedLocalCount
        self.addedRemoteCount = addedRemoteCount
        self.deletedCount = deletedCount
        self.conflictCount = conflictCount
        self.modifyBeatDeleteCount = modifyBeatDeleteCount
    }

    public var hasNonTrivialMerge: Bool {
        conflictCount > 0 || modifyBeatDeleteCount > 0 || (addedLocalCount > 0 && addedRemoteCount > 0)
    }

    mutating func merge(with other: AppDataMergeStats) {
        addedLocalCount += other.addedLocalCount
        addedRemoteCount += other.addedRemoteCount
        deletedCount += other.deletedCount
        conflictCount += other.conflictCount
        modifyBeatDeleteCount += other.modifyBeatDeleteCount
    }
}

public struct AppDataMergeResult: Equatable, Sendable {
    public let merged: AppData
    public let localChanged: Bool
    public let needsCloudPush: Bool
    public let stats: AppDataMergeStats

    public init(
        merged: AppData,
        localChanged: Bool,
        needsCloudPush: Bool,
        stats: AppDataMergeStats
    ) {
        self.merged = merged
        self.localChanged = localChanged
        self.needsCloudPush = needsCloudPush
        self.stats = stats
    }
}

public enum AppDataSyncMerger {
    public static func isEffectivelyEmpty(_ data: AppData) -> Bool {
        let defaultGoals = SeedData.createEmptyAppData().goals
        return data.workouts.isEmpty
            && data.bodyweight.isEmpty
            && data.measurements.isEmpty
            && data.exercises.allSatisfy { $0.isCustom != true }
            && data.goals == defaultGoals
    }

    public static func merge(
        base: AppData?,
        local: AppData,
        remote: AppData,
        preferLocalOnConflict: Bool,
        timestampsEqual: Bool = false,
        deletedDefaultExerciseIDs: Set<String> = []
    ) -> AppDataMergeResult {
        // Fresh-install / empty-local fast path: adopt remote directly without pushing back.
        if base == nil && isEffectivelyEmpty(local) {
            var adopted = remote
            let exMerged = SeedData.mergingMissingDefaultExercises(
                into: adopted.exercises,
                excludedIDs: deletedDefaultExerciseIDs
            )
            if exMerged.addedCount > 0 {
                adopted.exercises = exMerged.exercises
            }
            adopted = normalizedSorted(adopted)
            return AppDataMergeResult(
                merged: adopted,
                localChanged: adopted != local,
                needsCloudPush: false,
                stats: AppDataMergeStats(addedRemoteCount: adopted.workouts.count + adopted.bodyweight.count + adopted.measurements.count)
            )
        }

        var totalStats = AppDataMergeStats()

        let (mergedWorkouts, workoutStats) = mergeCollection(
            base: base?.workouts,
            local: local.workouts,
            remote: remote.workouts,
            preferLocal: preferLocalOnConflict
        ) { localItem, remoteItem, preferLocal in
            resolveWorkoutConflict(
                local: localItem,
                remote: remoteItem,
                preferLocal: preferLocal,
                timestampsEqual: timestampsEqual
            )
        }
        totalStats.merge(with: workoutStats)

        let (rawMergedBodyweight, bwStats) = mergeCollection(
            base: base?.bodyweight,
            local: local.bodyweight,
            remote: remote.bodyweight,
            preferLocal: preferLocalOnConflict
        ) { localItem, remoteItem, preferLocal in
            preferLocal ? localItem : remoteItem
        }
        totalStats.merge(with: bwStats)

        let localBodyweightIDs = Set(local.bodyweight.map(\.id))
        let remoteBodyweightIDs = Set(remote.bodyweight.map(\.id))
        let mergedBodyweight = deduplicateBodyweightByDate(
            rawMergedBodyweight,
            localIDs: localBodyweightIDs,
            remoteIDs: remoteBodyweightIDs,
            preferLocal: preferLocalOnConflict
        )

        let (mergedMeasurements, measStats) = mergeCollection(
            base: base?.measurements,
            local: local.measurements,
            remote: remote.measurements,
            preferLocal: preferLocalOnConflict
        ) { localItem, remoteItem, preferLocal in
            preferLocal ? localItem : remoteItem
        }
        totalStats.merge(with: measStats)

        let (rawMergedExercises, exStats) = mergeCollection(
            base: base?.exercises,
            local: local.exercises,
            remote: remote.exercises,
            preferLocal: preferLocalOnConflict
        ) { localItem, remoteItem, preferLocal in
            preferLocal ? localItem : remoteItem
        }
        totalStats.merge(with: exStats)

        let filteredExercises = rawMergedExercises.filter { ex in
            !(SeedData.defaultExerciseIDs.contains(ex.id) && deletedDefaultExerciseIDs.contains(ex.id))
        }
        let withDefaults = SeedData.mergingMissingDefaultExercises(
            into: filteredExercises,
            excludedIDs: deletedDefaultExerciseIDs
        )

        let mergedGoals = mergeGoals(
            base: base?.goals,
            local: local.goals,
            remote: remote.goals,
            preferLocal: preferLocalOnConflict
        )

        let merged = normalizedSorted(
            AppData(
                schemaVersion: 1,
                exportedAt: local.exportedAt ?? remote.exportedAt,
                exercises: withDefaults.exercises,
                workouts: mergedWorkouts,
                bodyweight: mergedBodyweight,
                measurements: mergedMeasurements,
                goals: mergedGoals
            )
        )

        let normalizedRemote = normalizedSorted(remote)
        return AppDataMergeResult(
            merged: merged,
            localChanged: merged != local,
            needsCloudPush: merged != normalizedRemote,
            stats: totalStats
        )
    }

    // MARK: - Collection 3-Way Merge

    private static func mergeCollection<T: Identifiable & Equatable>(
        base: [T]?,
        local: [T],
        remote: [T],
        preferLocal: Bool,
        conflictResolver: (T, T, Bool) -> T
    ) -> ([T], AppDataMergeStats) where T.ID == String {
        var stats = AppDataMergeStats()
        let baseMap = base.map { Dictionary($0.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
        let localMap = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let remoteMap = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        // Preserve deterministic insertion order: local, then remote, then base.
        var orderedIDs: [String] = []
        var seenIDs = Set<String>()
        for item in local where seenIDs.insert(item.id).inserted {
            orderedIDs.append(item.id)
        }
        for item in remote where seenIDs.insert(item.id).inserted {
            orderedIDs.append(item.id)
        }
        if let base {
            for item in base where seenIDs.insert(item.id).inserted {
                orderedIDs.append(item.id)
            }
        }

        var result: [T] = []
        result.reserveCapacity(orderedIDs.count)

        for id in orderedIDs {
            let b = baseMap?[id]
            let l = localMap[id]
            let r = remoteMap[id]

            if baseMap != nil {
                switch (b, l, r) {
                case (.none, .some(let lVal), .none):
                    result.append(lVal)
                    stats.addedLocalCount += 1
                case (.none, .none, .some(let rVal)):
                    result.append(rVal)
                    stats.addedRemoteCount += 1
                case (.none, .some(let lVal), .some(let rVal)):
                    if lVal == rVal {
                        result.append(lVal)
                    } else {
                        stats.conflictCount += 1
                        result.append(conflictResolver(lVal, rVal, preferLocal))
                    }
                case (.some(let bVal), .none, .some(let rVal)):
                    if rVal == bVal {
                        stats.deletedCount += 1
                    } else {
                        // Modify beats delete so edits on another device are never silently dropped.
                        stats.modifyBeatDeleteCount += 1
                        result.append(rVal)
                    }
                case (.some(let bVal), .some(let lVal), .none):
                    if lVal == bVal {
                        stats.deletedCount += 1
                    } else {
                        stats.modifyBeatDeleteCount += 1
                        result.append(lVal)
                    }
                case (.some(let bVal), .some(let lVal), .some(let rVal)):
                    if lVal == rVal {
                        result.append(lVal)
                    } else if lVal == bVal {
                        result.append(rVal)
                    } else if rVal == bVal {
                        result.append(lVal)
                    } else {
                        stats.conflictCount += 1
                        result.append(conflictResolver(lVal, rVal, preferLocal))
                    }
                case (.some, .none, .none), (.none, .none, .none):
                    break
                }
            } else {
                // No base (first-time sign-in with local history): union all records.
                switch (l, r) {
                case (.some(let lVal), .none):
                    result.append(lVal)
                    stats.addedLocalCount += 1
                case (.none, .some(let rVal)):
                    result.append(rVal)
                    stats.addedRemoteCount += 1
                case (.some(let lVal), .some(let rVal)):
                    if lVal == rVal {
                        result.append(lVal)
                    } else {
                        stats.conflictCount += 1
                        result.append(conflictResolver(lVal, rVal, preferLocal))
                    }
                case (.none, .none):
                    break
                }
            }
        }

        return (result, stats)
    }

    // MARK: - Domain Conflict & Normalization Helpers

    private static func resolveWorkoutConflict(
        local: WorkoutSession,
        remote: WorkoutSession,
        preferLocal: Bool,
        timestampsEqual: Bool
    ) -> WorkoutSession {
        guard timestampsEqual else {
            return preferLocal ? local : remote
        }
        let localCompleted = local.exercises.reduce(0) { $0 + $1.sets.filter(\.completed).count }
        let remoteCompleted = remote.exercises.reduce(0) { $0 + $1.sets.filter(\.completed).count }
        if localCompleted != remoteCompleted {
            return localCompleted > remoteCompleted ? local : remote
        }
        let localTotalSets = local.exercises.reduce(0) { $0 + $1.sets.count }
        let remoteTotalSets = remote.exercises.reduce(0) { $0 + $1.sets.count }
        if localTotalSets != remoteTotalSets {
            return localTotalSets > remoteTotalSets ? local : remote
        }
        if local.exercises.count != remote.exercises.count {
            return local.exercises.count > remote.exercises.count ? local : remote
        }
        return preferLocal ? local : remote
    }

    private static func deduplicateBodyweightByDate(
        _ entries: [BodyweightEntry],
        localIDs: Set<String>,
        remoteIDs: Set<String>,
        preferLocal: Bool
    ) -> [BodyweightEntry] {
        var byDate: [String: BodyweightEntry] = [:]
        var orderedDates: [String] = []

        for entry in entries {
            guard let existing = byDate[entry.date] else {
                byDate[entry.date] = entry
                orderedDates.append(entry.date)
                continue
            }

            let entryIsLocal = localIDs.contains(entry.id)
            let existingIsLocal = localIDs.contains(existing.id)
            let entryIsRemote = remoteIDs.contains(entry.id)
            let existingIsRemote = remoteIDs.contains(existing.id)

            if preferLocal {
                if entryIsLocal && !existingIsLocal {
                    byDate[entry.date] = entry
                }
            } else {
                if entryIsRemote && !existingIsRemote {
                    byDate[entry.date] = entry
                }
            }
        }

        return orderedDates.compactMap { byDate[$0] }
    }

    private static func mergeGoals(
        base: UserGoals?,
        local: UserGoals,
        remote: UserGoals,
        preferLocal: Bool
    ) -> UserGoals {
        let defaultGoals = SeedData.createEmptyAppData().goals
        return UserGoals(
            weeklyWorkouts: mergeGoalField(
                base: base?.weeklyWorkouts,
                local: local.weeklyWorkouts,
                remote: remote.weeklyWorkouts,
                defaultVal: defaultGoals.weeklyWorkouts,
                preferLocal: preferLocal
            ),
            weeklyVolumeKg: mergeGoalField(
                base: base?.weeklyVolumeKg,
                local: local.weeklyVolumeKg,
                remote: remote.weeklyVolumeKg,
                defaultVal: defaultGoals.weeklyVolumeKg,
                preferLocal: preferLocal
            ),
            targetBodyweightKg: mergeGoalField(
                base: base?.targetBodyweightKg,
                local: local.targetBodyweightKg,
                remote: remote.targetBodyweightKg,
                defaultVal: defaultGoals.targetBodyweightKg,
                preferLocal: preferLocal
            ),
            startBodyweightKg: mergeGoalField(
                base: base?.startBodyweightKg,
                local: local.startBodyweightKg,
                remote: remote.startBodyweightKg,
                defaultVal: defaultGoals.startBodyweightKg,
                preferLocal: preferLocal
            )
        )
    }

    private static func mergeGoalField<T: Equatable>(
        base: T?,
        local: T,
        remote: T,
        defaultVal: T,
        preferLocal: Bool
    ) -> T {
        if let base {
            if local == remote { return local }
            if local == base { return remote }
            if remote == base { return local }
            return preferLocal ? local : remote
        } else {
            if local == remote { return local }
            if local == defaultVal && remote != defaultVal { return remote }
            if remote == defaultVal && local != defaultVal { return local }
            return preferLocal ? local : remote
        }
    }

    private static func normalizedSorted(_ data: AppData) -> AppData {
        var next = data
        next.workouts.sort {
            if $0.date != $1.date { return $0.date > $1.date }
            if $0.startedAt != $1.startedAt { return $0.startedAt > $1.startedAt }
            return $0.id < $1.id
        }
        next.bodyweight.sort {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.id < $1.id
        }
        next.measurements.sort {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.id < $1.id
        }
        return next
    }
}
