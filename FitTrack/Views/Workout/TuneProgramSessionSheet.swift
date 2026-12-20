import SwiftUI

public struct TuneProgramSessionSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public let program: WorkoutProgram
    public var onApplied: () -> Void

    @State private var selectedDuration: OnboardingDurationOption
    @State private var includeMobility: Bool

    public init(
        program: WorkoutProgram,
        initialMinutes: Int,
        initialIncludeMobility: Bool,
        onApplied: @escaping () -> Void = {}
    ) {
        self.program = program
        self.onApplied = onApplied
        _selectedDuration = State(initialValue: OnboardingDurationOption.from(minutes: initialMinutes))
        _includeMobility = State(initialValue: initialIncludeMobility)
    }

    private var previewDay: ProgramDay? {
        guard let base = ProgramCatalog.program(id: program.id) else { return nil }
        var previewSurvey = (store.activeProgramState?.programId == program.id ? store.activeProgramState?.appliedSurvey : nil)
            ?? store.lastOnboardingSurvey
            ?? OnboardingSurveyInput(
                primaryGoal: base.goal,
                experienceLevel: base.level,
                daysPerWeek: base.daysPerWeek,
                minutesPerSession: selectedDuration.minutesPerSession,
                equipment: base.requiredEquipment
            )
        previewSurvey.minutesPerSession = selectedDuration.minutesPerSession
        previewSurvey.includeWarmupAndCooldown = includeMobility
        let adapted = ProgramPersonalizer.adapt(base, for: previewSurvey, injuryProfile: store.injuryProfile)
        return adapted.program.days.first
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 6) {
                        ForEach(OnboardingDurationOption.allCases) { option in
                            let isSelected = selectedDuration == option
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                    selectedDuration = option
                                }
                            } label: {
                                Text(option.shortPillLabel(locale: store.resolvedLocale))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 44)
                                    .background(
                                        isSelected
                                            ? AnyShapeStyle(program.goal.accentColor)
                                            : AnyShapeStyle(AppTheme.secondarySurface(for: colorScheme))
                                    )
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    .sensoryFeedback(.selection, trigger: selectedDuration)

                    Text(selectedDuration.localizedSummary(includeMobility: includeMobility, locale: store.resolvedLocale))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                } header: {
                    Text(L10n.string("Session Length", locale: store.resolvedLocale))
                } footer: {
                    Text(L10n.string("Estimated duration adjusts to your lifts, rests, and mobility work.", locale: store.resolvedLocale))
                }

                Section {
                    Toggle(isOn: $includeMobility) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.string("Include Warm-Up & Cool-Down", locale: store.resolvedLocale))
                                    .font(.body)
                                Text(L10n.string("Adds muscle-matched dynamic drills at the start and stretches at the end", locale: store.resolvedLocale))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "figure.flexibility")
                                .foregroundStyle(AppTheme.tealCyan)
                        }
                    }
                    .tint(AppTheme.tealCyan)
                    .sensoryFeedback(.selection, trigger: includeMobility)
                }

                if let day = previewDay {
                    Section(L10n.string("Preview", locale: store.resolvedLocale)) {
                        LabeledContent(
                            L10n.string("Main Workout", locale: store.resolvedLocale),
                            value: "\(L10n.format("%lld lifts", locale: store.resolvedLocale, day.mainPrescriptions.count)) · \(L10n.format("%lld sets", locale: store.resolvedLocale, day.mainTotalSets))"
                        )
                        .contentTransition(.numericText())

                        if includeMobility {
                            LabeledContent(
                                L10n.string("Mobility", locale: store.resolvedLocale),
                                value: "\(L10n.format("%lld drills", locale: store.resolvedLocale, day.warmupPrescriptions.count)) · \(L10n.format("%lld stretches", locale: store.resolvedLocale, day.cooldownPrescriptions.count))"
                            )
                            .contentTransition(.numericText())
                        }

                        LabeledContent(
                            L10n.string("Duration", locale: store.resolvedLocale),
                            value: L10n.format("~%lld min", locale: store.resolvedLocale, day.estimatedMinutes)
                        )
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    }
                }
            }
            .softTopAndBottomScrollEdgeEffect()
            .navigationTitle(L10n.string("Tune Session", locale: store.resolvedLocale))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Close") { dismiss() }
                }
            }
            .modifier(
                TuneSessionSaveBar(
                    accentColor: program.goal.accentColor,
                    onSave: {
                        store.updateActiveProgramPreferences(
                            programId: program.id,
                            minutesPerSession: selectedDuration.minutesPerSession,
                            includeWarmupAndCooldown: includeMobility
                        )
                        onApplied()
                        dismiss()
                    }
                )
            )
        }
        .presentationDetents([.medium, .large])
    }
}

private struct TuneSessionSaveBar: ViewModifier {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    let accentColor: Color
    let onSave: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .bottom, spacing: 0) {
                Button(action: onSave) {
                    Text(L10n.string("Save & Update Plan", locale: store.resolvedLocale))
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .tint(accentColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    Button(action: onSave) {
                        Text(L10n.string("Save & Update Plan", locale: store.resolvedLocale))
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(accentColor)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(.ultraThinMaterial)
            }
        }
    }
}
