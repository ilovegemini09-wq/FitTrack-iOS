import SwiftUI

public struct ActiveWorkoutView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var showExercisePicker = false
    @State private var detailExercise: ExerciseDefinition?
    @State private var openNoteIDs: Set<String> = []
    @State private var saveWarning: String?
    @State private var confirmDiscard = false

    private let restOptions = [0, 60, 90, 120, 180]

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init() {}

    public var body: some View {
        if let draft = store.activeDraft {
            ZStack(alignment: .bottom) {
                ScrollView {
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
                        } else {
                            ForEach(draft.exercises) { exLog in
                                exerciseCard(exLog: exLog)
                            }
                        }

                        // Add Exercise & Discard Buttons
                        Button {
                            showExercisePicker = true
                        } label: {
                            Label("Add Exercise", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(AppTheme.electricBlue)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if confirmDiscard {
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
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, store.restTimer.isActive ? 120 : 32)
                }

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
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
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
            }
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
                        .frame(width: 40, height: 40)
                        .background(store.restTimer.isActive ? AppTheme.tealCyan.opacity(0.15) : AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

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
                .padding(.vertical, 10)
                .background(AppTheme.electricBlue)
                .clipShape(Capsule())
                .buttonStyle(.plain)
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
        .fitTrackCard(padding: 16)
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

        VStack(alignment: .leading, spacing: 12) {
            // Exercise Header
            HStack(alignment: .top, spacing: 10) {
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
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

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
            }

            // Rest & Note pills
            HStack(spacing: 8) {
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
            HStack(spacing: 6) {
                Text("Set").frame(width: 30)
                Text("Previous").frame(width: 68, alignment: .leading)
                if kind != .reps {
                    Text(kind == .cardio ? "Dist (\(dUnit.rawValue))" : "Weight (\(wUnit.rawValue))")
                        .frame(maxWidth: .infinity)
                }
                Text(kind == .cardio ? "Time" : "Reps")
                    .frame(maxWidth: kind == .reps ? .infinity : (kind == .cardio ? 64 : 54))
                Text("Done").frame(width: 38)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)

            // Set Rows
            let workingNumbers = computeWorkingNumbers(for: exLog.sets)
            ForEach(Array(exLog.sets.enumerated()), id: \.element.id) { idx, set in
                let prevType: SetType? = idx > 0 ? (exLog.sets[idx - 1].setType ?? .normal) : nil
                let canDrop = idx > 0 && prevType != .warmup

                SetRowView(
                    set: set,
                    index: idx,
                    workingNumber: workingNumbers[idx],
                    kind: kind,
                    prevSet: idx < prevSets.count ? prevSets[idx] : nil,
                    canDropSet: canDrop,
                    canDeleteSet: exLog.sets.count > 1,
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
                        var updated = set
                        updated.completed = completed
                        store.updateActiveDraft { d in
                            if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }),
                               let si = d.exercises[ei].sets.firstIndex(where: { $0.id == set.id }) {
                                d.exercises[ei].sets[si] = updated
                            }
                        }
                        if completed {
                            store.audioManager.impactLight()
                            store.audioManager.play(.setComplete)
                            if let rest = exLog.restSec, rest > 0 {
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

    private func computeWorkingNumbers(for sets: [WorkoutSet]) -> [Int] {
        var counter = 0
        return sets.map { s in
            let t = s.setType ?? .normal
            if t == .normal || t == .failure || t == .superset {
                counter += 1
            }
            return max(1, counter)
        }
    }
}
