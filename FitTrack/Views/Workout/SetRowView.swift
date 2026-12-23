import SwiftUI
import UIKit

public enum SetRowMetrics: Sendable {
    public static let compactSpacing: CGFloat = 6
    public static let wideSpacing: CGFloat = 8

    public static let compactBadgeWidth: CGFloat = 30
    public static let wideBadgeWidth: CGFloat = 34

    public static let compactPreviousWidth: CGFloat = 68
    public static let widePreviousMinWidth: CGFloat = 76

    public static let wideWeightOrDistanceWidth: CGFloat = 96
    public static let compactRepsWidth: CGFloat = 54
    public static let compactDurationWidth: CGFloat = 68
    public static let wideRepsOrDurationWidth: CGFloat = 78
    public static let wideRepsOnlyWidth: CGFloat = 112

    public static let wideRPEWidth: CGFloat = 82

    public static let compactInlineRepsWidth: CGFloat = 82
    public static let compactInlineDurationWidth: CGFloat = 90
    public static let compactInlineRPEWidth: CGFloat = 64
    public static let wideInlineRepsWidth: CGFloat = 110

    public static let compactCompleteSize: CGFloat = 36
    public static let wideCompleteSize: CGFloat = 38

    public static let compactHorizontalPadding: CGFloat = 8
    public static let wideHorizontalPadding: CGFloat = 10

    public static let wideMinimumInnerWidth: CGFloat =
        wideBadgeWidth
        + widePreviousMinWidth
        + wideWeightOrDistanceWidth
        + wideRepsOrDurationWidth
        + wideRPEWidth
        + wideCompleteSize
        + (wideSpacing * 5)
}

public struct SetRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let set: WorkoutSet
    public let index: Int
    public let workingNumber: Int
    public let kind: ExerciseKind
    public let prevSet: WorkoutSet?
    public let canDropSet: Bool
    public let canDeleteSet: Bool
    public let isWide: Bool
    public let showPreviousColumn: Bool
    public let showCompletionButton: Bool
    public let showInlineUnits: Bool
    public let useInlineRPEMenu: Bool
    public let supportsTreadmillMetrics: Bool
    public let estimatedCaloriesPlaceholder: Double?
    public let isLivePR: Bool
    public let isRecommended: Bool
    public let unitPreferences: UnitPreferences
    public let onUpdate: (WorkoutSet) -> Void
    public let onToggleComplete: (Bool) -> Void
    public let onDelete: () -> Void

    @State private var weightText: String
    @State private var repsText: String
    @State private var distanceText: String
    @State private var durationText: String
    @State private var inclineText: String
    @State private var speedText: String
    @State private var caloriesText: String
    @State private var isSyncingFromModel: Bool = false
    @State private var burstPhase: CGFloat = 0
    @State private var activeField: SetRowField? = nil
    @State private var responderRegistry = SetRowResponderRegistry()

    private struct RPEPillOption: Identifiable, Sendable {
        let id: String
        let label: String
        let value: Double?
    }

    private static let wideRPEOptions: [Double] = [5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10]
    private static let mobileRPEPills: [RPEPillOption] = [
        RPEPillOption(id: "none", label: "—", value: nil),
        RPEPillOption(id: "6", label: "6", value: 6),
        RPEPillOption(id: "7", label: "7", value: 7),
        RPEPillOption(id: "8", label: "8", value: 8),
        RPEPillOption(id: "9", label: "9", value: 9),
        RPEPillOption(id: "10", label: "10", value: 10),
    ]

    public init(
        set: WorkoutSet,
        index: Int,
        workingNumber: Int,
        kind: ExerciseKind,
        prevSet: WorkoutSet?,
        canDropSet: Bool,
        canDeleteSet: Bool,
        isWide: Bool = false,
        showPreviousColumn: Bool = true,
        showCompletionButton: Bool = true,
        showInlineUnits: Bool = false,
        useInlineRPEMenu: Bool = false,
        supportsTreadmillMetrics: Bool = false,
        estimatedCaloriesPlaceholder: Double? = nil,
        isLivePR: Bool = false,
        isRecommended: Bool = false,
        unitPreferences: UnitPreferences,
        onUpdate: @escaping (WorkoutSet) -> Void,
        onToggleComplete: @escaping (Bool) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.set = set
        self.index = index
        self.workingNumber = workingNumber
        self.kind = kind
        self.prevSet = prevSet
        self.canDropSet = canDropSet
        self.canDeleteSet = canDeleteSet
        self.isWide = isWide
        self.showPreviousColumn = showPreviousColumn
        self.showCompletionButton = showCompletionButton
        self.showInlineUnits = showInlineUnits
        self.useInlineRPEMenu = useInlineRPEMenu
        self.supportsTreadmillMetrics = supportsTreadmillMetrics
        self.estimatedCaloriesPlaceholder = estimatedCaloriesPlaceholder
        self.isLivePR = isLivePR
        self.isRecommended = isRecommended
        self.unitPreferences = unitPreferences
        self.onUpdate = onUpdate
        self.onToggleComplete = onToggleComplete
        self.onDelete = onDelete

        _weightText = State(initialValue: UnitConverter.formatWeightValue(set.weightKg, unit: unitPreferences.weight))
        _repsText = State(initialValue: String(set.reps))
        _distanceText = State(initialValue: UnitConverter.formatNumber(UnitConverter.displayDistance(set.distanceKm ?? 0, unit: unitPreferences.distance)))
        _durationText = State(initialValue: DurationInputFormatter.formatAdaptive(set.durationSec ?? 0))
        if let inc = set.inclinePercent, inc > 0 {
            _inclineText = State(initialValue: UnitConverter.formatNumber(inc))
        } else {
            _inclineText = State(initialValue: "")
        }
        if let spd = UnitConverter.displaySpeed(distanceKm: set.distanceKm ?? 0, durationSec: set.durationSec ?? 0, unit: unitPreferences.distance) {
            _speedText = State(initialValue: UnitConverter.formatNumber(spd))
        } else {
            _speedText = State(initialValue: "")
        }
        if let kcal = set.caloriesKcal, kcal.isFinite, kcal > 0 {
            _caloriesText = State(initialValue: String(kcal.clampedInt(min: 0, max: Int(DomainBounds.maxManualCaloriesKcal))))
        } else {
            _caloriesText = State(initialValue: "")
        }
    }

    private var setType: SetType { self.set.setType ?? .normal }

    private var badgeLabel: String {
        switch setType {
        case .normal: return "\(workingNumber)"
        case .warmup: return "W"
        case .failure: return "F"
        case .drop: return "D"
        case .superset: return "S"
        }
    }

    private var badgeForeground: Color {
        switch setType {
        case .normal: return .primary
        case .warmup: return .orange
        case .failure: return .red
        case .drop: return AppTheme.coralOrange
        case .superset: return AppTheme.adaptiveBlue(for: colorScheme)
        }
    }

    private var badgeBackground: Color {
        switch setType {
        case .normal: return AppTheme.secondarySurface(for: colorScheme)
        case .warmup: return Color.yellow.opacity(0.18)
        case .failure: return Color.red.opacity(0.15)
        case .drop: return AppTheme.coralOrange.opacity(0.15)
        case .superset: return AppTheme.electricBlue.opacity(0.15)
        }
    }

    private var badgeBorder: Color {
        switch setType {
        case .normal: return .clear
        case .warmup: return Color.yellow.opacity(0.45)
        case .failure: return Color.red.opacity(0.40)
        case .drop: return AppTheme.coralOrange.opacity(0.45)
        case .superset: return AppTheme.electricBlue.opacity(0.40)
        }
    }

    private var prBadgeForeground: Color {
        colorScheme == .dark ? Color(hex: 0xFBBF24) : Color(hex: 0xB45309)
    }

    private var prBadgeBackground: Color {
        Color(hex: 0xF59E0B).opacity(colorScheme == .dark ? 0.22 : 0.14)
    }

    private var previousDisplay: (primary: String, rpe: String?) {
        guard let prev = prevSet else { return ("—", nil) }
        let rpeText = prev.rpe.map { "RPE \(UnitConverter.formatNumber($0))" }
        switch kind {
        case .cardio:
            let dist = UnitConverter.formatNumber(UnitConverter.displayDistance(prev.distanceKm ?? 0, unit: unitPreferences.distance))
            let base = "\(dist) × \(DurationInputFormatter.formatAdaptive(prev.durationSec ?? 0))"
            if let inc = prev.inclinePercent, inc > 0 {
                return ("\(base) · \(UnitConverter.formatIncline(inc))", rpeText)
            }
            return (base, rpeText)
        case .reps:
            return (L10n.format("%lld reps", prev.reps), rpeText)
        case .strength:
            let w = UnitConverter.formatWeightValue(prev.weightKg, unit: unitPreferences.weight)
            return ("\(w) × \(prev.reps)", rpeText)
        }
    }

    public var body: some View {
        attachCardioSyncModifiers(
            attachPrimarySyncModifiers(rowContent)
        )
    }

    private var rowContent: some View {
        VStack(spacing: 8) {
            HStack(spacing: isWide ? SetRowMetrics.wideSpacing : SetRowMetrics.compactSpacing) {
                setTypeMenuButton

                if showPreviousColumn {
                    previousColumn
                }

                inputsSection

                if isWide || useInlineRPEMenu {
                    wideRPEMenu
                }

                if showCompletionButton {
                    completeButton
                }
            }

            if kind == .cardio {
                cardioExtraMetricsRow
            }

            if (isWide || useInlineRPEMenu) && showCompletionButton && set.completed && isLivePR {
                HStack {
                    livePRBadge
                    Spacer()
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }

            if !isWide && !useInlineRPEMenu {
                Divider()
                    .opacity(0.6)

                compactRPERow
            }
        }
        .padding(.horizontal, isWide ? SetRowMetrics.wideHorizontalPadding : SetRowMetrics.compactHorizontalPadding)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    showCompletionButton && set.completed
                        ? AppTheme.tealCyan.opacity(0.10)
                        : Color.primary.opacity(showCompletionButton ? 0.02 : 0.025)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    showCompletionButton && set.completed
                        ? (isLivePR ? Color(hex: 0xF59E0B).opacity(0.45) : AppTheme.tealCyan.opacity(0.35))
                        : Color.primary.opacity(showCompletionButton ? 0.05 : 0.06),
                    lineWidth: 1
                )
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: set.completed)
        .animation(.spring(response: 0.30, dampingFraction: 0.72), value: isLivePR)
    }

    private func attachPrimarySyncModifiers<Content: View>(_ content: Content) -> some View {
        content
            .onChange(of: unitPreferences) { _, newPrefs in
                syncFromModel {
                    weightText = UnitConverter.formatWeightValue(set.weightKg, unit: newPrefs.weight)
                    distanceText = UnitConverter.formatNumber(UnitConverter.displayDistance(set.distanceKm ?? 0, unit: newPrefs.distance))
                    if let spd = UnitConverter.displaySpeed(distanceKm: set.distanceKm ?? 0, durationSec: set.durationSec ?? 0, unit: newPrefs.distance) {
                        speedText = UnitConverter.formatNumber(spd)
                    } else {
                        speedText = ""
                    }
                }
            }
            .onChange(of: set.weightKg) { _, newWeight in
                let formatted = UnitConverter.formatWeightValue(newWeight, unit: unitPreferences.weight)
                let currentParsed = Double(weightText.replacingOccurrences(of: ",", with: "."))
                let expectedDisplay = UnitConverter.displayWeight(newWeight, unit: unitPreferences.weight)
                let differs = currentParsed.map { abs($0 - expectedDisplay) > 0.05 } ?? !weightText.isEmpty
                if activeField != .weight || differs {
                    if weightText != formatted {
                        syncFromModel { weightText = formatted }
                    }
                }
            }
            .onChange(of: set.reps) { _, newReps in
                let formatted = String(newReps)
                let currentParsed = Int(repsText)
                if activeField != .reps || currentParsed != newReps {
                    if repsText != formatted {
                        syncFromModel { repsText = formatted }
                    }
                }
            }
    }

    private func attachCardioSyncModifiers<Content: View>(_ content: Content) -> some View {
        content
            .onChange(of: set.distanceKm) { _, newDist in
                let displayDist = UnitConverter.displayDistance(newDist ?? 0, unit: unitPreferences.distance)
                let formatted = UnitConverter.formatNumber(displayDist)
                let currentParsed = Double(distanceText.replacingOccurrences(of: ",", with: "."))
                let differs = currentParsed.map { abs($0 - displayDist) > 0.05 } ?? !distanceText.isEmpty
                if activeField != .distance && differs && distanceText != formatted {
                    syncFromModel { distanceText = formatted }
                }
                if activeField != .speed {
                    let nextSpeed: String = if let spd = UnitConverter.displaySpeed(distanceKm: newDist ?? 0, durationSec: set.durationSec ?? 0, unit: unitPreferences.distance) {
                        UnitConverter.formatNumber(spd)
                    } else {
                        ""
                    }
                    if speedText != nextSpeed {
                        syncFromModel { speedText = nextSpeed }
                    }
                }
            }
            .onChange(of: set.durationSec) { _, newDur in
                let formatted = DurationInputFormatter.formatAdaptive(newDur ?? 0)
                if activeField != .duration && durationText != formatted {
                    syncFromModel { durationText = formatted }
                }
                if activeField != .speed {
                    let nextSpeed: String = if let spd = UnitConverter.displaySpeed(distanceKm: set.distanceKm ?? 0, durationSec: newDur ?? 0, unit: unitPreferences.distance) {
                        UnitConverter.formatNumber(spd)
                    } else {
                        ""
                    }
                    if speedText != nextSpeed {
                        syncFromModel { speedText = nextSpeed }
                    }
                }
            }
            .onChange(of: set.inclinePercent) { _, newInc in
                guard activeField != .incline else { return }
                let formatted = (newInc ?? 0) > 0 ? UnitConverter.formatNumber(newInc ?? 0) : ""
                if inclineText != formatted {
                    syncFromModel { inclineText = formatted }
                }
            }
            .onChange(of: set.caloriesKcal) { _, newCal in
                guard activeField != .calories else { return }
                let formatted = (newCal ?? 0) > 0 && (newCal ?? 0).isFinite
                    ? String((newCal ?? 0).clampedInt(min: 0, max: Int(DomainBounds.maxManualCaloriesKcal)))
                    : ""
                if caloriesText != formatted {
                    syncFromModel { caloriesText = formatted }
                }
            }
    }

    private func syncFromModel(_ apply: () -> Void) {
        isSyncingFromModel = true
        apply()
        isSyncingFromModel = false
    }

    // MARK: - Keyboard Configs & Actions

    private func keyboardConfig(for field: SetRowField) -> KeyboardBarConfig {
        switch field {
        case .weight:
            let step = unitPreferences.weight == .kg ? 2.5 : 5.0
            let stepLabel = UnitConverter.formatNumber(step)
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "w_minus", title: "-\(stepLabel)", kind: .nudge(-step)),
                    KeyboardChipAction(id: "w_plus", title: "+\(stepLabel)", kind: .nudge(step)),
                ],
                showNextButton: true,
                showLogButton: showCompletionButton
            )
        case .reps:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "r_minus", title: "-1", kind: .nudge(-1)),
                    KeyboardChipAction(id: "r_plus", title: "+1", kind: .nudge(1)),
                ],
                showNextButton: false,
                showLogButton: showCompletionButton
            )
        case .distance:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "d_minus", title: "-0.5", kind: .nudge(-0.5)),
                    KeyboardChipAction(id: "d_plus05", title: "+0.5", kind: .nudge(0.5)),
                    KeyboardChipAction(id: "d_plus1", title: "+1", kind: .nudge(1)),
                ],
                showNextButton: true,
                showLogButton: showCompletionButton
            )
        case .duration:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "t_00", title: ":00", kind: .durationDoubleZero),
                    KeyboardChipAction(id: "t_m1", title: "-1m", kind: .durationDeltaSeconds(-60)),
                    KeyboardChipAction(id: "t_p1", title: "+1m", kind: .durationDeltaSeconds(60)),
                    KeyboardChipAction(id: "t_p5", title: "+5m", kind: .durationDeltaSeconds(300)),
                ],
                showNextButton: false,
                showLogButton: showCompletionButton
            )
        case .incline:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "i_minus", title: "-0.5", kind: .nudge(-0.5)),
                    KeyboardChipAction(id: "i_plus", title: "+0.5", kind: .nudge(0.5)),
                ],
                showNextButton: false,
                showLogButton: false
            )
        case .speed:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "s_minus", title: "-0.5", kind: .nudge(-0.5)),
                    KeyboardChipAction(id: "s_plus", title: "+0.5", kind: .nudge(0.5)),
                ],
                showNextButton: false,
                showLogButton: false
            )
        case .calories:
            return KeyboardBarConfig(
                chips: [
                    KeyboardChipAction(id: "c_p50", title: "+50", kind: .nudge(50)),
                    KeyboardChipAction(id: "c_p100", title: "+100", kind: .nudge(100)),
                ],
                showNextButton: false,
                showLogButton: false
            )
        }
    }

    private func handleChipAction(_ chip: KeyboardChipAction, for field: SetRowField) {
        guard case .nudge(let delta) = chip.kind else { return }

        switch field {
        case .weight:
            let currentDisplay = UnitConverter.displayWeight(set.weightKg, unit: unitPreferences.weight)
            let nextDisplay = max(0, currentDisplay + delta)
            let canonical = UnitConverter.canonicalWeight(nextDisplay, unit: unitPreferences.weight)
                .clamped(to: 0...DomainBounds.maxWeightKg)
            var next = set
            next.weightKg = canonical
            weightText = UnitConverter.formatWeightValue(canonical, unit: unitPreferences.weight)
            onUpdate(next)

        case .reps:
            let nextReps = min(DomainBounds.maxReps, max(0, set.reps + Int(delta.rounded())))
            var next = set
            next.reps = nextReps
            repsText = String(nextReps)
            onUpdate(next)

        case .distance:
            let currentDisplay = UnitConverter.displayDistance(set.distanceKm ?? 0, unit: unitPreferences.distance)
            let nextDisplay = max(0, currentDisplay + delta)
            let canonical = UnitConverter.canonicalDistance(nextDisplay, unit: unitPreferences.distance)
                .clamped(to: 0...DomainBounds.maxDistanceKm)
            var next = set
            next.distanceKm = canonical
            distanceText = UnitConverter.formatNumber(UnitConverter.displayDistance(canonical, unit: unitPreferences.distance))
            onUpdate(next)

        case .incline:
            let nextInc = max(0, min(40, (set.inclinePercent ?? 0) + delta))
            var next = set
            next.inclinePercent = nextInc > 0 ? nextInc : nil
            inclineText = nextInc > 0 ? UnitConverter.formatNumber(nextInc) : ""
            onUpdate(next)

        case .speed:
            let currentSpd = Double(speedText.replacingOccurrences(of: ",", with: "."))
                ?? UnitConverter.displaySpeed(distanceKm: set.distanceKm ?? 0, durationSec: set.durationSec ?? 0, unit: unitPreferences.distance)
                ?? 0
            let nextSpd = max(0, currentSpd + delta)
            speedText = nextSpd > 0 ? UnitConverter.formatNumber(nextSpd) : ""
            let dur = set.durationSec ?? 0
            if nextSpd > 0 && dur > 0 {
                let derivedKm = UnitConverter.canonicalDistanceKm(
                    fromDisplaySpeed: nextSpd,
                    durationSec: dur,
                    unit: unitPreferences.distance
                )
                var next = set
                next.distanceKm = derivedKm
                syncFromModel {
                    distanceText = UnitConverter.formatNumber(
                        UnitConverter.displayDistance(derivedKm, unit: unitPreferences.distance)
                    )
                }
                onUpdate(next)
            }

        case .calories:
            let currentCal = set.caloriesKcal ?? 0
            let nextCal = max(0, min(DomainBounds.maxManualCaloriesKcal, currentCal + delta)).rounded()
            var next = set
            next.caloriesKcal = nextCal > 0 ? nextCal : nil
            caloriesText = nextCal > 0 ? String(Int(nextCal)) : ""
            onUpdate(next)

        case .duration:
            break
        }
    }

    private func handleLogOrDone(for field: SetRowField) {
        responderRegistry.resignAll()
        let isPrimaryField = (field == .weight || field == .reps || field == .distance || field == .duration)
        if showCompletionButton && isPrimaryField && !set.completed {
            triggerSetCompletion(true)
        }
    }

    private func triggerSetCompletion(_ nextCompleted: Bool) {
        if nextCompleted {
            burstPhase = 0
            withAnimation(.easeOut(duration: 0.42)) {
                burstPhase = 1.0
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                burstPhase = 0
            }
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
            onToggleComplete(nextCompleted)
        }
    }

    private func copyPreviousValues() {
        guard let prev = prevSet else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        var next = set
        switch kind {
        case .cardio:
            next.distanceKm = prev.distanceKm
            next.durationSec = prev.durationSec
            next.inclinePercent = prev.inclinePercent
            syncFromModel {
                distanceText = UnitConverter.formatNumber(UnitConverter.displayDistance(prev.distanceKm ?? 0, unit: unitPreferences.distance))
                durationText = DurationInputFormatter.formatAdaptive(prev.durationSec ?? 0)
                inclineText = (prev.inclinePercent ?? 0) > 0 ? UnitConverter.formatNumber(prev.inclinePercent ?? 0) : ""
                if let spd = UnitConverter.displaySpeed(distanceKm: prev.distanceKm ?? 0, durationSec: prev.durationSec ?? 0, unit: unitPreferences.distance) {
                    speedText = UnitConverter.formatNumber(spd)
                } else {
                    speedText = ""
                }
            }
        case .reps:
            next.reps = prev.reps
            syncFromModel {
                repsText = String(prev.reps)
            }
        case .strength:
            next.weightKg = prev.weightKg
            next.reps = prev.reps
            syncFromModel {
                weightText = UnitConverter.formatWeightValue(prev.weightKg, unit: unitPreferences.weight)
                repsText = String(prev.reps)
            }
        }
        onUpdate(next)
    }

    // MARK: - Focus Ring Surface Helpers

    private func pillBackground(for field: SetRowField) -> Color {
        activeField == field
            ? AppTheme.electricBlue.opacity(colorScheme == .dark ? 0.14 : 0.08)
            : AppTheme.secondarySurface(for: colorScheme)
    }

    private func pillBorder(for field: SetRowField) -> Color {
        activeField == field ? AppTheme.adaptiveBlue(for: colorScheme) : .clear
    }

    private func updateFocus(_ field: SetRowField, isFocused: Bool) {
        withAnimation(.easeOut(duration: 0.16)) {
            if isFocused {
                activeField = field
            } else if activeField == field {
                activeField = nil
            }
        }
    }

    // MARK: - Subviews

    private var livePRBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "trophy.fill")
                .font(.caption2.weight(.bold))
            Text("PR")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(prBadgeForeground)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(prBadgeBackground)
        .clipShape(Capsule())
        .accessibilityLabel(L10n.string("PR"))
    }

    private var setTypeMenuButton: some View {
        Menu {
            ForEach(SetType.selectableCases) { option in
                let disabled = (option == .drop && !canDropSet)
                Button {
                    var next = set
                    next.setType = option
                    onUpdate(next)
                } label: {
                    Label(
                        option.displayName,
                        systemImage: setType == option ? "checkmark" : "circle"
                    )
                }
                .disabled(disabled)
            }

            if canDeleteSet {
                Divider()
                Button("Delete Set", role: .destructive, action: onDelete)
            }
        } label: {
            Text(badgeLabel)
                .nativeNumeric(.footnote, weight: .bold)
                .foregroundStyle(badgeForeground)
                .frame(
                    width: isWide ? SetRowMetrics.wideBadgeWidth : SetRowMetrics.compactBadgeWidth,
                    height: isWide ? 40 : 36
                )
                .background(badgeBackground)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(badgeBorder, lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private var previousColumn: some View {
        let content = VStack(alignment: isWide ? .center : .leading, spacing: 1) {
            Text(previousDisplay.primary)
                .nativeNumeric(.caption, weight: .semibold)
                .foregroundStyle(prevSet != nil ? Color.secondary : Color.secondary.opacity(0.6))
                .lineLimit(1)
            if let rpe = previousDisplay.rpe {
                Text(rpe)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(
            minWidth: isWide ? SetRowMetrics.widePreviousMinWidth : SetRowMetrics.compactPreviousWidth,
            maxWidth: isWide ? .infinity : SetRowMetrics.compactPreviousWidth,
            alignment: isWide ? .center : .leading
        )

        if prevSet != nil {
            Button(action: copyPreviousValues) {
                content
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Copy previous set"))
        } else {
            content
        }
    }

    @ViewBuilder
    private var inputsSection: some View {
        let inputHeight: CGFloat = isWide ? 40 : 38
        let showSuggestedStyle = showCompletionButton && !set.completed && isRecommended

        if showInlineUnits {
            if kind == .cardio {
                HStack(spacing: 3) {
                    FastNumericField(
                        field: .distance,
                        text: $distanceText,
                        placeholder: "0",
                        mode: .decimal(maxFractionDigits: 2),
                        textAlignment: .right,
                        textStyle: .callout,
                        weight: .semibold,
                        isSuggestedValue: showSuggestedStyle,
                        keyboardConfig: keyboardConfig(for: .distance),
                        registry: responderRegistry,
                        onFocusChange: { updateFocus(.distance, isFocused: $0) },
                        onChipAction: { handleChipAction($0, for: .distance) },
                        onNext: { responderRegistry.focus(.duration) },
                        onLogOrDone: { handleLogOrDone(for: .distance) }
                    )
                    .frame(maxWidth: isWide ? 72 : .infinity, maxHeight: .infinity)
                    .onChange(of: distanceText) { _, newVal in
                        guard !isSyncingFromModel else { return }
                        let clean = newVal.replacingOccurrences(of: ",", with: ".")
                        if let d = Double(clean), d.isFinite {
                            var next = set
                            let canonical = UnitConverter.canonicalDistance(d, unit: unitPreferences.distance)
                            next.distanceKm = canonical.clamped(to: 0...DomainBounds.maxDistanceKm)
                            onUpdate(next)
                        } else if clean.isEmpty {
                            var next = set
                            next.distanceKm = 0
                            onUpdate(next)
                        }
                    }

                    Text(unitPreferences.distance.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .onTapGesture { responderRegistry.focus(.distance) }
                }
                .padding(.horizontal, isWide ? 10 : 8)
                .frame(maxWidth: .infinity, minHeight: inputHeight, maxHeight: inputHeight)
                .background(pillBackground(for: .distance))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(pillBorder(for: .distance), lineWidth: 1.5)
                )

                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .onTapGesture { responderRegistry.focus(.duration) }
                    FastNumericField(
                        field: .duration,
                        text: $durationText,
                        durationSeconds: set.durationSec ?? 0,
                        onDurationSecondsChange: { sec in
                            guard !isSyncingFromModel else { return }
                            var next = set
                            next.durationSec = sec
                            onUpdate(next)
                        },
                        placeholder: "00:00",
                        mode: .durationMMSS,
                        textAlignment: .center,
                        textStyle: .footnote,
                        weight: .bold,
                        isSuggestedValue: showSuggestedStyle,
                        keyboardConfig: keyboardConfig(for: .duration),
                        registry: responderRegistry,
                        onFocusChange: { updateFocus(.duration, isFocused: $0) },
                        onChipAction: { _ in },
                        onNext: nil,
                        onLogOrDone: { handleLogOrDone(for: .duration) }
                    )
                    .frame(maxWidth: isWide ? 72 : .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, isWide ? 10 : 8)
                .frame(maxWidth: .infinity, minHeight: inputHeight, maxHeight: inputHeight)
                .background(pillBackground(for: .duration))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(pillBorder(for: .duration), lineWidth: 1.5)
                )
            } else {
                if kind == .strength {
                    HStack(spacing: 3) {
                        FastNumericField(
                            field: .weight,
                            text: $weightText,
                            placeholder: "0",
                            mode: .decimal(maxFractionDigits: 2),
                            textAlignment: .right,
                            textStyle: .callout,
                            weight: .semibold,
                            isSuggestedValue: showSuggestedStyle,
                            keyboardConfig: keyboardConfig(for: .weight),
                            registry: responderRegistry,
                            onFocusChange: { updateFocus(.weight, isFocused: $0) },
                            onChipAction: { handleChipAction($0, for: .weight) },
                            onNext: { responderRegistry.focus(.reps) },
                            onLogOrDone: { handleLogOrDone(for: .weight) }
                        )
                        .frame(maxWidth: isWide ? 72 : .infinity, maxHeight: .infinity)
                        .onChange(of: weightText) { _, newVal in
                            guard !isSyncingFromModel else { return }
                            let clean = newVal.replacingOccurrences(of: ",", with: ".")
                            if let w = Double(clean), w.isFinite {
                                var next = set
                                let canonical = UnitConverter.canonicalWeight(w, unit: unitPreferences.weight)
                                next.weightKg = canonical.clamped(to: 0...DomainBounds.maxWeightKg)
                                onUpdate(next)
                            } else if clean.isEmpty {
                                var next = set
                                next.weightKg = 0
                                onUpdate(next)
                            }
                        }

                        Text(unitPreferences.weight.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .onTapGesture { responderRegistry.focus(.weight) }
                    }
                    .padding(.horizontal, isWide ? 10 : 8)
                    .frame(maxWidth: .infinity, minHeight: inputHeight, maxHeight: inputHeight)
                    .background(pillBackground(for: .weight))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(pillBorder(for: .weight), lineWidth: 1.5)
                    )
                }

                HStack(spacing: 3) {
                    FastNumericField(
                        field: .reps,
                        text: $repsText,
                        placeholder: "0",
                        mode: .integer,
                        textAlignment: .right,
                        textStyle: .callout,
                        weight: .semibold,
                        isSuggestedValue: showSuggestedStyle,
                        keyboardConfig: keyboardConfig(for: .reps),
                        registry: responderRegistry,
                        onFocusChange: { updateFocus(.reps, isFocused: $0) },
                        onChipAction: { handleChipAction($0, for: .reps) },
                        onNext: nil,
                        onLogOrDone: { handleLogOrDone(for: .reps) }
                    )
                    .frame(maxWidth: isWide ? 72 : .infinity, maxHeight: .infinity)
                    .onChange(of: repsText) { _, newVal in
                        guard !isSyncingFromModel else { return }
                        if let r = Int(newVal) {
                            var next = set
                            next.reps = min(DomainBounds.maxReps, max(0, r))
                            onUpdate(next)
                        } else if newVal.isEmpty {
                            var next = set
                            next.reps = 0
                            onUpdate(next)
                        }
                    }

                    Text("reps")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .onTapGesture { responderRegistry.focus(.reps) }
                }
                .padding(.horizontal, isWide ? 10 : 8)
                .frame(maxWidth: .infinity, minHeight: inputHeight, maxHeight: inputHeight)
                .background(pillBackground(for: .reps))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(pillBorder(for: .reps), lineWidth: 1.5)
                )
            }
        } else if kind == .cardio {
            FastNumericField(
                field: .distance,
                text: $distanceText,
                placeholder: "0",
                mode: .decimal(maxFractionDigits: 2),
                textAlignment: .center,
                textStyle: .callout,
                weight: .semibold,
                isSuggestedValue: showSuggestedStyle,
                keyboardConfig: keyboardConfig(for: .distance),
                registry: responderRegistry,
                onFocusChange: { updateFocus(.distance, isFocused: $0) },
                onChipAction: { handleChipAction($0, for: .distance) },
                onNext: { responderRegistry.focus(.duration) },
                onLogOrDone: { handleLogOrDone(for: .distance) }
            )
            .padding(.horizontal, 4)
            .frame(maxWidth: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : .infinity)
            .frame(width: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : nil, height: inputHeight)
            .background(pillBackground(for: .distance))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(pillBorder(for: .distance), lineWidth: 1.5)
            )
            .onChange(of: distanceText) { _, newVal in
                guard !isSyncingFromModel else { return }
                let clean = newVal.replacingOccurrences(of: ",", with: ".")
                if let d = Double(clean), d.isFinite {
                    var next = set
                    next.distanceKm = UnitConverter.canonicalDistance(d, unit: unitPreferences.distance)
                    onUpdate(next)
                } else if clean.isEmpty {
                    var next = set
                    next.distanceKm = 0
                    onUpdate(next)
                }
            }

            FastNumericField(
                field: .duration,
                text: $durationText,
                durationSeconds: set.durationSec ?? 0,
                onDurationSecondsChange: { sec in
                    guard !isSyncingFromModel else { return }
                    var next = set
                    next.durationSec = sec
                    onUpdate(next)
                },
                placeholder: "00:00",
                mode: .durationMMSS,
                textAlignment: .center,
                textStyle: .footnote,
                weight: .bold,
                isSuggestedValue: showSuggestedStyle,
                keyboardConfig: keyboardConfig(for: .duration),
                registry: responderRegistry,
                onFocusChange: { updateFocus(.duration, isFocused: $0) },
                onChipAction: { _ in },
                onNext: nil,
                onLogOrDone: { handleLogOrDone(for: .duration) }
            )
            .padding(.horizontal, 4)
            .frame(
                width: isWide ? SetRowMetrics.wideRepsOrDurationWidth : SetRowMetrics.compactDurationWidth,
                height: inputHeight
            )
            .background(pillBackground(for: .duration))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(pillBorder(for: .duration), lineWidth: 1.5)
            )
        } else {
            if kind == .strength {
                FastNumericField(
                    field: .weight,
                    text: $weightText,
                    placeholder: "0",
                    mode: .decimal(maxFractionDigits: 2),
                    textAlignment: .center,
                    textStyle: .callout,
                    weight: .semibold,
                    isSuggestedValue: showSuggestedStyle,
                    keyboardConfig: keyboardConfig(for: .weight),
                    registry: responderRegistry,
                    onFocusChange: { updateFocus(.weight, isFocused: $0) },
                    onChipAction: { handleChipAction($0, for: .weight) },
                    onNext: { responderRegistry.focus(.reps) },
                    onLogOrDone: { handleLogOrDone(for: .weight) }
                )
                .padding(.horizontal, 4)
                .frame(maxWidth: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : .infinity)
                .frame(width: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : nil, height: inputHeight)
                .background(pillBackground(for: .weight))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(pillBorder(for: .weight), lineWidth: 1.5)
                )
                .onChange(of: weightText) { _, newVal in
                    guard !isSyncingFromModel else { return }
                    let clean = newVal.replacingOccurrences(of: ",", with: ".")
                    if let w = Double(clean), w.isFinite {
                        var next = set
                        next.weightKg = UnitConverter.canonicalWeight(w, unit: unitPreferences.weight)
                        onUpdate(next)
                    } else if clean.isEmpty {
                        var next = set
                        next.weightKg = 0
                        onUpdate(next)
                    }
                }
            }

            FastNumericField(
                field: .reps,
                text: $repsText,
                placeholder: "0",
                mode: .integer,
                textAlignment: .center,
                textStyle: .callout,
                weight: .semibold,
                isSuggestedValue: showSuggestedStyle,
                keyboardConfig: keyboardConfig(for: .reps),
                registry: responderRegistry,
                onFocusChange: { updateFocus(.reps, isFocused: $0) },
                onChipAction: { handleChipAction($0, for: .reps) },
                onNext: nil,
                onLogOrDone: { handleLogOrDone(for: .reps) }
            )
            .padding(.horizontal, 4)
            .frame(
                maxWidth: kind == .reps
                    ? (isWide ? SetRowMetrics.wideRepsOnlyWidth : .infinity)
                    : (isWide ? SetRowMetrics.wideRepsOrDurationWidth : SetRowMetrics.compactRepsWidth)
            )
            .frame(
                width: isWide
                    ? (kind == .reps ? SetRowMetrics.wideRepsOnlyWidth : SetRowMetrics.wideRepsOrDurationWidth)
                    : (kind == .reps ? nil : SetRowMetrics.compactRepsWidth),
                height: inputHeight
            )
            .background(pillBackground(for: .reps))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(pillBorder(for: .reps), lineWidth: 1.5)
            )
            .onChange(of: repsText) { _, newVal in
                guard !isSyncingFromModel else { return }
                if let r = Int(newVal) {
                    var next = set
                    next.reps = max(0, r)
                    onUpdate(next)
                } else if newVal.isEmpty {
                    var next = set
                    next.reps = 0
                    onUpdate(next)
                }
            }
        }
    }

    private var wideRPEMenu: some View {
        Menu {
            Button {
                var next = set
                next.rpe = nil
                onUpdate(next)
            } label: {
                Label("— (Clear)", systemImage: set.rpe == nil ? "checkmark" : "circle")
            }

            Divider()

            ForEach(Self.wideRPEOptions, id: \.self) { val in
                Button {
                    var next = set
                    next.rpe = val
                    onUpdate(next)
                } label: {
                    Label(
                        UnitConverter.formatNumber(val),
                        systemImage: set.rpe == val ? "checkmark" : "circle"
                    )
                }
            }
        } label: {
            HStack(spacing: 4) {
                Spacer(minLength: useInlineRPEMenu ? 2 : 4)
                Text(set.rpe.map { UnitConverter.formatNumber($0) } ?? "—")
                    .nativeNumeric(.footnote, weight: .bold)
                    .foregroundStyle(set.rpe != nil ? Color.primary : Color.secondary)
                if useInlineRPEMenu {
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                } else {
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, isWide ? 8 : 6)
            .frame(
                maxWidth: useInlineRPEMenu ? .infinity : SetRowMetrics.wideRPEWidth,
                minHeight: isWide ? 40 : 38,
                maxHeight: isWide ? 40 : 38
            )
            .frame(width: useInlineRPEMenu ? nil : SetRowMetrics.wideRPEWidth)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .accessibilityLabel("RPE")
    }

    private var completeButton: some View {
        let size: CGFloat = isWide ? SetRowMetrics.wideCompleteSize : SetRowMetrics.compactCompleteSize
        let ringColor: Color = isLivePR ? Color(hex: 0xF59E0B) : AppTheme.tealCyan
        return Button {
            responderRegistry.resignAll()
            let nextCompleted = !set.completed
            triggerSetCompletion(nextCompleted)
        } label: {
            ZStack {
                if burstPhase > 0 {
                    Circle()
                        .stroke(ringColor.opacity(Double(1.0 - burstPhase) * 0.78), lineWidth: 2.5)
                        .frame(width: size, height: size)
                        .scaleEffect(0.75 + (burstPhase * 0.80))
                        .allowsHitTesting(false)
                }
                Image(systemName: "checkmark")
                    .font(.callout.weight(.bold))
                    .foregroundStyle(set.completed ? Color.white : Color.secondary)
                    .symbolEffect(.bounce, value: set.completed)
                    .frame(width: size, height: size)
                    .background(set.completed ? AppTheme.tealCyan : AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Circle())
                    .scaleEffect(set.completed ? 1.04 : 1.0)
            }
        }
        .buttonStyle(.liquidGlassIcon)
        .sensoryFeedback(.success, trigger: isLivePR && set.completed) { _, isNowPR in isNowPR }
        .accessibilityLabel(set.completed ? L10n.string("Mark set incomplete") : L10n.string("Mark set complete"))
    }

    @ViewBuilder
    private var cardioExtraMetricsRow: some View {
        let pillHeight: CGFloat = 34
        let calPlaceholder: String = {
            if let est = estimatedCaloriesPlaceholder, est.isFinite, est > 0 {
                return "~\(est.clampedInt(min: 0, max: Int(DomainBounds.maxManualCaloriesKcal)))"
            }
            return "0"
        }()

        HStack(spacing: 6) {
            if supportsTreadmillMetrics {
                // Incline (%)
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .onTapGesture { responderRegistry.focus(.incline) }
                    FastNumericField(
                        field: .incline,
                        text: $inclineText,
                        placeholder: "0",
                        mode: .decimal(maxFractionDigits: 1),
                        textAlignment: .right,
                        textStyle: .caption1,
                        weight: .semibold,
                        restoreIfEmpty: false,
                        keyboardConfig: keyboardConfig(for: .incline),
                        registry: responderRegistry,
                        onFocusChange: { updateFocus(.incline, isFocused: $0) },
                        onChipAction: { handleChipAction($0, for: .incline) },
                        onNext: nil,
                        onLogOrDone: { handleLogOrDone(for: .incline) }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: inclineText) { _, newVal in
                        guard !isSyncingFromModel else { return }
                        let clean = newVal.replacingOccurrences(of: ",", with: ".")
                        var next = set
                        if let inc = Double(clean), inc.isFinite {
                            next.inclinePercent = max(0, min(40, inc))
                        } else if clean.isEmpty {
                            next.inclinePercent = nil
                        }
                        onUpdate(next)
                    }
                    Text("%")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .onTapGesture { responderRegistry.focus(.incline) }
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: pillHeight, maxHeight: pillHeight)
                .background(pillBackground(for: .incline))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(pillBorder(for: .incline), lineWidth: 1.5)
                )
                .accessibilityLabel(L10n.string("Incline percent"))

                // Speed (km/h or mph) — bidirectionally synced with Distance & Time
                HStack(spacing: 3) {
                    Image(systemName: "speedometer")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .onTapGesture { responderRegistry.focus(.speed) }
                    FastNumericField(
                        field: .speed,
                        text: $speedText,
                        placeholder: "0",
                        mode: .decimal(maxFractionDigits: 1),
                        textAlignment: .right,
                        textStyle: .caption1,
                        weight: .semibold,
                        restoreIfEmpty: false,
                        keyboardConfig: keyboardConfig(for: .speed),
                        registry: responderRegistry,
                        onFocusChange: { updateFocus(.speed, isFocused: $0) },
                        onChipAction: { handleChipAction($0, for: .speed) },
                        onNext: nil,
                        onLogOrDone: { handleLogOrDone(for: .speed) }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: speedText) { _, newVal in
                        guard !isSyncingFromModel, activeField == .speed else { return }
                        let clean = newVal.replacingOccurrences(of: ",", with: ".")
                        let dur = set.durationSec ?? 0
                        if let spd = Double(clean), spd.isFinite, spd > 0, dur > 0 {
                            let derivedKm = UnitConverter.canonicalDistanceKm(
                                fromDisplaySpeed: spd,
                                durationSec: dur,
                                unit: unitPreferences.distance
                            )
                            var next = set
                            next.distanceKm = derivedKm
                            syncFromModel {
                                distanceText = UnitConverter.formatNumber(
                                    UnitConverter.displayDistance(derivedKm, unit: unitPreferences.distance)
                                )
                            }
                            onUpdate(next)
                        }
                    }
                    Text(UnitConverter.speedUnitLabel(for: unitPreferences.distance))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .onTapGesture { responderRegistry.focus(.speed) }
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: pillHeight, maxHeight: pillHeight)
                .background(pillBackground(for: .speed))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(pillBorder(for: .speed), lineWidth: 1.5)
                )
                .accessibilityLabel(L10n.string("Speed"))
            }

            // Calories (kcal)
            HStack(spacing: 3) {
                Image(systemName: "flame.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.coralOrange)
                    .onTapGesture { responderRegistry.focus(.calories) }
                FastNumericField(
                    field: .calories,
                    text: $caloriesText,
                    placeholder: calPlaceholder,
                    mode: .integer,
                    textAlignment: .right,
                    textStyle: .caption1,
                    weight: .semibold,
                    restoreIfEmpty: false,
                    keyboardConfig: keyboardConfig(for: .calories),
                    registry: responderRegistry,
                    onFocusChange: { updateFocus(.calories, isFocused: $0) },
                    onChipAction: { handleChipAction($0, for: .calories) },
                    onNext: nil,
                    onLogOrDone: { handleLogOrDone(for: .calories) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: caloriesText) { _, newVal in
                    guard !isSyncingFromModel else { return }
                    let clean = newVal.replacingOccurrences(of: ",", with: ".")
                    var next = set
                    if let kcal = Double(clean), kcal.isFinite, kcal > 0 {
                        next.caloriesKcal = kcal.clamped(to: 0...DomainBounds.maxManualCaloriesKcal).rounded()
                    } else if clean.isEmpty {
                        next.caloriesKcal = nil
                    }
                    onUpdate(next)
                }
                Text("kcal")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .onTapGesture { responderRegistry.focus(.calories) }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: pillHeight, maxHeight: pillHeight)
            .background(pillBackground(for: .calories))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(pillBorder(for: .calories), lineWidth: 1.5)
            )
            .accessibilityLabel(L10n.string("Calories"))
        }
    }

    private var compactRPERow: some View {
        HStack(spacing: 5) {
            if showCompletionButton && set.completed && isLivePR {
                livePRBadge
                    .transition(.scale(scale: 0.78).combined(with: .opacity))
            }

            Text("RPE")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer()

            ForEach(Self.mobileRPEPills) { option in
                rpePillButton(option)
            }
        }
    }

    private func rpePillButton(_ option: RPEPillOption) -> some View {
        let selected: Bool
        if let val = option.value {
            selected = self.set.rpe.map { Int($0.rounded()) } == Int(val)
        } else {
            selected = self.set.rpe == nil
        }

        return Button {
            var next = self.set
            next.rpe = option.value
            onUpdate(next)
        } label: {
            Text(option.label)
                .nativeNumeric(.caption, weight: .semibold)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(minWidth: 28, minHeight: 26, maxHeight: 26)
                .padding(.horizontal, 4)
                .background(selected ? AppTheme.electricBlue : AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.liquidGlassPill)
    }
}

public struct SetGroupContainerView<RowContent: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    public let group: SetDisplayGroup
    private let rowContent: (SetDisplayItem) -> RowContent

    public init(
        group: SetDisplayGroup,
        @ViewBuilder rowContent: @escaping (SetDisplayItem) -> RowContent
    ) {
        self.group = group
        self.rowContent = rowContent
    }

    public var body: some View {
        if group.hasDrops {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Drop Set · No rest")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.coralOrange)
                    Spacer()
                    if group.parentType == .failure {
                        Text("Failure")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.red)
                    } else if group.parentType == .superset {
                        Text("Superset")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                }
                .padding(.horizontal, 4)

                ForEach(group.items) { item in
                    rowContent(item)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.coralOrange.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppTheme.coralOrange.opacity(0.45), lineWidth: 1)
            )
        } else if group.parentType == .warmup {
            VStack(alignment: .leading, spacing: 4) {
                Text("Warm-up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 4)
                if let item = group.items.first {
                    rowContent(item)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.yellow.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.yellow.opacity(0.45), lineWidth: 1)
            )
        } else if group.parentType == .failure {
            VStack(alignment: .leading, spacing: 4) {
                Text("Failure")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 4)
                if let item = group.items.first {
                    rowContent(item)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.red.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.red.opacity(0.42), lineWidth: 1)
            )
        } else if group.parentType == .superset {
            VStack(alignment: .leading, spacing: 4) {
                Text("Superset")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .padding(.horizontal, 4)
                if let item = group.items.first {
                    rowContent(item)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.electricBlue.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppTheme.electricBlue.opacity(0.42), lineWidth: 1)
            )
        } else if let item = group.items.first {
            rowContent(item)
        }
    }
}
