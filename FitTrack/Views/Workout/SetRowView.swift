import SwiftUI

public struct SetRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    public let set: WorkoutSet
    public let index: Int
    public let workingNumber: Int
    public let kind: ExerciseKind
    public let prevSet: WorkoutSet?
    public let canDropSet: Bool
    public let canDeleteSet: Bool
    public let unitPreferences: UnitPreferences
    public let onUpdate: (WorkoutSet) -> Void
    public let onToggleComplete: (Bool) -> Void
    public let onDelete: () -> Void

    @State private var weightText: String
    @State private var repsText: String
    @State private var distanceText: String
    @State private var durationText: String
    @FocusState private var focusedField: Field?

    private enum Field {
        case weight, reps, distance, duration
    }

    public init(
        set: WorkoutSet,
        index: Int,
        workingNumber: Int,
        kind: ExerciseKind,
        prevSet: WorkoutSet?,
        canDropSet: Bool,
        canDeleteSet: Bool,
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
        self.unitPreferences = unitPreferences
        self.onUpdate = onUpdate
        self.onToggleComplete = onToggleComplete
        self.onDelete = onDelete

        _weightText = State(initialValue: UnitConverter.formatWeightValue(set.weightKg, unit: unitPreferences.weight))
        _repsText = State(initialValue: String(set.reps))
        _distanceText = State(initialValue: UnitConverter.formatNumber(UnitConverter.displayDistance(set.distanceKm ?? 0, unit: unitPreferences.distance)))
        _durationText = State(initialValue: DateKey.formatDurationMMSS(set.durationSec ?? 0))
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
        case .superset: return AppTheme.electricBlue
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

    private var previousDisplay: (primary: String, rpe: String?) {
        guard let prev = prevSet else { return ("—", nil) }
        let rpeText = prev.rpe.map { "RPE \(UnitConverter.formatNumber($0))" }
        switch kind {
        case .cardio:
            let dist = UnitConverter.formatNumber(UnitConverter.displayDistance(prev.distanceKm ?? 0, unit: unitPreferences.distance))
            return ("\(dist) × \(DateKey.formatDurationMMSS(prev.durationSec ?? 0))", rpeText)
        case .reps:
            return ("\(prev.reps) reps", rpeText)
        case .strength:
            let w = UnitConverter.formatWeightValue(prev.weightKg, unit: unitPreferences.weight)
            return ("\(w) × \(prev.reps)", rpeText)
        }
    }

    public var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                // Set Type Badge Menu
                Menu {
                    ForEach(SetType.allCases) { option in
                        let disabled = (option == .drop && !canDropSet)
                        Button {
                            var next = set
                            next.setType = option
                            onUpdate(next)
                        } label: {
                            Label(
                                option == .normal ? "Normal" : option.displayName,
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
                        .roundedNumeric(size: 13, weight: .bold)
                        .foregroundStyle(badgeForeground)
                        .frame(width: 30, height: 36)
                        .background(badgeBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Previous Column
                VStack(alignment: .leading, spacing: 1) {
                    Text(previousDisplay.primary)
                        .roundedNumeric(size: 12, weight: .semibold)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let rpe = previousDisplay.rpe {
                        Text(rpe)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 68, alignment: .leading)

                // Inputs
                if kind == .cardio {
                    TextField("0", text: $distanceText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .distance)
                        .multilineTextAlignment(.center)
                        .roundedNumeric(size: 14, weight: .bold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onChange(of: distanceText) { _, newVal in
                            let clean = newVal.replacingOccurrences(of: ",", with: ".")
                            if let d = Double(clean), d.isFinite {
                                var next = set
                                next.distanceKm = UnitConverter.canonicalDistance(d, unit: unitPreferences.distance)
                                onUpdate(next)
                            }
                        }

                    TextField("mm:ss", text: $durationText)
                        .keyboardType(.numbersAndPunctuation)
                        .focused($focusedField, equals: .duration)
                        .multilineTextAlignment(.center)
                        .roundedNumeric(size: 13, weight: .bold)
                        .frame(width: 64, height: 38)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onChange(of: durationText) { _, newVal in
                            var next = set
                            next.durationSec = DateKey.parseDurationMMSS(newVal)
                            onUpdate(next)
                        }
                } else {
                    if kind == .strength {
                        TextField("0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .focused($focusedField, equals: .weight)
                            .multilineTextAlignment(.center)
                            .roundedNumeric(size: 14, weight: .bold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onChange(of: weightText) { _, newVal in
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

                    TextField("0", text: $repsText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .reps)
                        .multilineTextAlignment(.center)
                        .roundedNumeric(size: 14, weight: .bold)
                        .frame(maxWidth: kind == .reps ? .infinity : 54)
                        .frame(height: 38)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .onChange(of: repsText) { _, newVal in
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

                // Complete Check Button
                Button {
                    focusedField = nil
                    onToggleComplete(!set.completed)
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(set.completed ? .white : .secondary)
                        .frame(width: 38, height: 38)
                        .background(set.completed ? AppTheme.tealCyan : AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Mobile RPE Quick Pills
            HStack(spacing: 4) {
                Text("RPE")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach([6.0, 7.0, 8.0, 9.0, 10.0], id: \.self) { val in
                    let selected = set.rpe == val
                    Button {
                        var next = set
                        next.rpe = selected ? nil : val
                        onUpdate(next)
                    } label: {
                        Text("\(Int(val))")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(selected ? .white : .secondary)
                            .frame(width: 28, height: 22)
                            .background(selected ? AppTheme.electricBlue : AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.leading, 36)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(set.completed ? AppTheme.tealCyan.opacity(0.10) : Color.primary.opacity(0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(set.completed ? AppTheme.tealCyan.opacity(0.35) : Color.primary.opacity(0.05), lineWidth: 1)
        )
        .onChange(of: unitPreferences) { _, newPrefs in
            weightText = UnitConverter.formatWeightValue(set.weightKg, unit: newPrefs.weight)
            distanceText = UnitConverter.formatNumber(UnitConverter.displayDistance(set.distanceKm ?? 0, unit: newPrefs.distance))
        }
    }
}
