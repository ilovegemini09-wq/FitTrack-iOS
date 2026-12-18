#if canImport(ActivityKit)
@preconcurrency import ActivityKit
#endif
import Foundation

public enum WorkoutLiveActivityStateBuilder: Sendable {
    public static func makeContentState(
        draft: ActiveWorkoutDraft,
        exercises: [ExerciseDefinition],
        restEndDate: Date?,
        restTotalSec: Int?,
        restExerciseName: String?,
        unitPreferences: UnitPreferences,
        locale: Locale,
        now: Date = Date()
    ) -> WorkoutActivityAttributes.ContentState {
        let exMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let languageCode = AppLocalization.isVietnamese(locale) ? "vi" : "en"

        var totalSets = 0
        var completedSets = 0
        var nextTarget: (log: WorkoutExerciseLog, def: ExerciseDefinition?, setIndex: Int, set: WorkoutSet)?

        for log in draft.exercises {
            totalSets += log.sets.count
            for (idx, item) in log.sets.enumerated() {
                if item.completed {
                    completedSets += 1
                } else if nextTarget == nil {
                    nextTarget = (log, exMap[log.exerciseId], idx, item)
                }
            }
        }

        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let workoutTitle = trimmedTitle.isEmpty ? L10n.string("Workout", locale: locale) : trimmedTitle

        let activeRestEnd: Date? = (restEndDate.map { $0 > now } ?? false) ? restEndDate : nil
        let resolvedRestTotal: Int? = activeRestEnd.map { _ in max(1, restTotalSec ?? 90) }
        let activeRestStart: Date? = {
            guard let activeRestEnd, let resolvedRestTotal else { return nil }
            return activeRestEnd.addingTimeInterval(-TimeInterval(resolvedRestTotal))
        }()

        let currentExerciseName: String
        let resolvedNextExerciseName: String
        let nextSetSummary: String
        let hasUncompletedSet: Bool

        if let nextTarget {
            hasUncompletedSet = true
            let nextExerciseTitle: String
            if let def = nextTarget.def {
                nextExerciseTitle = ExerciseLocalization.localizedName(for: def, locale: locale)
            } else {
                nextExerciseTitle = nextTarget.log.exerciseId
            }
            resolvedNextExerciseName = nextExerciseTitle

            if activeRestEnd != nil,
               let restName = restExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !restName.isEmpty {
                currentExerciseName = restName
            } else {
                currentExerciseName = nextExerciseTitle
            }

            nextSetSummary = formatSetSummary(
                set: nextTarget.set,
                setIndex: nextTarget.setIndex,
                kind: nextTarget.def?.kind ?? .strength,
                unitPreferences: unitPreferences,
                locale: locale
            )
        } else if draft.exercises.isEmpty {
            hasUncompletedSet = false
            resolvedNextExerciseName = workoutTitle
            if activeRestEnd != nil,
               let restName = restExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !restName.isEmpty {
                currentExerciseName = restName
            } else {
                currentExerciseName = workoutTitle
            }
            nextSetSummary = L10n.string("Add your first exercise", locale: locale)
        } else {
            hasUncompletedSet = false
            let fallbackDoneName: String
            if let lastLog = draft.exercises.last, let def = exMap[lastLog.exerciseId] {
                fallbackDoneName = ExerciseLocalization.localizedName(for: def, locale: locale)
            } else {
                fallbackDoneName = workoutTitle
            }
            resolvedNextExerciseName = fallbackDoneName
            if activeRestEnd != nil,
               let restName = restExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !restName.isEmpty {
                currentExerciseName = restName
            } else {
                currentExerciseName = fallbackDoneName
            }
            nextSetSummary = L10n.string("All sets logged", locale: locale)
        }

        return WorkoutActivityAttributes.ContentState(
            workoutTitle: workoutTitle,
            currentExerciseName: currentExerciseName,
            nextSetSummary: nextSetSummary,
            completedSets: completedSets,
            totalSets: totalSets,
            hasUncompletedSet: hasUncompletedSet,
            restStartDate: activeRestStart,
            restEndDate: activeRestEnd,
            restTotalSec: resolvedRestTotal,
            languageCode: languageCode,
            nextExerciseName: resolvedNextExerciseName
        )
    }

    public static func formatSetSummary(
        set: WorkoutSet,
        setIndex: Int,
        kind: ExerciseKind,
        unitPreferences: UnitPreferences,
        locale: Locale
    ) -> String {
        let badge = (set.setType ?? .normal).badgeText
        let prefix: String
        if let badge {
            prefix = L10n.format("Set %lld (%@)", locale: locale, setIndex + 1, badge)
        } else {
            prefix = L10n.format("Set %lld", locale: locale, setIndex + 1)
        }

        switch kind {
        case .strength:
            let weightText = UnitConverter.formatWeightWithUnit(set.weightKg, unit: unitPreferences.weight)
            return "\(prefix) · \(weightText) × \(max(0, set.reps))"
        case .reps:
            return "\(prefix) · \(L10n.format("%lld reps", locale: locale, max(0, set.reps)))"
        case .cardio:
            var parts: [String] = []
            if let km = set.distanceKm, km > 0 {
                parts.append(UnitConverter.formatDistanceWithUnit(km, unit: unitPreferences.distance))
            }
            if let sec = set.durationSec, sec > 0 {
                parts.append(DateKey.formatDurationMMSS(sec))
            }
            if parts.isEmpty {
                return prefix
            }
            return "\(prefix) · \(parts.joined(separator: " · "))"
        }
    }
}

@MainActor
public final class WorkoutLiveActivityManager {
    public private(set) var activeActivityID: String?
    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?

    private var lastSyncedState: WorkoutActivityAttributes.ContentState?
    private var lastSyncedStartedAt: Date?
    private var pendingDesiredPayload: (startedAt: Date, state: WorkoutActivityAttributes.ContentState)?
    private var shouldEndAll = false
    private var activeOperationTask: Task<Void, Never>?

    public init() {}

    public var areActivitiesEnabled: Bool {
        #if canImport(ActivityKit)
        return ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        return false
        #endif
    }

    public func sync(draft: ActiveWorkoutDraft?, state: WorkoutActivityAttributes.ContentState?) {
        #if canImport(ActivityKit)
        guard let draft, let state else {
            lastSyncedState = nil
            lastSyncedStartedAt = nil
            pendingDesiredPayload = nil
            shouldEndAll = true
            scheduleWorkerIfNeeded()
            return
        }

        guard areActivitiesEnabled else {
            return
        }

        if lastSyncedState == state && lastSyncedStartedAt == draft.startedAt && !shouldEndAll {
            return
        }

        lastSyncedState = state
        lastSyncedStartedAt = draft.startedAt
        shouldEndAll = false
        pendingDesiredPayload = (draft.startedAt, state)
        scheduleWorkerIfNeeded()
        #endif
    }

    private func scheduleWorkerIfNeeded() {
        guard activeOperationTask == nil else { return }
        activeOperationTask = Task { @MainActor [weak self] in
            await self?.drainPendingOperations()
        }
    }

    public func waitForPendingOperations() async {
        while let task = activeOperationTask {
            await task.value
        }
    }

    private func drainPendingOperations() async {
        defer { activeOperationTask = nil }

        #if canImport(ActivityKit)
        while shouldEndAll || pendingDesiredPayload != nil {
            if shouldEndAll {
                shouldEndAll = false
                pendingDesiredPayload = nil
                await Self.endAllActivities()
                activeActivityID = nil
                continue
            }

            guard let payload = pendingDesiredPayload else { break }
            pendingDesiredPayload = nil
            let resultID = await Self.upsertActivity(
                startedAt: payload.startedAt,
                state: payload.state,
                onDiagnostic: onDiagnostic
            )
            activeActivityID = resultID
            if resultID == nil {
                lastSyncedState = nil
                lastSyncedStartedAt = nil
            }
        }
        #endif
    }

    #if canImport(ActivityKit)
    private nonisolated static func endAllActivities() async {
        for activity in Activity<WorkoutActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func upsertActivity(
        startedAt: Date,
        state: WorkoutActivityAttributes.ContentState,
        onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?
    ) async -> String? {
        let existing = Activity<WorkoutActivityAttributes>.activities
        let content = ActivityContent(state: state, staleDate: state.restEndDate)

        if let matching = existing.first(where: {
            ($0.activityState == .active || $0.activityState == .stale)
                && abs($0.attributes.startedAt.timeIntervalSince(startedAt)) < 1.0
        }) {
            for extra in existing where extra.id != matching.id {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
            await matching.update(content)
            return matching.id
        }

        for stale in existing {
            await stale.end(nil, dismissalPolicy: .immediate)
        }
        let workoutID = "live_\(Int(startedAt.timeIntervalSince1970 * 1000))"
        let attributes = WorkoutActivityAttributes(workoutId: workoutID, startedAt: startedAt)
        do {
            let created = try Activity.request(attributes: attributes, content: content, pushType: nil)
            return created.id
        } catch {
            let message = "Live Activity request failed: \(error.localizedDescription)"
            let lineNumber = #line
            await MainActor.run {
                onDiagnostic?(.error, "liveactivity.error", message, #fileID, lineNumber)
            }
            return nil
        }
    }
    #endif
}
