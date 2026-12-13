import Foundation
import SwiftUI

// MARK: - Effort Feedback

public enum WorkoutEffortFeedback: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case veryEasy
    case easy
    case normal
    case hard
    case veryHard

    public var id: String { rawValue }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .veryEasy: return L10n.string("Very Easy", locale: locale)
        case .easy: return L10n.string("Easy", locale: locale)
        case .normal: return L10n.string("Just Right", locale: locale)
        case .hard: return L10n.string("Hard", locale: locale)
        case .veryHard: return L10n.string("Very Hard", locale: locale)
        }
    }

    public var iconName: String {
        switch self {
        case .veryEasy: return "wind"
        case .easy: return "hand.thumbsup.fill"
        case .normal: return "checkmark.seal.fill"
        case .hard: return "flame.fill"
        case .veryHard: return "bolt.fill"
        }
    }

    public var accentColor: Color {
        switch self {
        case .veryEasy: return AppTheme.tealCyan
        case .easy: return AppTheme.skyAccent
        case .normal: return AppTheme.electricBlue
        case .hard: return Color(hex: 0xF59E0B)
        case .veryHard: return AppTheme.coralOrange
        }
    }

    public func trainerPrompt(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .veryHard:
            return L10n.string("That was a heavy push—great grit finishing it. Want me to dial back your next session so recovery stays strong?", locale: locale)
        case .hard:
            return L10n.string("Tough session—you still showed up and got it done. Want me to ease up your next workout?", locale: locale)
        case .normal:
            return L10n.string("Right in the sweet spot! Ready to stay locked in at this pace or nudge weights forward slightly?", locale: locale)
        case .easy:
            return L10n.string("Strong work with energy to spare! Want to level up your next session for steady progress?", locale: locale)
        case .veryEasy:
            return L10n.string("You cruised through that one! Ready to turn up the challenge next time?", locale: locale)
        }
    }

    public var suggestedActions: [CoachAdjustmentAction] {
        switch self {
        case .veryHard, .hard:
            return [.increaseRest, .reduceWeight, .reduceReps, .reduceSets, .keepAsIs]
        case .normal:
            return [.keepAsIs, .increaseWeight]
        case .easy, .veryEasy:
            return [.increaseWeight, .increaseSets, .shortenRest, .keepAsIs]
        }
    }
}

// MARK: - Adjustment Actions

public enum CoachAdjustmentAction: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case increaseRest
    case reduceWeight
    case reduceReps
    case reduceSets
    case increaseWeight
    case increaseSets
    case shortenRest
    case keepAsIs

    public var id: String { rawValue }

    public func localizedTitle(
        for feedback: WorkoutEffortFeedback? = nil,
        locale: Locale = AppLocalization.currentLocale
    ) -> String {
        switch self {
        case .increaseRest:
            return L10n.string("More rest between sets", locale: locale)
        case .reduceWeight:
            return L10n.string("Lighter starting weights", locale: locale)
        case .reduceReps:
            return L10n.string("Slightly fewer reps", locale: locale)
        case .reduceSets:
            return L10n.string("Trim total volume", locale: locale)
        case .increaseWeight:
            if feedback == .normal {
                return L10n.string("Small weight nudge", locale: locale)
            }
            return L10n.string("Bump starting weights", locale: locale)
        case .increaseSets:
            return L10n.string("Add a set on main lifts", locale: locale)
        case .shortenRest:
            return L10n.string("Tighter rest pace", locale: locale)
        case .keepAsIs:
            switch feedback {
            case .hard, .veryHard:
                return L10n.string("Just an off day — keep plan", locale: locale)
            case .normal:
                return L10n.string("Keep current pace", locale: locale)
            case .easy, .veryEasy:
                return L10n.string("Keep steady for now", locale: locale)
            case nil:
                return L10n.string("Keep current plan", locale: locale)
            }
        }
    }

    public func localizedBadge(locale: Locale = AppLocalization.currentLocale) -> String? {
        switch self {
        case .increaseRest: return L10n.string("+30s rest", locale: locale)
        case .reduceWeight: return L10n.string("-5% weight", locale: locale)
        case .reduceReps: return L10n.string("-2 reps", locale: locale)
        case .reduceSets: return L10n.string("-1 set", locale: locale)
        case .increaseWeight: return L10n.string("+5% weight", locale: locale)
        case .increaseSets: return L10n.string("+1 set", locale: locale)
        case .shortenRest: return L10n.string("-15s rest", locale: locale)
        case .keepAsIs: return nil
        }
    }

    public var iconName: String {
        switch self {
        case .increaseRest: return "timer"
        case .reduceWeight: return "arrow.down.circle.fill"
        case .reduceReps: return "minus.circle.fill"
        case .reduceSets: return "rectangle.stack.badge.minus"
        case .increaseWeight: return "arrow.up.circle.fill"
        case .increaseSets: return "rectangle.stack.badge.plus"
        case .shortenRest: return "bolt.circle.fill"
        case .keepAsIs: return "checkmark.circle.fill"
        }
    }
}

// MARK: - Adjustment Profile & Clamped Math

public struct CoachAdjustmentProfile: Codable, Equatable, Hashable, Sendable {
    public var restDeltaSec: Int
    public var weightScale: Double
    public var repDelta: Int
    public var setDelta: Int
    public var mainLiftSetDelta: Int
    public var updatedAt: Date?

    public static let baseline = CoachAdjustmentProfile()

    public init(
        restDeltaSec: Int = 0,
        weightScale: Double = 1.0,
        repDelta: Int = 0,
        setDelta: Int = 0,
        mainLiftSetDelta: Int = 0,
        updatedAt: Date? = nil
    ) {
        self.restDeltaSec = min(90, max(-60, restDeltaSec))
        let safeScale = weightScale.isFinite ? weightScale : 1.0
        self.weightScale = min(1.20, max(0.80, (safeScale * 100.0).rounded() / 100.0))
        self.repDelta = min(4, max(-4, repDelta))
        self.setDelta = min(2, max(-2, setDelta))
        self.mainLiftSetDelta = min(2, max(0, mainLiftSetDelta))
        self.updatedAt = updatedAt
    }

    public var isBaseline: Bool {
        restDeltaSec == 0
            && abs(weightScale - 1.0) < 0.001
            && repDelta == 0
            && setDelta == 0
            && mainLiftSetDelta == 0
    }

    public func applying(_ action: CoachAdjustmentAction, now: Date = Date()) -> CoachAdjustmentProfile {
        if action == .keepAsIs {
            return self
        }
        var next = self
        next.updatedAt = now
        switch action {
        case .increaseRest:
            next.restDeltaSec = min(90, max(-60, next.restDeltaSec + 30))
        case .shortenRest:
            next.restDeltaSec = min(90, max(-60, next.restDeltaSec - 15))
        case .reduceWeight:
            next.weightScale = min(1.20, max(0.80, ((next.weightScale - 0.05) * 100.0).rounded() / 100.0))
        case .increaseWeight:
            next.weightScale = min(1.20, max(0.80, ((next.weightScale + 0.05) * 100.0).rounded() / 100.0))
        case .reduceReps:
            next.repDelta = min(4, max(-4, next.repDelta - 2))
        case .reduceSets:
            if next.mainLiftSetDelta > 0 {
                next.mainLiftSetDelta -= 1
            } else {
                next.setDelta = min(2, max(-2, next.setDelta - 1))
            }
        case .increaseSets:
            if next.setDelta < 0 {
                next.setDelta += 1
            } else {
                next.mainLiftSetDelta = min(2, max(0, next.mainLiftSetDelta + 1))
            }
        case .keepAsIs:
            break
        }
        return next
    }

    public func merged(with override: CoachAdjustmentProfile?) -> CoachAdjustmentProfile {
        guard let override else { return self }
        let combinedScale = ((weightScale * override.weightScale) * 100.0).rounded() / 100.0
        return CoachAdjustmentProfile(
            restDeltaSec: restDeltaSec + override.restDeltaSec,
            weightScale: combinedScale,
            repDelta: repDelta + override.repDelta,
            setDelta: setDelta + override.setDelta,
            mainLiftSetDelta: mainLiftSetDelta + override.mainLiftSetDelta,
            updatedAt: override.updatedAt ?? updatedAt
        )
    }

    public func adjustedRestSec(baseRestSec: Int, kind: ExerciseKind) -> Int {
        if kind == .cardio && baseRestSec == 0 {
            return 0
        }
        if baseRestSec <= 0 {
            return 0
        }
        return min(240, max(30, baseRestSec + restDeltaSec))
    }

    public func adjustedSetCount(baseSets: Int, kind: ExerciseKind, isMainLift: Bool) -> Int {
        let safeBase = max(1, baseSets)
        if kind == .cardio {
            return safeBase
        }
        let delta = setDelta + (isMainLift ? mainLiftSetDelta : 0)
        return min(6, max(1, safeBase + delta))
    }

    public func adjustedWeightKg(
        baseWeightKg: Double,
        kind: ExerciseKind,
        setType: SetType? = nil
    ) -> Double {
        guard kind == .strength,
              baseWeightKg.isFinite,
              baseWeightKg > 0,
              setType != .warmup,
              abs(weightScale - 1.0) >= 0.001 else {
            return baseWeightKg
        }

        let step: Double = baseWeightKg >= 40.0 ? 2.5 : 1.25
        let raw = baseWeightKg * weightScale
        var rounded = (raw / step).rounded() * step

        if weightScale < 1.0 && rounded >= baseWeightKg {
            rounded = baseWeightKg - step
        } else if weightScale > 1.0 && rounded <= baseWeightKg {
            rounded = baseWeightKg + step
        }

        let minFloor: Double = min(baseWeightKg, step)
        return ((max(minFloor, rounded)) * 100.0).rounded() / 100.0
    }

    public func adjustedReps(
        baseReps: Int,
        kind: ExerciseKind,
        setType: SetType? = nil
    ) -> Int {
        guard kind != .cardio,
              setType != .warmup,
              repDelta != 0 else {
            return max(1, baseReps)
        }
        return max(1, baseReps + repDelta)
    }

    public func activeSummaryChips(locale: Locale = AppLocalization.currentLocale) -> [String] {
        var chips: [String] = []
        if restDeltaSec > 0 {
            chips.append(L10n.format("+%llds rest", locale: locale, restDeltaSec))
        } else if restDeltaSec < 0 {
            chips.append(L10n.format("%llds rest", locale: locale, restDeltaSec))
        }

        if abs(weightScale - 1.0) >= 0.001 {
            let pct = Int(((weightScale - 1.0) * 100.0).rounded())
            if pct > 0 {
                chips.append(L10n.format("+%lld%% weight", locale: locale, pct))
            } else if pct < 0 {
                chips.append(L10n.format("%lld%% weight", locale: locale, pct))
            }
        }

        if repDelta > 0 {
            chips.append(L10n.format("+%lld reps", locale: locale, repDelta))
        } else if repDelta < 0 {
            chips.append(L10n.format("%lld reps", locale: locale, repDelta))
        }

        if setDelta > 0 {
            if setDelta == 1 {
                chips.append(L10n.format("+%lld set", locale: locale, setDelta))
            } else {
                chips.append(L10n.format("+%lld sets", locale: locale, setDelta))
            }
        } else if setDelta < 0 {
            if setDelta == -1 {
                chips.append(L10n.format("%lld set", locale: locale, setDelta))
            } else {
                chips.append(L10n.format("%lld sets", locale: locale, setDelta))
            }
        }

        if mainLiftSetDelta > 0 {
            if mainLiftSetDelta == 1 {
                chips.append(L10n.format("+%lld main lift set", locale: locale, mainLiftSetDelta))
            } else {
                chips.append(L10n.format("+%lld main lift sets", locale: locale, mainLiftSetDelta))
            }
        }

        return chips
    }
}

// MARK: - Check-In History & Program Coach State

public struct WorkoutCoachCheckIn: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String { sessionId }
    public var sessionId: String
    public var programId: String?
    public var programDayId: String?
    public var feedback: WorkoutEffortFeedback
    public var action: CoachAdjustmentAction
    public var previousProfile: CoachAdjustmentProfile?
    public var createdAt: Date

    public init(
        sessionId: String,
        programId: String? = nil,
        programDayId: String? = nil,
        feedback: WorkoutEffortFeedback,
        action: CoachAdjustmentAction,
        previousProfile: CoachAdjustmentProfile? = nil,
        createdAt: Date = Date()
    ) {
        self.sessionId = sessionId
        self.programId = programId
        self.programDayId = programDayId
        self.feedback = feedback
        self.action = action
        self.previousProfile = previousProfile
        self.createdAt = createdAt
    }
}

public struct ProgramCoachState: Codable, Equatable, Hashable, Sendable {
    public var programProfiles: [String: CoachAdjustmentProfile]
    public var dayOverrides: [String: CoachAdjustmentProfile]
    public var checkIns: [WorkoutCoachCheckIn]

    public static let empty = ProgramCoachState()
    public static let maxCheckInHistory = 50

    public init(
        programProfiles: [String: CoachAdjustmentProfile] = [:],
        dayOverrides: [String: CoachAdjustmentProfile] = [:],
        checkIns: [WorkoutCoachCheckIn] = []
    ) {
        self.programProfiles = programProfiles
        self.dayOverrides = dayOverrides
        self.checkIns = checkIns
    }

    public static func dayKey(programId: String, dayId: String) -> String {
        "\(programId)::\(dayId)"
    }

    public var isEmpty: Bool {
        programProfiles.isEmpty && dayOverrides.isEmpty && checkIns.isEmpty
    }

    public func resolvedProfile(
        programId: String?,
        programDayId: String? = nil
    ) -> CoachAdjustmentProfile? {
        guard let programId else { return nil }
        let base = programProfiles[programId]
        let override = programDayId.flatMap { dayOverrides[Self.dayKey(programId: programId, dayId: $0)] }
        if base == nil && override == nil {
            return nil
        }
        let merged = (base ?? .baseline).merged(with: override)
        return merged.isBaseline ? nil : merged
    }

    public func checkIn(forSessionId sessionId: String) -> WorkoutCoachCheckIn? {
        checkIns.first { $0.sessionId == sessionId }
    }

    @discardableResult
    public mutating func recordCheckIn(
        sessionId: String,
        programId: String?,
        programDayId: String?,
        feedback: WorkoutEffortFeedback,
        action: CoachAdjustmentAction,
        now: Date = Date()
    ) -> CoachAdjustmentProfile? {
        let existingIndex = checkIns.firstIndex { $0.sessionId == sessionId }
        let priorProfile: CoachAdjustmentProfile?
        if let existingIndex {
            priorProfile = programId != nil ? (checkIns[existingIndex].previousProfile ?? .baseline) : nil
        } else if let programId {
            priorProfile = programProfiles[programId] ?? .baseline
        } else {
            priorProfile = nil
        }

        if let programId {
            let base = priorProfile ?? .baseline
            let next = base.applying(action, now: now)
            if next.isBaseline {
                programProfiles.removeValue(forKey: programId)
            } else {
                programProfiles[programId] = next
            }
        }

        let entry = WorkoutCoachCheckIn(
            sessionId: sessionId,
            programId: programId,
            programDayId: programDayId,
            feedback: feedback,
            action: action,
            previousProfile: priorProfile,
            createdAt: now
        )

        if let existingIndex {
            checkIns[existingIndex] = entry
        } else {
            checkIns.insert(entry, at: 0)
            if checkIns.count > Self.maxCheckInHistory {
                checkIns = Array(checkIns.prefix(Self.maxCheckInHistory))
            }
        }

        return programId.flatMap { programProfiles[$0] }
    }

    public mutating func resetProgram(_ programId: String) {
        programProfiles.removeValue(forKey: programId)
        let prefix = "\(programId)::"
        dayOverrides = dayOverrides.filter { !$0.key.hasPrefix(prefix) }
    }

    public func consecutiveHardSessionCount(
        forProgramId programId: String?,
        excludingSessionId: String? = nil,
        currentFeedback: WorkoutEffortFeedback? = nil
    ) -> Int {
        var count = 0
        if let currentFeedback {
            if currentFeedback == .hard || currentFeedback == .veryHard {
                count = 1
            } else {
                return 0
            }
        }

        for entry in checkIns {
            if let excludingSessionId, entry.sessionId == excludingSessionId {
                continue
            }
            if let programId, let entryProgramId = entry.programId, entryProgramId != programId {
                continue
            }
            if entry.feedback == .hard || entry.feedback == .veryHard {
                count += 1
            } else {
                break
            }
        }

        return count
    }
}

// MARK: - In-Memory Completed Session Context

public enum MidWorkoutCoachAdjustmentKind: String, Codable, Equatable, Hashable, Sendable {
    case easedOff
    case pushedHarder
}

public struct CompletedWorkoutContext: Equatable, Sendable {
    public let sessionId: String
    public let programId: String?
    public let programDayId: String?
    public let midWorkoutAdjustmentKind: MidWorkoutCoachAdjustmentKind?

    public init(
        sessionId: String,
        programId: String? = nil,
        programDayId: String? = nil,
        midWorkoutAdjustmentKind: MidWorkoutCoachAdjustmentKind? = nil
    ) {
        self.sessionId = sessionId
        self.programId = programId
        self.programDayId = programDayId
        self.midWorkoutAdjustmentKind = midWorkoutAdjustmentKind
    }
}
