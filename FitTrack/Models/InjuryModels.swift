import Foundation
import SwiftUI

// MARK: - Anatomical Injury Areas & Safe Biomechanical Substitutions

public enum InjuryArea: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case knees
    case lowerBack
    case shoulders
    case wristsElbows
    case hipsGroin
    case anklesFeet
    case neckTraps

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = InjuryArea(rawValue: raw) ?? .knees
    }

    public var iconName: String {
        switch self {
        case .knees: return "figure.walk"
        case .lowerBack: return "figure.core.training"
        case .shoulders: return "figure.arms.open"
        case .wristsElbows: return "hand.raised.fill"
        case .hipsGroin: return "figure.flexibility"
        case .anklesFeet: return "shoeprints.fill"
        case .neckTraps: return "person.crop.circle"
        }
    }

    public var accentColor: Color {
        switch self {
        case .knees, .anklesFeet: return AppTheme.coralOrange
        case .lowerBack, .hipsGroin: return Color(hex: 0xF59E0B)
        case .shoulders, .neckTraps: return AppTheme.electricBlue
        case .wristsElbows: return AppTheme.tealCyan
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .knees: return L10n.string("Knees", locale: locale)
        case .lowerBack: return L10n.string("Lower Back & Spine", locale: locale)
        case .shoulders: return L10n.string("Shoulders & Rotator Cuff", locale: locale)
        case .wristsElbows: return L10n.string("Wrists, Elbows & Forearms", locale: locale)
        case .hipsGroin: return L10n.string("Hips & Groin", locale: locale)
        case .anklesFeet: return L10n.string("Ankles, Shins & Feet", locale: locale)
        case .neckTraps: return L10n.string("Neck & Upper Traps", locale: locale)
        }
    }

    public func localizedShortName(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .knees: return L10n.string("Knee", locale: locale)
        case .lowerBack: return L10n.string("Lower Back", locale: locale)
        case .shoulders: return L10n.string("Shoulder", locale: locale)
        case .wristsElbows: return L10n.string("Wrist & Elbow", locale: locale)
        case .hipsGroin: return L10n.string("Hip & Groin", locale: locale)
        case .anklesFeet: return L10n.string("Ankle & Foot", locale: locale)
        case .neckTraps: return L10n.string("Neck", locale: locale)
        }
    }

    public var conditionKeys: [String] {
        switch self {
        case .knees:
            return ["Runner's knee", "Meniscus", "Patellar tendonitis", "ACL recovery"]
        case .lowerBack:
            return ["Disc / sciatica", "Lumbar strain", "Sitting stiffness"]
        case .shoulders:
            return ["Impingement", "Overhead pain", "AC joint", "Swimmer's shoulder"]
        case .wristsElbows:
            return ["Tennis / golfer's elbow", "Carpal tunnel", "Wrist sprain"]
        case .hipsGroin:
            return ["Hip flexor strain", "Hip pinching (FAI)", "Adductor pull"]
        case .anklesFeet:
            return ["Ankle sprain", "Achilles tendonitis", "Plantar fasciitis", "Shin splints"]
        case .neckTraps:
            return ["Cervical strain", "Desk neck tension"]
        }
    }

    public var contraindicatedExerciseIDs: Set<String> {
        InjurySafetyEngine.contraindicatedBuiltInExerciseIDs(for: self)
    }

    public var safeReplacementCandidates: [String] {
        switch self {
        case .knees:
            return [
                "hip-thrust-machine", "hip-thrust-barbell", "glute-bridge-barbell", "glute-bridge-dumbbell",
                "romanian-deadlift-dumbbell", "seated-leg-curl", "leg-curl", "hamstring-curl",
                "hip-abduction-machine", "cable-glute-kickback", "zone2-cycling",
                "incline-treadmill-walk", "elliptical", "plank", "dead-bug", "side-plank",
            ]
        case .lowerBack:
            return [
                "chest-supported-row", "single-arm-iso-row", "lat-pulldown", "pull-up-assisted",
                "straight-arm-pulldown", "face-pull", "reverse-pec-deck",
                "leg-extension", "single-leg-leg-extension", "seated-leg-curl", "leg-curl",
                "hip-thrust-machine", "glute-bridge-dumbbell", "cable-glute-kickback", "hip-abduction-machine",
                "dead-bug", "plank", "pallof-press", "side-plank",
                "zone2-cycling", "elliptical",
            ]
        case .shoulders:
            return [
                "incline-chest-press-machine", "chest-press-machine", "bench-press-dumbbell",
                "chest-fly-machine", "lateral-raise-cable", "lateral-raise-machine",
                "face-pull", "reverse-pec-deck", "rear-delt-fly-dumbbell",
                "tricep-pushdown", "v-handle-tricep-pushdown-cable", "tricep-kickback-dumbbell",
                "push-up", "plank", "dead-bug",
            ]
        case .wristsElbows:
            return [
                "hammer-curl-cable", "hammer-curl-dumbbell", "incline-hammer-curl-dumbbell",
                "chest-fly-machine", "pec-deck", "chest-press-machine", "incline-chest-press-machine",
                "v-handle-tricep-pushdown-cable", "tricep-pushdown",
                "lateral-raise-machine", "lateral-raise-cable",
                "plank", "dead-bug", "side-plank", "pallof-press",
            ]
        case .hipsGroin:
            return [
                "glute-bridge-dumbbell", "glute-bridge-barbell", "hip-thrust-machine",
                "leg-extension", "single-leg-leg-extension", "seated-leg-curl", "leg-curl",
                "cable-glute-kickback", "hip-abduction-machine",
                "dead-bug", "plank", "pallof-press", "side-plank",
            ]
        case .anklesFeet:
            return [
                "zone2-cycling", "rowing-machine", "elliptical",
                "leg-extension", "single-leg-leg-extension", "seated-leg-curl", "leg-curl",
                "hip-thrust-machine", "glute-bridge-dumbbell", "hip-abduction-machine",
                "plank", "dead-bug", "side-plank",
            ]
        case .neckTraps:
            return [
                "chest-supported-row", "single-arm-iso-row", "face-pull", "reverse-pec-deck",
                "rear-delt-fly-dumbbell", "lat-pulldown", "straight-arm-pulldown",
                "dead-bug", "pallof-press", "plank", "side-plank",
                "leg-press", "hip-thrust-machine", "glute-bridge-dumbbell",
            ]
        }
    }
}

// MARK: - Sensitivity Mode & Recovery Timeline

public enum InjurySensitivityMode: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case avoidAggravating
    case gentleLoad

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = InjurySensitivityMode(rawValue: raw) ?? .avoidAggravating
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .avoidAggravating:
            return L10n.string("Avoid aggravating moves", locale: locale)
        case .gentleLoad:
            return L10n.string("Keep gentle / light load", locale: locale)
        }
    }

    public func localizedDescription(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .avoidAggravating:
            return L10n.string("Automatically swaps risky exercises for joint-friendly alternatives.", locale: locale)
        case .gentleLoad:
            return L10n.string("Keeps compatible exercises with slightly lighter sets, capped RPE, and a form reminder.", locale: locale)
        }
    }
}

public enum InjuryRecoveryTimeline: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case oneToTwoWeeks = "1_2_weeks"
    case threeToFourWeeks = "3_4_weeks"
    case sixToEightWeeks = "6_8_weeks"
    case ongoing = "ongoing"

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = InjuryRecoveryTimeline(rawValue: raw) ?? .threeToFourWeeks
    }

    public var estimatedDays: Int? {
        switch self {
        case .oneToTwoWeeks: return 14
        case .threeToFourWeeks: return 28
        case .sixToEightWeeks: return 56
        case .ongoing: return nil
        }
    }

    public func localizedTitle(locale: Locale = AppLocalization.currentLocale) -> String {
        switch self {
        case .oneToTwoWeeks: return L10n.string("1–2 weeks", locale: locale)
        case .threeToFourWeeks: return L10n.string("3–4 weeks", locale: locale)
        case .sixToEightWeeks: return L10n.string("6–8 weeks", locale: locale)
        case .ongoing: return L10n.string("Not sure / Ongoing", locale: locale)
        }
    }
}

// MARK: - Injury Profile

public struct InjuryProfile: Codable, Equatable, Hashable, Sendable {
    public var activeAreas: [InjuryArea]
    public var selectedConditions: [String]
    public var sensitivityMode: InjurySensitivityMode
    public var timeline: InjuryRecoveryTimeline
    public var startedAt: Date
    public var estimatedEndDate: Date?

    public static let none = InjuryProfile(startedAt: Date(timeIntervalSince1970: 0))

    public init(
        activeAreas: [InjuryArea] = [],
        selectedConditions: [String] = [],
        sensitivityMode: InjurySensitivityMode = .avoidAggravating,
        timeline: InjuryRecoveryTimeline = .threeToFourWeeks,
        startedAt: Date = Date(),
        estimatedEndDate: Date? = nil
    ) {
        self.activeAreas = activeAreas
        self.selectedConditions = selectedConditions
        self.sensitivityMode = sensitivityMode
        self.timeline = timeline
        self.startedAt = Date(timeIntervalSince1970: floor(startedAt.timeIntervalSince1970))
        self.estimatedEndDate = estimatedEndDate.map { Date(timeIntervalSince1970: floor($0.timeIntervalSince1970)) }
    }

    public static func make(
        areas: [InjuryArea],
        conditions: [String] = [],
        mode: InjurySensitivityMode = .avoidAggravating,
        timeline: InjuryRecoveryTimeline = .threeToFourWeeks,
        now: Date = Date()
    ) -> InjuryProfile {
        guard !areas.isEmpty else { return .none }
        let endDate = timeline.estimatedDays.map { Calendar(identifier: .gregorian).date(byAdding: .day, value: $0, to: now) ?? now.addingTimeInterval(TimeInterval($0) * 86400) }
        return InjuryProfile(
            activeAreas: areas,
            selectedConditions: conditions,
            sensitivityMode: mode,
            timeline: timeline,
            startedAt: now,
            estimatedEndDate: endDate
        )
    }

    public var isActive: Bool {
        !activeAreas.isEmpty
    }

    public func isRecoveryCheckInDue(now: Date = Date()) -> Bool {
        guard isActive, let estimatedEndDate else { return false }
        return now >= estimatedEndDate
    }

    public func remainingSummary(now: Date = Date(), locale: Locale = AppLocalization.currentLocale) -> String {
        guard isActive else { return "" }
        guard let end = estimatedEndDate else {
            return L10n.string("Ongoing", locale: locale)
        }
        let daysLeft = Int(ceil(end.timeIntervalSince(now) / 86400.0))
        if daysLeft <= 0 {
            return L10n.string("Check-in due", locale: locale)
        }
        if daysLeft <= 6 {
            return L10n.format("%lldd left", locale: locale, daysLeft)
        }
        let weeks = max(1, Int(ceil(Double(daysLeft) / 7.0)))
        if weeks == 1 {
            return L10n.format("%lld wk left", locale: locale, weeks)
        }
        return L10n.format("%lld wks left", locale: locale, weeks)
    }

    public func areasLabel(locale: Locale = AppLocalization.currentLocale) -> String {
        let names = activeAreas.map { $0.localizedShortName(locale: locale) }
        if names.count <= 2 {
            return names.joined(separator: " & ")
        }
        let firstTwo = names.prefix(2).joined(separator: ", ")
        return "\(firstTwo) +\(names.count - 2)"
    }

    public func shortBannerLabel(now: Date = Date(), locale: Locale = AppLocalization.currentLocale) -> String {
        guard isActive else { return "" }
        let areaText = areasLabel(locale: locale)
        let remText = remainingSummary(now: now, locale: locale)
        return L10n.format("Modified for %@ · %@", locale: locale, areaText, remText)
    }

    public func extending(byWeeks weeks: Int, now: Date = Date()) -> InjuryProfile {
        guard isActive else { return self }
        var copy = self
        let days = max(1, weeks) * 7
        copy.estimatedEndDate = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: now)
            ?? now.addingTimeInterval(TimeInterval(days) * 86400)
        if weeks <= 2 {
            copy.timeline = .oneToTwoWeeks
        } else if weeks <= 4 {
            copy.timeline = .threeToFourWeeks
        } else {
            copy.timeline = .sixToEightWeeks
        }
        return copy
    }

    public func markingOngoing() -> InjuryProfile {
        guard isActive else { return self }
        var copy = self
        copy.timeline = .ongoing
        copy.estimatedEndDate = nil
        return copy
    }
}
