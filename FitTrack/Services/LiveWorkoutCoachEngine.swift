import Foundation
import SwiftUI

// MARK: - Live Coach Prompt & Actions

public enum LiveCoachPromptID: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case restOverrun = "coach_rest_overrun"
    case highEffortEarly = "coach_high_effort_early"
    case longSession = "coach_long_session"
    case easyPace = "coach_easy_pace"

    public var id: String { rawValue }
}

public enum LiveCoachAction: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case lightenRemaining
    case trimRemainingSets
    case dropLastAccessory
    case addRestToday
    case trimToCurrentPlusOne
    case bumpRemainingWeights
    case dismissGood
    case dismissKeepAsIs
    case dismissKeepGoing
    case dismissKeepPlan

    public var id: String { rawValue }

    public var isDismissOnly: Bool {
        switch self {
        case .dismissGood, .dismissKeepAsIs, .dismissKeepGoing, .dismissKeepPlan:
            return true
        case .lightenRemaining, .trimRemainingSets, .dropLastAccessory,
             .addRestToday, .trimToCurrentPlusOne, .bumpRemainingWeights:
            return false
        }
    }

    public var iconName: String {
        switch self {
        case .lightenRemaining: return "arrow.down.circle.fill"
        case .trimRemainingSets: return "rectangle.stack.badge.minus"
        case .dropLastAccessory: return "minus.circle.fill"
        case .addRestToday: return "timer"
        case .trimToCurrentPlusOne: return "scissors"
        case .bumpRemainingWeights: return "arrow.up.circle.fill"
        case .dismissGood: return "hand.thumbsup.fill"
        case .dismissKeepAsIs: return "checkmark.circle"
        case .dismissKeepGoing: return "flame.fill"
        case .dismissKeepPlan: return "checkmark.circle"
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .lightenRemaining:
            return L10n.string("Lighten remaining (-10%)", locale: locale)
        case .trimRemainingSets:
            return L10n.string("Trim remaining sets (-1 set)", locale: locale)
        case .dropLastAccessory:
            return L10n.string("Drop last accessory", locale: locale)
        case .addRestToday:
            return L10n.string("Add +30s rest today", locale: locale)
        case .trimToCurrentPlusOne:
            return L10n.string("Trim to current + 1 exercise", locale: locale)
        case .bumpRemainingWeights:
            return L10n.string("Bump remaining weights", locale: locale)
        case .dismissGood:
            return L10n.string("I'm good", locale: locale)
        case .dismissKeepAsIs:
            return L10n.string("Keep as is", locale: locale)
        case .dismissKeepGoing:
            return L10n.string("Keep going", locale: locale)
        case .dismissKeepPlan:
            return L10n.string("Keep current plan", locale: locale)
        }
    }
}

public struct LiveCoachPrompt: Identifiable, Equatable, Hashable, Sendable {
    public let id: LiveCoachPromptID
    public let titleKey: String
    public let messageKey: String
    public let iconName: String
    public let actions: [LiveCoachAction]

    public init(
        id: LiveCoachPromptID,
        titleKey: String,
        messageKey: String,
        iconName: String,
        actions: [LiveCoachAction]
    ) {
        self.id = id
        self.titleKey = titleKey
        self.messageKey = messageKey
        self.iconName = iconName
        self.actions = actions
    }

    public var accentColor: Color {
        switch id {
        case .restOverrun: return Color(hex: 0xF59E0B)
        case .highEffortEarly: return AppTheme.coralOrange
        case .longSession: return AppTheme.electricBlue
        case .easyPace: return AppTheme.tealCyan
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(titleKey, locale: locale)
    }

    public func localizedMessage(locale: Locale = AppLocalization.currentLocale) -> String {
        L10n.string(messageKey, locale: locale)
    }
}

public struct LiveCoachActionOutcome: Equatable, Sendable {
    public let promptID: LiveCoachPromptID
    public let action: LiveCoachAction
    public let affectedCount: Int
    public let summaryText: String
    public let canUndo: Bool
    public let adjustedLiveRestTimer: Bool
    public let previousExercises: [WorkoutExerciseLog]
    public let previousAdjustmentKind: MidWorkoutCoachAdjustmentKind?

    public init(
        promptID: LiveCoachPromptID,
        action: LiveCoachAction,
        affectedCount: Int,
        summaryText: String,
        canUndo: Bool = true,
        adjustedLiveRestTimer: Bool = false,
        previousExercises: [WorkoutExerciseLog],
        previousAdjustmentKind: MidWorkoutCoachAdjustmentKind?
    ) {
        self.promptID = promptID
        self.action = action
        self.affectedCount = affectedCount
        self.summaryText = summaryText
        self.canUndo = canUndo
        self.adjustedLiveRestTimer = adjustedLiveRestTimer
        self.previousExercises = previousExercises
        self.previousAdjustmentKind = previousAdjustmentKind
    }
}

// MARK: - Pure Deterministic Trigger Engine

public enum LiveWorkoutCoachEngine: Sendable {
    public static var restOverrunThresholdSec: TimeInterval {
        ContentBundleStore.shared.aiCoachConfig?.liveCoach.restOverrunThresholdSec ?? 180
    }
    public static var longSessionBufferMinutes: Int {
        ContentBundleStore.shared.aiCoachConfig?.liveCoach.longSessionBufferMinutes ?? 20
    }
    public static var restOverrunTriggerCount: Int {
        ContentBundleStore.shared.aiCoachConfig?.liveCoach.restOverrunTriggerCount ?? 2
    }
    public static var highEffortEarlyTriggerCount: Int {
        ContentBundleStore.shared.aiCoachConfig?.liveCoach.highEffortEarlyTriggerCount ?? 2
    }
    public static var easyPaceTriggerCount: Int {
        ContentBundleStore.shared.aiCoachConfig?.liveCoach.easyPaceTriggerCount ?? 3
    }

    public static func estimatedSessionMinutes(for draft: ActiveWorkoutDraft) -> Int {
        if let est = draft.estimatedMinutes, est > 0 {
            return est
        }
        if let pid = draft.programId,
           let did = draft.programDayId,
           let (_, day) = ProgramCatalog.day(programId: pid, dayId: did) {
            return day.estimatedMinutes
        }
        return max(35, draft.exercises.count * 8)
    }

    public static func isWorkingSet(_ set: WorkoutSet, kind: ExerciseKind) -> Bool {
        kind != .cardio && set.setType != .warmup
    }

    public static func isFirstHalfOfSession(
        draft: ActiveWorkoutDraft,
        exercises: [ExerciseDefinition]
    ) -> Bool {
        let kindMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0.kind) })
        var totalWorking = 0
        var completedWorking = 0
        for ex in draft.exercises {
            let kind = kindMap[ex.exerciseId] ?? .strength
            for set in ex.sets where isWorkingSet(set, kind: kind) {
                totalWorking += 1
                if set.completed {
                    completedWorking += 1
                }
            }
        }
        guard totalWorking > 0 else { return false }
        return completedWorking <= max(2, (totalWorking + 1) / 2)
    }

    public static func trimKeptExercises(from exercises: [WorkoutExerciseLog]) -> [WorkoutExerciseLog] {
        let hasPartiallyCompleted = exercises.contains { ex in
            ex.sets.contains(where: \.completed) && ex.sets.contains(where: { !$0.completed })
        }
        var remainingUnstartedAllowed = hasPartiallyCompleted ? 1 : 2
        var kept: [WorkoutExerciseLog] = []
        for ex in exercises {
            if ex.sets.contains(where: \.completed) {
                kept.append(ex)
            } else if remainingUnstartedAllowed > 0 {
                kept.append(ex)
                remainingUnstartedAllowed -= 1
            }
        }
        return kept
    }

    public static func evaluate(
        draft: ActiveWorkoutDraft,
        exercises: [ExerciseDefinition],
        now: Date = Date()
    ) -> LiveCoachPrompt? {
        guard !draft.exercises.isEmpty else { return nil }

        let defMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        let kindMap = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0.kind) })
        var uncompletedWorkingSets = 0
        var hasRemainingWeightedStrengthSets = false
        var hasTrimmableWorkingExercise = false
        var hasExpandableRestExercise = false
        var incompleteExerciseCount = 0

        for ex in draft.exercises {
            let logPhase = draft.exercisePhasesByLogID[ex.id] ?? .main
            if logPhase != .main || (defMap[ex.exerciseId]?.isMobilityOrWarmup == true) {
                continue
            }
            let kind = kindMap[ex.exerciseId] ?? .strength
            let hasUncompleted = ex.sets.contains(where: { !$0.completed })
            if hasUncompleted {
                incompleteExerciseCount += 1
                if kind != .cardio {
                    let restVal = ex.restSec ?? 90
                    if restVal > 0 && restVal < 240 {
                        hasExpandableRestExercise = true
                    }
                }
            }

            var exWorkingCount = 0
            var exUncompletedWorking = 0
            for set in ex.sets where isWorkingSet(set, kind: kind) {
                exWorkingCount += 1
                if !set.completed {
                    uncompletedWorkingSets += 1
                    exUncompletedWorking += 1
                    if kind == .strength && set.weightKg > 0 {
                        hasRemainingWeightedStrengthSets = true
                    }
                }
            }
            if exWorkingCount >= 2 && exUncompletedWorking >= 1 {
                hasTrimmableWorkingExercise = true
            }
        }

        guard uncompletedWorkingSets > 0 else { return nil }

        let mainExercises = draft.exercises.filter {
            (draft.exercisePhasesByLogID[$0.id] ?? .main) == .main && !(defMap[$0.exerciseId]?.isMobilityOrWarmup ?? false)
        }
        let hasDroppableTrailingAccessory = mainExercises.count > 1
            && !(mainExercises.last?.sets.contains(where: \.completed) ?? true)
        let keptAfterTrim = trimKeptExercises(from: mainExercises)
        let canTrimToCurrentPlusOne = mainExercises.count > keptAfterTrim.count
        let dismissed = Set(draft.dismissedCoachPromptIDs)

        // Priority 1: Frequent Long Rest Overruns
        if !dismissed.contains(LiveCoachPromptID.restOverrun.rawValue),
           draft.restOverrunCount >= restOverrunTriggerCount {
            var actions: [LiveCoachAction] = []
            if hasRemainingWeightedStrengthSets {
                actions.append(.lightenRemaining)
            }
            if hasTrimmableWorkingExercise {
                actions.append(.trimRemainingSets)
            }
            if hasDroppableTrailingAccessory {
                actions.append(.dropLastAccessory)
            }
            if !actions.isEmpty {
                actions.append(.dismissGood)
                return LiveCoachPrompt(
                    id: .restOverrun,
                    titleKey: "Taking longer breaks?",
                    messageKey: "Looks like you're taking longer breaks today — feeling a bit off?",
                    iconName: "clock.badge.questionmark",
                    actions: actions
                )
            }
        }

        // Priority 2: High Effort Early On
        if !dismissed.contains(LiveCoachPromptID.highEffortEarly.rawValue),
           draft.highEffortEarlyCount >= highEffortEarlyTriggerCount,
           hasExpandableRestExercise,
           isFirstHalfOfSession(draft: draft, exercises: exercises) {
            return LiveCoachPrompt(
                id: .highEffortEarly,
                titleKey: "Pushing hard early",
                messageKey: "You're pushing really hard early — want a bit more recovery?",
                iconName: "flame.fill",
                actions: [.addRestToday, .dismissKeepAsIs]
            )
        }

        // Priority 3: Long Session Elapsed
        let elapsedMinutes = Int(now.timeIntervalSince(draft.startedAt) / 60.0)
        let thresholdMinutes = estimatedSessionMinutes(for: draft) + longSessionBufferMinutes
        if !dismissed.contains(LiveCoachPromptID.longSession.rawValue),
           elapsedMinutes > thresholdMinutes,
           incompleteExerciseCount >= 2,
           canTrimToCurrentPlusOne {
            return LiveCoachPrompt(
                id: .longSession,
                titleKey: "Long session so far",
                messageKey: "We've been at it for a while — want to wrap up light?",
                iconName: "hourglass",
                actions: [.trimToCurrentPlusOne, .dismissKeepGoing]
            )
        }

        // Priority 4: Breezing Through Fast
        if !dismissed.contains(LiveCoachPromptID.easyPace.rawValue),
           draft.easyPaceCount >= easyPaceTriggerCount,
           hasRemainingWeightedStrengthSets {
            return LiveCoachPrompt(
                id: .easyPace,
                titleKey: "Feeling strong today",
                messageKey: "You're flying through these sets — feeling strong today?",
                iconName: "bolt.fill",
                actions: [.bumpRemainingWeights, .dismissKeepPlan]
            )
        }

        return nil
    }
}
