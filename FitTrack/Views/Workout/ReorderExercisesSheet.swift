import SwiftUI

public struct ReorderExercisesSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var items: [WorkoutExerciseLog]
    @State private var moveCount: Int = 0

    private let onApply: ([WorkoutExerciseLog]) -> Void

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    public init(
        exercises: [WorkoutExerciseLog],
        onApply: @escaping ([WorkoutExerciseLog]) -> Void
    ) {
        _items = State(initialValue: exercises)
        self.onApply = onApply
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items) { exLog in
                        let def = exerciseMap[exLog.exerciseId]
                        let kind = def?.kind ?? .strength
                        let completedCount = exLog.sets.filter(\.completed).count
                        let totalCount = exLog.sets.count

                        HStack(spacing: 12) {
                            Image(systemName: kind == .cardio ? "figure.run" : "dumbbell.fill")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .frame(width: 34, height: 34)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? exLog.exerciseId)
                                    .font(.body.weight(.semibold))
                                    .lineLimit(1)
                                Text("\(def?.muscleGroup.localizedName ?? L10n.string("Strength")) · \(ExerciseLocalization.localizedEquipment(def?.equipment ?? "Gym"))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Text("\(completedCount)/\(totalCount)")
                                .nativeNumeric(.footnote, weight: .semibold)
                                .foregroundStyle(completedCount == totalCount && totalCount > 0 ? AppTheme.tealCyan : .secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(AppTheme.secondarySurface(for: colorScheme))
                                .clipShape(Capsule())
                        }
                        .padding(.vertical, 4)
                    }
                    .onMove { from, to in
                        items.move(fromOffsets: from, toOffset: to)
                        moveCount += 1
                    }
                } header: {
                    Text("Drag handles to reorder exercises")
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .softTopAndBottomScrollEdgeEffect()
            .navigationTitle("Reorder Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.medium, .large])
            .sensoryFeedback(.selection, trigger: moveCount)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Done") {
                        onApply(items)
                        dismiss()
                    }
                }
            }
        }
    }
}
