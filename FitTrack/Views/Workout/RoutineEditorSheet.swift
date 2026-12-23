import SwiftUI

public struct RoutineEditorSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var routine: RoutineTemplate
    @State private var searchText = ""
    @State private var inspectingExercise: ExerciseDefinition?
    @Namespace private var routineDetailNamespace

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
                        HStack(spacing: 4) {
                            Button {
                                toggleSelection(ex)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.body)
                                        .foregroundStyle(selected ? AppTheme.electricBlue : .secondary)
                                        .contentTransition(.symbolEffect(.replace))
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(ExerciseLocalization.localizedName(for: ex))
                                                .foregroundStyle(.primary)
                                                .font(.subheadline.weight(.semibold))
                                                .lineLimit(2)
                                            if store.injuryProfile.isActive,
                                               InjurySafetyEngine.assess(ex, against: store.injuryProfile).riskLevel == .avoid {
                                                Text(L10n.string("Avoid", locale: store.resolvedLocale))
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(Color(hex: 0xEF4444))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color(hex: 0xEF4444).opacity(0.14))
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        Text("\(ex.muscleGroup.localizedName) · \(ExerciseLocalization.localizedEquipment(ex.equipment))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                inspectingExercise = ex
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme).opacity(0.85))
                                    .frame(width: 30, height: 30)
                                    .background(AppTheme.electricBlue.opacity(colorScheme == .dark ? 0.14 : 0.08))
                                    .clipShape(Circle())
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .matchedZoomSourceIfAvailable(id: ex.id, in: routineDetailNamespace)
                            .accessibilityLabel(L10n.format("Info for %@", ExerciseLocalization.localizedName(for: ex)))
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 8))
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
            .sensoryFeedback(.selection, trigger: inspectingExercise?.id)
            .sheet(item: $inspectingExercise) { ex in
                let isSelected = routine.ids.contains(ex.id)
                ExerciseDetailSheet(
                    exercise: ex,
                    primaryActionTitle: isSelected ? "Remove from Routine" : "Add to Routine",
                    onPrimaryAction: {
                        toggleSelection(ex)
                    }
                )
                .zoomSheetTransitionIfAvailable(sourceID: ex.id, in: routineDetailNamespace)
            }
        }
    }

    private func toggleSelection(_ ex: ExerciseDefinition) {
        if routine.ids.contains(ex.id) {
            routine.ids.removeAll { $0 == ex.id }
        } else {
            routine.ids.append(ex.id)
        }
    }
}
