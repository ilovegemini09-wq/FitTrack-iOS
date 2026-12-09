import SwiftUI

public struct WorkoutEditorSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: WorkoutSession
    @State private var selectedDate: Date
    @State private var durationMinutes: Int
    @State private var exerciseToAddID: String

    private let isNew: Bool
    private let onSave: (WorkoutSession) -> Void

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    public init(session: WorkoutSession, isNew: Bool, onSave: @escaping (WorkoutSession) -> Void) {
        _draft = State(initialValue: session)
        _selectedDate = State(initialValue: DateKey.parse(session.date))
        _durationMinutes = State(initialValue: max(1, session.durationSec / 60))
        _exerciseToAddID = State(initialValue: session.exercises.first?.exerciseId ?? "bench-press-barbell")
        self.isNew = isNew
        self.onSave = onSave
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Session Details") {
                    TextField("Workout Title", text: $draft.title)
                    DatePicker("Date", selection: $selectedDate, displayedComponents: .date)
                    Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 5...300, step: 5)
                }

                ForEach($draft.exercises) { $exLog in
                    let def = store.appData.exercises.first(where: { $0.id == exLog.exerciseId })
                    Section {
                        Picker("Exercise", selection: $exLog.exerciseId) {
                            ForEach(store.appData.exercises) { ex in
                                Text(ex.name).tag(ex.id)
                            }
                        }

                        ForEach($exLog.sets) { $set in
                            HStack(spacing: 10) {
                                Menu {
                                    ForEach(SetType.allCases) { st in
                                        Button(st.displayName) { set.setType = st }
                                    }
                                } label: {
                                    Text(set.setType?.badgeText ?? "#")
                                        .font(.caption.weight(.bold))
                                        .frame(width: 26, height: 26)
                                        .background(Color.secondary.opacity(0.15))
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                }

                                if def?.kind == .cardio {
                                    TextField("km", value: Binding(
                                        get: { UnitConverter.displayDistance(set.distanceKm ?? 0, unit: store.unitPreferences.distance) },
                                        set: { set.distanceKm = UnitConverter.canonicalDistance($0, unit: store.unitPreferences.distance) }
                                    ), format: .number)
                                    .keyboardType(.decimalPad)
                                    Text(store.unitPreferences.distance.rawValue)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    if def?.kind != .reps {
                                        TextField(wUnit.rawValue, value: Binding(
                                            get: { UnitConverter.displayWeight(set.weightKg, unit: wUnit) },
                                            set: { set.weightKg = UnitConverter.canonicalWeight($0, unit: wUnit) }
                                        ), format: .number)
                                        .keyboardType(.decimalPad)
                                        Text(wUnit.rawValue)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    TextField("Reps", value: $set.reps, format: .number)
                                        .keyboardType(.numberPad)
                                    Text("reps")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            exLog.sets.remove(atOffsets: offsets)
                        }

                        Button("Add Set") {
                            let last = exLog.sets.last
                            let newSet = WorkoutSet(
                                id: "s_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                                weightKg: last?.weightKg ?? (def?.kind == .strength ? 20 : 0),
                                reps: last?.reps ?? 10,
                                distanceKm: last?.distanceKm,
                                durationSec: last?.durationSec,
                                completed: true
                            )
                            exLog.sets.append(newSet)
                        }
                    } header: {
                        HStack {
                            Text(def?.name ?? "Exercise")
                            Spacer()
                            Button("Remove", role: .destructive) {
                                draft.exercises.removeAll { $0.id == exLog.id }
                            }
                            .font(.caption)
                        }
                    }
                }

                Section {
                    Picker("Exercise", selection: $exerciseToAddID) {
                        ForEach(store.appData.exercises) { ex in
                            Text(ex.name).tag(ex.id)
                        }
                    }
                    Button("Add Exercise") {
                        let def = store.appData.exercises.first(where: { $0.id == exerciseToAddID })
                        let sets = def.map { store.buildPreFilledSets(for: $0) } ?? []
                        let completedSets = sets.map { s -> WorkoutSet in
                            var copy = s
                            copy.completed = true
                            return copy
                        }
                        draft.exercises.append(
                            WorkoutExerciseLog(
                                id: "we_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                                exerciseId: exerciseToAddID,
                                sets: completedSets
                            )
                        )
                    }
                }
            }
            .navigationTitle(isNew ? "Add Workout" : "Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Save") {
                        var cleaned = draft
                        cleaned.date = DateKey.format(selectedDate)
                        cleaned.durationSec = max(60, durationMinutes * 60)
                        cleaned.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? "Workout Session"
                            : draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        cleaned.exercises = draft.exercises.compactMap { ex in
                            guard !ex.sets.isEmpty else { return nil }
                            var copy = ex
                            copy.sets = ex.sets.map { s in
                                var sc = s
                                sc.completed = true
                                return sc
                            }
                            return copy
                        }
                        onSave(cleaned)
                        dismiss()
                    }
                    .disabled(draft.exercises.allSatisfy(\.sets.isEmpty))
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
