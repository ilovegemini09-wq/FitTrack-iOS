import SwiftUI
import UIKit

public struct CustomExerciseSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name = ""
    @State private var kind: ExerciseKind = .strength
    @State private var primaryMuscle: MuscleGroup = .chest
    @State private var secondaryMuscles: Set<MuscleGroup> = []
    @State private var stressTags: Set<BiomechanicalStress> = []
    @State private var hasExplicitStressTags = false
    @State private var equipment = "Barbell"
    @State private var isUnilateral = false
    @State private var notesText = ""
    @State private var isLoadingAI = false
    @State private var isApplyingAISuggestion = false
    @State private var aiStatus: (isGemini: Bool, text: String)?
    @State private var aiTask: Task<Void, Never>?

    public let onCreate: (ExerciseDefinition) -> Void

    public init(onCreate: @escaping (ExerciseDefinition) -> Void) {
        self.onCreate = onCreate
    }

    private var availablePrimaryMuscles: [MuscleGroup] {
        kind == .cardio ? MuscleGroup.allFilterGroups : MuscleGroup.anatomicalGroups
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Exercise Details") {
                    TextField("Exercise Name (e.g. Bulgarian Split Squat)", text: $name)
                        .submitLabel(.done)

                    Button {
                        aiTask?.cancel()
                        aiTask = Task { await runAIAutoFill() }
                    } label: {
                        HStack(spacing: 8) {
                            if isLoadingAI {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.white)
                                Text("Searching exercise details...")
                            } else {
                                Image(systemName: "sparkles")
                                Text("AI Auto-Fill Details & Guide")
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(
                            LinearGradient(
                                colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .opacity(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1.0)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoadingAI)

                    if let aiStatus {
                        HStack(spacing: 6) {
                            Image(systemName: aiStatus.isGemini ? "sparkles" : "cpu")
                                .foregroundStyle(aiStatus.isGemini ? AppTheme.tealCyan : AppTheme.electricBlue)
                            Text(aiStatus.text)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Picker("Tracking Mode", selection: $kind) {
                        ForEach(ExerciseKind.allCases) { k in
                            Text(k.displayTitle).tag(k)
                        }
                    }
                    .onChange(of: kind) { _, newKind in
                        guard !isApplyingAISuggestion else { return }
                        if newKind == .cardio {
                            primaryMuscle = .cardio
                        } else if primaryMuscle == .cardio {
                            primaryMuscle = .chest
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

                Section(kind == .cardio ? "Primary Muscle Group" : "Primary Muscle Group (21 Anatomical)") {
                    let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(availablePrimaryMuscles) { group in
                            let selected = primaryMuscle == group
                            Button {
                                primaryMuscle = group
                                secondaryMuscles.remove(group)
                            } label: {
                                HStack(spacing: 8) {
                                    MuscleThumbnailView(muscle: group)
                                    Text(group.localizedName)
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
                                    Text(group.localizedName)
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

                Section {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 135), spacing: 6)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(BiomechanicalStress.allCases, id: \.self) { tag in
                            let active = stressTags.contains(tag)
                            Button {
                                hasExplicitStressTags = true
                                if active {
                                    stressTags.remove(tag)
                                } else {
                                    stressTags.insert(tag)
                                }
                            } label: {
                                Text(tag.localizedLabel(locale: store.resolvedLocale))
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                                    .foregroundStyle(active ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(active ? Color(hex: 0xF59E0B) : AppTheme.secondarySurface(for: colorScheme))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Joint-Stress Tags (Optional)")
                } footer: {
                    Text("Used to warn or auto-swap risky moves when an injury is active.")
                }

                Section("Form Instructions (Step-by-Step, 1 per line)") {
                    TextEditor(text: $notesText)
                        .frame(minHeight: 110)
                }
            }
            .navigationTitle("Custom Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Save & Add") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let slug = trimmed.slugifiedForExerciseID
                        let id = "custom-\(slug)-\(Int(Date().timeIntervalSince1970))"
                        let instructions = notesText
                            .components(separatedBy: .newlines)
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let secondary = MuscleGroup.anatomicalGroups.filter { secondaryMuscles.contains($0) && $0 != primaryMuscle }
                        let finalStressTags: [BiomechanicalStress]? = hasExplicitStressTags
                            ? BiomechanicalStress.allCases.filter { stressTags.contains($0) }
                            : nil

                        let created = ExerciseDefinition(
                            id: id,
                            name: trimmed,
                            muscleGroup: primaryMuscle,
                            secondaryMuscles: secondary.isEmpty ? nil : secondary,
                            equipment: equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Bodyweight" : equipment.trimmingCharacters(in: .whitespacesAndNewlines),
                            kind: kind,
                            isCustom: true,
                            isUnilateral: isUnilateral ? true : nil,
                            instructions: instructions.isEmpty ? nil : instructions,
                            stressTags: finalStressTags
                        )
                        onCreate(created)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
        }
    }

    private func runAIAutoFill() async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isLoadingAI = true
        defer { isLoadingAI = false }

        let diagnostics = store.diagnostics
        let suggestion = await ExerciseAIService.suggest(
            for: trimmed,
            languageCode: store.effectiveLanguageCode,
            onDiagnostic: { message in
                Task { @MainActor in
                    diagnostics.record(source: "ai.autofill", message: message, severity: .warning)
                }
            }
        )
        guard !Task.isCancelled else { return }

        isApplyingAISuggestion = true
        withAnimation(.easeInOut(duration: 0.25)) {
            kind = suggestion.kind
            primaryMuscle = suggestion.primaryMuscle
            secondaryMuscles = Set(suggestion.secondaryMuscles.filter { $0 != suggestion.primaryMuscle })
            if let tags = suggestion.stressTags {
                stressTags = Set(tags)
                hasExplicitStressTags = true
            }
            equipment = suggestion.equipment
            isUnilateral = suggestion.isUnilateral
            notesText = suggestion.instructions.joined(separator: "\n")

            if suggestion.source == .geminiAI {
                aiStatus = (true, L10n.string("Filled with Gemini AI — review & edit below"))
            } else if let reason = suggestion.fallbackReason {
                aiStatus = (false, L10n.format("Offline Smart Fill used (%@)", reason))
            } else {
                aiStatus = (false, L10n.string("Offline Smart Fill used"))
            }
        }
        Task { @MainActor in
            isApplyingAISuggestion = false
        }

        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }
}
