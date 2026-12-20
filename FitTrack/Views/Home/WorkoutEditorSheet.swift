import SwiftUI

public enum WorkoutDurationComponents: Sendable {
    public static func from(seconds: Int) -> (hours: Int, minutes: Int, seconds: Int) {
        let clamped = max(0, seconds)
        let maxSupported = (12 * 3600) + (59 * 60) + 59
        let bounded = min(clamped, maxSupported)
        let hours = bounded / 3600
        let minutes = (bounded % 3600) / 60
        let secs = bounded % 60
        return (hours, minutes, secs)
    }

    public static func totalSeconds(hours: Int, minutes: Int, seconds: Int) -> Int {
        let h = max(0, min(12, hours))
        let m = max(0, min(59, minutes))
        let s = max(0, min(59, seconds))
        return h * 3600 + m * 60 + s
    }

    public static func formatted(hours: Int, minutes: Int, seconds: Int, locale: Locale = AppLocalization.currentLocale) -> String {
        let h = max(0, min(12, hours))
        let m = max(0, min(59, minutes))
        let s = max(0, min(59, seconds))
        let hUnit = L10n.string("h_unit", locale: locale) == "h_unit" ? "h" : L10n.string("h_unit", locale: locale)
        let mUnit = L10n.string("m_unit", locale: locale) == "m_unit" ? "m" : L10n.string("m_unit", locale: locale)
        let sUnit = L10n.string("s_unit", locale: locale) == "s_unit" ? "s" : L10n.string("s_unit", locale: locale)
        if h > 0 {
            return String(format: "%d\(hUnit) %02d\(mUnit) %02d\(sUnit)", h, m, s)
        }
        if m > 0 {
            return String(format: "%d\(mUnit) %02d\(sUnit)", m, s)
        }
        return "\(s)\(sUnit)"
    }
}

private struct SwapExerciseTarget: Identifiable {
    let id: String
}

public struct WorkoutEditorSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var draft: WorkoutSession
    @State private var selectedDate: Date
    @State private var durationHours: Int
    @State private var durationMinutes: Int
    @State private var durationSeconds: Int
    @State private var isDurationExpanded: Bool = false
    @State private var showAddExercisePicker: Bool = false
    @State private var swapTarget: SwapExerciseTarget?
    @State private var showReorderSheet: Bool = false

    private let isNew: Bool
    private let onSave: (WorkoutSession) -> Void

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    public init(session: WorkoutSession, isNew: Bool, onSave: @escaping (WorkoutSession) -> Void) {
        _draft = State(initialValue: session)
        _selectedDate = State(initialValue: DateKey.parse(session.date))
        let parts = WorkoutDurationComponents.from(seconds: max(1, session.durationSec))
        _durationHours = State(initialValue: parts.hours)
        _durationMinutes = State(initialValue: parts.minutes)
        _durationSeconds = State(initialValue: parts.seconds)
        self.isNew = isNew
        self.onSave = onSave
    }

    public var body: some View {
        ResponsiveLayoutReader { sheetLayout in
            NavigationStack {
                ScrollView(.vertical) {
                    VStack(spacing: 14) {
                        sessionDetailsCard

                        ForEach(draft.exercises) { exLog in
                            exerciseCard(exLog: exLog, sheetLayout: sheetLayout)
                        }

                        Button {
                            showAddExercisePicker = true
                        } label: {
                            Label("Add Exercise", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .responsivePageContainer(
                        sheetLayout,
                        topPadding: sheetLayout.isCompactHeight ? 8 : 14,
                        bottomPadding: 28
                    )
                }
                .softTopAndBottomScrollEdgeEffect()
                .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
                .navigationTitle(isNew ? "Add Workout" : "Edit Workout")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ModalCloseButton("Cancel") { dismiss() }
                    }
                    if draft.exercises.count > 1 {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showReorderSheet = true
                            } label: {
                                Label("Reorder", systemImage: "arrow.up.arrow.down")
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        ModalConfirmButton("Save") {
                            saveDraft()
                        }
                        .disabled(draft.exercises.allSatisfy(\.sets.isEmpty))
                    }
                }
                .sheet(isPresented: $showAddExercisePicker) {
                    ExercisePickerSheet { def in
                        appendExercise(def)
                    }
                }
                .sheet(item: $swapTarget) { target in
                    let currentDef = exerciseMap[draft.exercises.first(where: { $0.id == target.id })?.exerciseId ?? ""]
                    ExercisePickerSheet(
                        title: "Replace Exercise",
                        initialFilter: currentDef?.muscleGroup,
                        selectionActionTitle: "Replace Exercise"
                    ) { def in
                        swapExercise(exLogID: target.id, to: def)
                    }
                }
                .sheet(isPresented: $showReorderSheet) {
                    ReorderExercisesSheet(exercises: draft.exercises) { reordered in
                        draft.exercises = reordered
                    }
                }
            }
        }
    }

    // MARK: - Session Details

    private var sessionDetailsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Session Details")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            TextField("Workout Title", text: $draft.title)
                .font(.system(size: 17, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            DatePicker("Date", selection: $selectedDate, displayedComponents: .date)
                .font(.subheadline.weight(.semibold))

            Divider()

            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    isDurationExpanded.toggle()
                }
            } label: {
                HStack {
                    Text("Duration")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Text(
                        WorkoutDurationComponents.formatted(
                            hours: durationHours,
                            minutes: durationMinutes,
                            seconds: durationSeconds
                        )
                    )
                    .roundedNumeric(size: 14, weight: .bold)
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.electricBlue.opacity(0.12))
                    .clipShape(Capsule())

                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isDurationExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    durationWheelColumn(title: L10n.string("Hours"), range: 0...12, selection: $durationHours, unit: L10n.string("h_unit") == "h_unit" ? "h" : L10n.string("h_unit"))
                    durationWheelColumn(title: L10n.string("Min"), range: 0...59, selection: $durationMinutes, unit: L10n.string("m_unit") == "m_unit" ? "m" : L10n.string("m_unit"))
                    durationWheelColumn(title: L10n.string("Sec"), range: 0...59, selection: $durationSeconds, unit: L10n.string("s_unit") == "s_unit" ? "s" : L10n.string("s_unit"))
                }
                .padding(.top, 8)
                .frame(height: 152, alignment: .top)
            }
            .frame(height: isDurationExpanded ? 152 : 0, alignment: .top)
            .clipped()
            .allowsHitTesting(isDurationExpanded)
            .accessibilityHidden(!isDurationExpanded)
        }
        .fitTrackCard(padding: 16)
    }

    private func durationWheelColumn(
        title: String,
        range: ClosedRange<Int>,
        selection: Binding<Int>,
        unit: String
    ) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            Picker(title, selection: selection) {
                ForEach(range, id: \.self) { val in
                    Text("\(val)\(unit)")
                        .nativeNumeric(.subheadline, weight: .semibold)
                        .tag(val)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 126)
            .clipped()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Exercise Card

    @ViewBuilder
    private func exerciseCard(exLog: WorkoutExerciseLog, sheetLayout: ResponsiveLayout) -> some View {
        let def = exerciseMap[exLog.exerciseId]
        let kind = def?.kind ?? .strength
        let isWide = sheetLayout.activeWorkoutCardWidth >= ResponsiveLayout.wideSetRowCardThreshold
        let groups = SetGrouping.buildGroups(from: exLog.sets)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: kind == .cardio ? "figure.run" : "dumbbell.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .frame(width: 36, height: 36)
                    .background(AppTheme.electricBlue.opacity(0.12))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? exLog.exerciseId)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if def?.isUnilateral == true {
                            Text("×2 vol")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }

                    Text("\(def?.muscleGroup.localizedName ?? L10n.string("Strength")) · \(ExerciseLocalization.localizedEquipment(def?.equipment ?? "Gym"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    swapTarget = SwapExerciseTarget(id: exLog.id)
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Change exercise")

                Button(role: .destructive) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        draft.exercises.removeAll { $0.id == exLog.id }
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(width: 32, height: 32)
                        .background(Color.red.opacity(0.10))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove exercise")
            }

            if let note = exLog.note, !note.isEmpty {
                TextField(
                    "Note",
                    text: Binding(
                        get: { exLog.note ?? "" },
                        set: { newVal in
                            if let idx = draft.exercises.firstIndex(where: { $0.id == exLog.id }) {
                                draft.exercises[idx].note = newVal
                            }
                        }
                    )
                )
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Column Header aligned with 1-line SetRowView (no Previous or Done columns)
            HStack(spacing: isWide ? SetRowMetrics.wideSpacing : SetRowMetrics.compactSpacing) {
                Text("Set")
                    .frame(width: isWide ? SetRowMetrics.wideBadgeWidth : SetRowMetrics.compactBadgeWidth)

                if kind != .reps {
                    Text(kind == .cardio ? "Dist (\(dUnit.rawValue))" : "Weight (\(wUnit.rawValue))")
                        .frame(maxWidth: .infinity)
                }

                Text(kind == .cardio ? "Time" : "Reps")
                    .frame(maxWidth: .infinity)

                Text("RPE")
                    .frame(maxWidth: .infinity)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, isWide ? SetRowMetrics.wideHorizontalPadding : SetRowMetrics.compactHorizontalPadding)

            // Grouped Set Rows (connected Drop Sets, Failure, Warm-up, Superset)
            let isTreadmill = CardioMetricsEngine.supportsTreadmillMetrics(for: def)
            ForEach(groups) { group in
                SetGroupContainerView(group: group) { item in
                    let estCal = isTreadmill
                        ? CardioMetricsEngine.estimateSet(
                            item.workoutSet,
                            exercise: def,
                            explicitGait: exLog.cardioGait,
                            biometrics: store.resolvedBiometrics()
                        )?.estimatedActiveKcal
                        : CardioMetricsEngine.estimateCaloriesForCardioSet(
                            item.workoutSet,
                            exercise: def,
                            explicitGait: exLog.cardioGait,
                            biometrics: store.resolvedBiometrics()
                        )
                    SetRowView(
                        set: item.workoutSet,
                        index: item.index,
                        workingNumber: item.workingNumber,
                        kind: kind,
                        prevSet: nil,
                        canDropSet: item.canDropSet,
                        canDeleteSet: exLog.sets.count > 1,
                        isWide: isWide,
                        showPreviousColumn: false,
                        showCompletionButton: false,
                        showInlineUnits: true,
                        useInlineRPEMenu: true,
                        supportsTreadmillMetrics: isTreadmill,
                        estimatedCaloriesPlaceholder: estCal,
                        unitPreferences: store.unitPreferences,
                        onUpdate: { updated in
                            updateSet(exLogID: exLog.id, setID: item.workoutSet.id, with: updated)
                        },
                        onToggleComplete: { _ in },
                        onDelete: {
                            deleteSet(exLogID: exLog.id, setID: item.workoutSet.id)
                        }
                    )
                }
            }

            if isTreadmill, let ei = draft.exercises.firstIndex(where: { $0.id == exLog.id }) {
                let estSteps = CardioMetricsEngine.totalEstimatedSteps(
                    in: draft.exercises[ei],
                    exercise: def,
                    biometrics: store.resolvedBiometrics()
                )
                HStack(spacing: 8) {
                    Image(systemName: "shoeprints.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.skyAccent)
                    Text(estSteps > 0 ? "~\(UnitConverter.formatInteger(Double(estSteps))) steps" : "Est. steps")
                        .nativeNumeric(.caption, weight: .semibold)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle(
                        "Add to Daily Steps",
                        isOn: Binding(
                            get: { draft.exercises[ei].countTowardDailySteps ?? false },
                            set: { draft.exercises[ei].countTowardDailySteps = $0 }
                        )
                    )
                    .labelsHidden()
                    .tint(AppTheme.skyAccent)
                    Text("Daily Steps")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                appendSet(to: exLog.id, kind: kind)
            } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .fitTrackCard(padding: 16)
    }

    // MARK: - Mutations & Save

    private func updateSet(exLogID: String, setID: String, with updated: WorkoutSet) {
        guard let ei = draft.exercises.firstIndex(where: { $0.id == exLogID }),
              let si = draft.exercises[ei].sets.firstIndex(where: { $0.id == setID }) else { return }
        var copy = updated
        copy.completed = true
        draft.exercises[ei].sets[si] = copy
    }

    private func deleteSet(exLogID: String, setID: String) {
        guard let ei = draft.exercises.firstIndex(where: { $0.id == exLogID }) else { return }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
            draft.exercises[ei].sets.removeAll { $0.id == setID }
        }
    }

    private func appendSet(to exLogID: String, kind: ExerciseKind) {
        guard let ei = draft.exercises.firstIndex(where: { $0.id == exLogID }) else { return }
        let last = draft.exercises[ei].sets.last
        let newSet = WorkoutSet(
            id: "s_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
            weightKg: last?.weightKg ?? (kind == .strength ? 20 : 0),
            reps: last?.reps ?? 10,
            distanceKm: last?.distanceKm,
            durationSec: last?.durationSec,
            rpe: last?.rpe,
            setType: .normal,
            completed: true,
            inclinePercent: kind == .cardio ? last?.inclinePercent : nil
        )
        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
            draft.exercises[ei].sets.append(newSet)
        }
    }

    private func appendExercise(_ def: ExerciseDefinition) {
        let sets = store.buildPreFilledSets(for: def).map { s -> WorkoutSet in
            var copy = s
            copy.completed = true
            return copy
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            draft.exercises.append(
                WorkoutExerciseLog(
                    id: "we_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                    exerciseId: def.id,
                    sets: sets,
                    countTowardDailySteps: CardioMetricsEngine.defaultsToOffBodyTreadmill(for: def) ? true : nil
                )
            )
        }
    }

    private func swapExercise(exLogID: String, to def: ExerciseDefinition) {
        guard let ei = draft.exercises.firstIndex(where: { $0.id == exLogID }) else { return }
        draft.exercises[ei].exerciseId = def.id
    }

    private func saveDraft() {
        var cleaned = draft
        cleaned.date = DateKey.format(selectedDate)
        cleaned.durationSec = max(
            1,
            WorkoutDurationComponents.totalSeconds(
                hours: durationHours,
                minutes: durationMinutes,
                seconds: durationSeconds
            )
        )
        cleaned.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.string("Workout Session")
            : draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let exMap = Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
        let biometrics = store.resolvedBiometrics()
        let custom = store.hasCustomHeightAndWeight()

        cleaned.exercises = draft.exercises.compactMap { ex in
            guard !ex.sets.isEmpty else { return nil }
            var copy = ex
            let def = exMap[ex.exerciseId]
            let isTreadmill = CardioMetricsEngine.supportsTreadmillMetrics(for: def)
            copy.sets = ex.sets.map { s in
                var sc = s
                sc.completed = true
                if isTreadmill {
                    sc.estimatedSteps = CardioMetricsEngine.estimateSet(
                        sc,
                        exercise: def,
                        explicitGait: ex.cardioGait,
                        biometrics: biometrics,
                        hasCustomHeight: custom.hasHeight,
                        hasCustomWeight: custom.hasWeight
                    )?.steps
                } else {
                    sc.estimatedSteps = nil
                }
                return sc
            }
            return copy
        }
        onSave(cleaned)
        dismiss()
    }
}
