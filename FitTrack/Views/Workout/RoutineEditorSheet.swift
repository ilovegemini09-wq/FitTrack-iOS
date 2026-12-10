import SwiftUI

public struct RoutineEditorSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var routine: RoutineTemplate
    @State private var searchText = ""

    private let isNew: Bool
    private let canDelete: Bool
    private let onSave: (RoutineTemplate) -> Void
    private let onDelete: (String) -> Void

    public init(
        routine: RoutineTemplate,
        isNew: Bool,
        canDelete: Bool,
        onSave: @escaping (RoutineTemplate) -> Void,
        onDelete: @escaping (String) -> Void
    ) {
        _routine = State(initialValue: routine)
        self.isNew = isNew
        self.canDelete = canDelete
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var filteredExercises: [ExerciseDefinition] {
        store.appData.exercises.filter { ExerciseLocalization.matchesSearch($0, query: searchText) }
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Routine Details") {
                    TextField("Routine Name (e.g. Push Hypertrophy)", text: $routine.title)
                    TextField("Subtitle (auto-generated if blank)", text: $routine.subtitle)
                }

                Section("Exercises (\(routine.ids.count) selected)") {
                    TextField("Search exercises...", text: $searchText)
                    ForEach(filteredExercises) { ex in
                        let selected = routine.ids.contains(ex.id)
                        Button {
                            if selected {
                                routine.ids.removeAll { $0 == ex.id }
                            } else {
                                routine.ids.append(ex.id)
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ExerciseLocalization.localizedName(for: ex))
                                        .foregroundStyle(.primary)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(ex.muscleGroup.localizedName) · \(ExerciseLocalization.localizedEquipment(ex.equipment))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? AppTheme.electricBlue : .secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                if canDelete {
                    Section {
                        Button("Delete Routine", role: .destructive) {
                            onDelete(routine.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Create Routine" : "Edit Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Save") {
                        var finalRoutine = routine
                        let trimmedTitle = routine.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        finalRoutine.title = trimmedTitle.isEmpty ? L10n.string("Custom Routine") : trimmedTitle
                        let trimmedSub = routine.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmedSub.isEmpty {
                            let names = routine.ids.compactMap { id in
                                store.appData.exercises.first(where: { $0.id == id }).map {
                                    ExerciseLocalization.localizedName(for: $0)
                                }
                            }
                            finalRoutine.subtitle = names.isEmpty ? L10n.string("Custom exercises") : names.prefix(4).joined(separator: ", ")
                        } else {
                            finalRoutine.subtitle = trimmedSub
                        }
                        onSave(finalRoutine)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
