import SwiftUI

public struct CustomExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name = ""
    @State private var kind: ExerciseKind = .strength
    @State private var primaryMuscle: MuscleGroup = .chest
    @State private var secondaryMuscles: Set<MuscleGroup> = []
    @State private var equipment = "Barbell"
    @State private var isUnilateral = false
    @State private var notesText = ""

    public let onCreate: (ExerciseDefinition) -> Void

    public init(onCreate: @escaping (ExerciseDefinition) -> Void) {
        self.onCreate = onCreate
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Exercise Details") {
                    TextField("Exercise Name (e.g. Bulgarian Split Squat)", text: $name)
                    Picker("Tracking Mode", selection: $kind) {
                        ForEach(ExerciseKind.allCases) { k in
                            Text(k.displayTitle).tag(k)
                        }
                    }
                    TextField("Equipment (Barbell, Dumbbell, Machine...)", text: $equipment)
                    Toggle(isOn: $isUnilateral) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Unilateral (Single-Arm / Single-Leg)")
                                .font(.subheadline)
                            Text("Multiplies weight × reps by 2 when calculating volume")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Primary Muscle Group (21 Anatomical)") {
                    let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(MuscleGroup.anatomicalGroups) { group in
                            let selected = primaryMuscle == group
                            Button {
                                primaryMuscle = group
                                secondaryMuscles.remove(group)
                            } label: {
                                HStack(spacing: 8) {
                                    MuscleThumbnailView(muscle: group)
                                    Text(group.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(6)
                                .background(selected ? AppTheme.coralOrange.opacity(0.14) : AppTheme.secondarySurface(for: colorScheme))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(selected ? AppTheme.coralOrange : Color.clear, lineWidth: 1.5)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Secondary Muscles (Optional)") {
                    let available = MuscleGroup.anatomicalGroups.filter { $0 != primaryMuscle }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(available) { group in
                                let active = secondaryMuscles.contains(group)
                                Button {
                                    if active {
                                        secondaryMuscles.remove(group)
                                    } else {
                                        secondaryMuscles.insert(group)
                                    }
                                } label: {
                                    Text(group.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? .white : .primary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(active ? AppTheme.electricBlue : AppTheme.secondarySurface(for: colorScheme))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Form Instructions (Optional, 1 per line)") {
                    TextEditor(text: $notesText)
                        .frame(minHeight: 80)
                }
            }
            .navigationTitle("Custom Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save & Add") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let slug = trimmed.lowercased()
                            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
                        let id = "custom-\(slug)-\(Int(Date().timeIntervalSince1970))"
                        let instructions = notesText
                            .components(separatedBy: .newlines)
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let secondary = MuscleGroup.anatomicalGroups.filter { secondaryMuscles.contains($0) && $0 != primaryMuscle }

                        let created = ExerciseDefinition(
                            id: id,
                            name: trimmed,
                            muscleGroup: primaryMuscle,
                            secondaryMuscles: secondary.isEmpty ? nil : secondary,
                            equipment: equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Bodyweight" : equipment.trimmingCharacters(in: .whitespacesAndNewlines),
                            kind: kind,
                            isCustom: true,
                            isUnilateral: isUnilateral ? true : nil,
                            instructions: instructions.isEmpty ? nil : instructions
                        )
                        onCreate(created)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
