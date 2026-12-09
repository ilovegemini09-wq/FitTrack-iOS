import SwiftUI

public struct ActiveWorkoutView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @State private var showExercisePicker = false
    @State private var detailExercise: ExerciseDefinition?
    @State private var openNoteIDs: Set<String> = []
    @State private var saveWarning: String?
    @State private var confirmDiscard = false
    @Namespace private var exerciseDetailNamespace
    @Namespace private var workoutActionsNamespace

    private let restOptions = [0, 60, 90, 120, 180]

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init() {}

    public var body: some View {
        if let draft = store.activeDraft {
            ScrollView(.vertical) {
                VStack(spacing: 14) {
                    headerCard(draft: draft)

                    if let saveWarning {
                        Text(saveWarning)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if draft.exercises.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .frame(width: 52, height: 52)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Circle())
                            Text("Ready to train")
                                .font(.headline)
                            Text("Add your first exercise below. Your previous weights and reps will pre-fill automatically.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .fitTrackCard(padding: 24)
                    } else if layout.workoutExerciseColumns == 2 {
                        let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 14) {
                            ForEach(draft.exercises) { exLog in
                                exerciseCard(exLog: exLog)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }
                    } else {
                        ForEach(draft.exercises) { exLog in
                            exerciseCard(exLog: exLog)
                        }
                    }

                    // Add Exercise & Discard Buttons
                    if layout.isWide {
                        HStack(spacing: 12) {
                            addExerciseButton
                            discardWorkoutControls
                        }
                    } else {
                        addExerciseButton
                        discardWorkoutControls
                    }
                }
                .responsivePageContainer(
                    layout,
                    topPadding: layout.isCompactHeight ? 12 : 20,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: false,
                        hasRestTimer: store.restTimer.isActive,
                        usesNativeTabBar: true
                    )
                )
            }
            .softTopScrollEdgeEffect()
            .overlay(alignment: .bottom) {
                if store.restTimer.isActive {
                    RestTimerDockView(
                        restTimer: store.restTimer,
                        onAdjust: { delta in
                            store.restTimer.adjust(by: delta)
                            store.syncRestTimerMetadataToDraft()
                        },
                        onSkip: {
                            store.restTimer.clear()
                            store.syncRestTimerMetadataToDraft()
                        }
                    )
                    .frame(maxWidth: layout.isWide ? 520 : 440)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showExercisePicker) {
                ExercisePickerSheet { selectedEx in
                    store.updateActiveDraft { d in
                        d.exercises.append(
                            WorkoutExerciseLog(
                                id: "we_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                                exerciseId: selectedEx.id,
                                restSec: selectedEx.kind == .cardio ? 0 : 90,
                                sets: store.buildPreFilledSets(for: selectedEx)
                            )
                        )
                    }
                    saveWarning = nil
                }
            }
            .sheet(item: $detailExercise) { ex in
                ExerciseDetailSheet(exercise: ex)
                    .zoomSheetTransitionIfAvailable(sourceID: ex.id, in: exerciseDetailNamespace)
            }
        }
    }

    @ViewBuilder
    private var addExerciseButton: some View {
        if #available(iOS 26.0, *) {
            Button {
                showExercisePicker = true
            } label: {
                Label("Add Exercise", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: layout.isCompactHeight ? 34 : 38)
            }
            .buttonStyle(.glassProminent)
            .tint(AppTheme.electricBlue)
        } else {
            Button {
                showExercisePicker = true
            } label: {
                Label("Add Exercise", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: layout.isCompactHeight ? 44 : 48)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var discardWorkoutControls: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                if confirmDiscard {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                                confirmDiscard = false
                            }
                        } label: {
                            Text("Keep Workout")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                        }
                        .buttonStyle(.glass)
                        .glassEffectID("keepWorkout", in: workoutActionsNamespace)

                        Button {
                            store.discardActiveWorkout()
                            confirmDiscard = false
                        } label: {
                            Text("Confirm Discard")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                        .glassEffectID("discardWorkout", in: workoutActionsNamespace)
                    }
                } else {
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                            confirmDiscard = true
                        }
                    } label: {
                        Text("Discard Workout")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                    }
                    .buttonStyle(.glass)
                    .tint(.red)
                    .glassEffectID("discardWorkout", in: workoutActionsNamespace)
                }
            }
        } else if confirmDiscard {
            HStack(spacing: 10) {
                Button("Keep Workout") {
                    confirmDiscard = false
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())

                Button("Confirm Discard") {
                    store.discardActiveWorkout()
                    confirmDiscard = false
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Color.red)
                .clipShape(Capsule())
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
        } else {
            Button("Discard Workout") {
                confirmDiscard = true
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color.red.opacity(0.10))
            .clipShape(Capsule())
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func headerCard(draft: ActiveWorkoutDraft) -> some View {
        let fakeSession = WorkoutSession(
            id: "draft",
            title: draft.title,
            date: DateKey.format(Date()),
            startedAt: "",
            durationSec: 0,
            exercises: draft.exercises
        )
        let liveVol = AnalyticsEngine.computeWorkoutVolume(fakeSession, exercises: store.appData.exercises)
        let liveSets = AnalyticsEngine.computeWorkoutCompletedSets(fakeSession)

        Group {
            if layout.isWide {
                HStack(spacing: 12) {
                    TextField(
                        "Workout Title",
                        text: Binding(
                            get: { draft.title },
                            set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                        )
                    )
                    .font(.system(size: 18, weight: .bold))
                    .frame(minWidth: 140)

                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))
                        HStack(spacing: 12) {
                            compactMetricChip(
                                value: DateKey.formatDurationMMSS(elapsed),
                                label: "MIN",
                                color: AppTheme.adaptiveBlue(for: colorScheme)
                            )
                            compactMetricChip(
                                value: UnitConverter.formatInteger(UnitConverter.displayVolume(liveVol, unit: wUnit)),
                                label: wUnit.rawValue.uppercased(),
                                color: .primary
                            )
                            compactMetricChip(
                                value: "\(liveSets)",
                                label: "SETS",
                                color: AppTheme.tealCyan
                            )
                        }
                    }

                    timerToggleButton

                    finishWorkoutButton
                }
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        TextField(
                            "Workout Title",
                            text: Binding(
                                get: { draft.title },
                                set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                            )
                        )
                        .font(.system(size: 18, weight: .bold))

                        timerToggleButton

                        finishWorkoutButton
                    }

                    Divider()

                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))
                        HStack(spacing: 0) {
                            metricCell(
                                title: "Duration",
                                value: DateKey.formatDurationMMSS(elapsed),
                                unit: "MIN",
                                color: AppTheme.adaptiveBlue(for: colorScheme)
                            )
                            Divider().frame(height: 36)
                            metricCell(
                                title: "Volume",
                                value: UnitConverter.formatInteger(UnitConverter.displayVolume(liveVol, unit: wUnit)),
                                unit: wUnit.rawValue.uppercased(),
                                color: .primary
                            )
                            Divider().frame(height: 36)
                            metricCell(
                                title: "Sets",
                                value: "\(liveSets)",
                                unit: "SETS",
                                color: AppTheme.tealCyan
                            )
                        }
                    }
                }
            }
        }
        .fitTrackCard(padding: layout.isCompactHeight ? 12 : 16)
    }

    private var timerToggleButton: some View {
        Button {
            if store.restTimer.isActive {
                store.restTimer.clear()
            } else {
                store.restTimer.start(seconds: 90)
            }
            store.syncRestTimerMetadataToDraft()
        } label: {
            Image(systemName: "timer")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(store.restTimer.isActive ? AppTheme.tealCyan : .primary)
                .frame(width: 38, height: 38)
                .background(store.restTimer.isActive ? AppTheme.tealCyan.opacity(0.15) : AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var finishWorkoutButton: some View {
        Button("Finish") {
            if !store.finishActiveWorkout() {
                saveWarning = "Complete at least one set (tap the checkmark) before finishing."
            } else {
                saveWarning = nil
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(AppTheme.electricBlue)
        .clipShape(Capsule())
        .buttonStyle(.plain)
    }

    private func compactMetricChip(value: String, label: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .roundedNumeric(size: 15, weight: .bold)
                .foregroundStyle(color)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(Capsule())
    }

    private func metricCell(title: String, value: String, unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .roundedNumeric(size: 22, weight: .bold)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private func exerciseCard(exLog: WorkoutExerciseLog) -> some View {
        let def = exerciseMap[exLog.exerciseId]
        let kind = def?.kind ?? .strength
        let prevSets = AnalyticsEngine.getLastExerciseSets(workouts: store.appData.workouts, exerciseId: exLog.exerciseId)
        let showNote = openNoteIDs.contains(exLog.id) || !(exLog.note?.isEmpty ?? true)
        let isWide = layout.usesWideSetRow
        let groups = SetGrouping.buildGroups(from: exLog.sets)

        VStack(alignment: .leading, spacing: layout.isCompactHeight ? 10 : 12) {
            // Exercise Header
            HStack(alignment: .center, spacing: 10) {
                Button {
                    if let def { detailExercise = def }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: kind == .cardio ? "figure.run" : "dumbbell.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                            .frame(width: 40, height: 40)
                            .background(AppTheme.electricBlue.opacity(0.12))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(def?.name ?? exLog.exerciseId)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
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
                            Text("\(def?.muscleGroup.rawValue ?? "Strength") · \(def?.equipment ?? "Gym")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .matchedZoomSourceIfAvailable(id: exLog.exerciseId, in: exerciseDetailNamespace)

                if layout.isWide {
                    restPillButton(exLog: exLog)
                    notePillButton(exLog: exLog)
                }

                Button {
                    store.updateActiveDraft { d in
                        d.exercises.removeAll { $0.id == exLog.id }
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .matchedZoomSourceIfAvailable(id: exLog.exerciseId, in: exerciseDetailNamespace)
            }

            if !layout.isWide {
                HStack(spacing: 8) {
                    restPillButton(exLog: exLog)
                    notePillButton(exLog: exLog)
                }
            }

            if showNote {
                TextField(
                    "Add form cue or note...",
                    text: Binding(
                        get: { exLog.note ?? "" },
                        set: { newNote in
                            store.updateActiveDraft { d in
                                if let i = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                                    d.exercises[i].note = newNote
                                }
                            }
                        }
                    )
                )
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Column Header
            HStack(spacing: isWide ? SetRowMetrics.wideSpacing : SetRowMetrics.compactSpacing) {
                Text("Set")
                    .frame(width: isWide ? SetRowMetrics.wideBadgeWidth : SetRowMetrics.compactBadgeWidth)
                Text("Previous")
                    .frame(
                        minWidth: isWide ? SetRowMetrics.widePreviousMinWidth : SetRowMetrics.compactPreviousWidth,
                        maxWidth: isWide ? .infinity : SetRowMetrics.compactPreviousWidth,
                        alignment: isWide ? .center : .leading
                    )
                if kind != .reps {
                    Text(kind == .cardio ? "Dist (\(dUnit.rawValue))" : "Weight (\(wUnit.rawValue))")
                        .frame(maxWidth: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : .infinity)
                        .frame(width: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : nil)
                }
                Text(kind == .cardio ? "Time" : "Reps")
                    .frame(
                        maxWidth: kind == .reps
                            ? (isWide ? SetRowMetrics.wideRepsOnlyWidth : .infinity)
                            : (isWide ? SetRowMetrics.wideRepsOrDurationWidth : (kind == .cardio ? SetRowMetrics.compactDurationWidth : SetRowMetrics.compactRepsWidth))
                    )
                    .frame(
                        width: isWide
                            ? (kind == .reps ? SetRowMetrics.wideRepsOnlyWidth : SetRowMetrics.wideRepsOrDurationWidth)
                            : (kind == .reps ? nil : (kind == .cardio ? SetRowMetrics.compactDurationWidth : SetRowMetrics.compactRepsWidth))
                    )
                if isWide {
                    Text("RPE")
                        .frame(width: SetRowMetrics.wideRPEWidth)
                }
                Text("Done")
                    .frame(width: isWide ? SetRowMetrics.wideCompleteSize : SetRowMetrics.compactCompleteSize)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, isWide ? SetRowMetrics.wideHorizontalPadding : SetRowMetrics.compactHorizontalPadding)

            // Grouped Set Rows
            ForEach(groups) { group in
                setGroupContainer(
                    group: group,
                    exLog: exLog,
                    def: def,
                    kind: kind,
                    prevSets: prevSets,
                    isWide: isWide
                )
            }

            Button {
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                        let last = d.exercises[ei].sets.last
                        let newSet = WorkoutSet(
                            id: "set_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                            weightKg: last?.weightKg ?? (kind == .strength ? 20 : 0),
                            reps: last?.reps ?? 10,
                            distanceKm: last?.distanceKm,
                            durationSec: last?.durationSec,
                            completed: false
                        )
                        d.exercises[ei].sets.append(newSet)
                    }
                }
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

    private func restPillButton(exLog: WorkoutExerciseLog) -> some View {
        Button {
            let current = exLog.restSec ?? 0
            let idx = restOptions.firstIndex(of: current) ?? 0
            let next = restOptions[(idx + 1) % restOptions.count]
            store.updateActiveDraft { d in
                if let i = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                    d.exercises[i].restSec = next
                }
            }
        } label: {
            Label("Rest: \((exLog.restSec ?? 0) > 0 ? "\(exLog.restSec ?? 0)s" : "OFF")", systemImage: "timer")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func notePillButton(exLog: WorkoutExerciseLog) -> some View {
        Button {
            if openNoteIDs.contains(exLog.id) {
                openNoteIDs.remove(exLog.id)
            } else {
                openNoteIDs.insert(exLog.id)
            }
        } label: {
            Label("Note", systemImage: "note.text")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func setGroupContainer(
        group: SetDisplayGroup,
        exLog: WorkoutExerciseLog,
        def: ExerciseDefinition?,
        kind: ExerciseKind,
        prevSets: [WorkoutSet],
        isWide: Bool
    ) -> some View {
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
                    makeSetRow(item: item, exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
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
                makeSetRow(item: group.items[0], exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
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
                makeSetRow(item: group.items[0], exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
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
                makeSetRow(item: group.items[0], exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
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
            makeSetRow(item: item, exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
        }
    }

    private func makeSetRow(
        item: SetDisplayItem,
        exLog: WorkoutExerciseLog,
        def: ExerciseDefinition?,
        kind: ExerciseKind,
        prevSets: [WorkoutSet],
        isWide: Bool
    ) -> some View {
        let set = item.workoutSet
        let idx = item.index
        return SetRowView(
            set: set,
            index: idx,
            workingNumber: item.workingNumber,
            kind: kind,
            prevSet: idx < prevSets.count ? prevSets[idx] : nil,
            canDropSet: item.canDropSet,
            canDeleteSet: exLog.sets.count > 1,
            isWide: isWide,
            unitPreferences: store.unitPreferences,
            onUpdate: { updatedSet in
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }),
                       let si = d.exercises[ei].sets.firstIndex(where: { $0.id == set.id }) {
                        d.exercises[ei].sets[si] = updatedSet
                    }
                }
            },
            onToggleComplete: { completed in
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }),
                       let si = d.exercises[ei].sets.firstIndex(where: { $0.id == set.id }) {
                        d.exercises[ei].sets[si].completed = completed
                    }
                }
                if completed {
                    store.audioManager.impactLight()
                    store.audioManager.play(.setComplete)
                    if let rest = exLog.restSec,
                       rest > 0,
                       SetGrouping.shouldAutoStartRest(in: exLog.sets, completedIndex: idx) {
                        store.restTimer.start(seconds: rest, exerciseName: def?.name)
                        store.syncRestTimerMetadataToDraft()
                    }
                }
                saveWarning = nil
            },
            onDelete: {
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                        d.exercises[ei].sets.removeAll { $0.id == set.id }
                    }
                }
            }
        )
    }
}
