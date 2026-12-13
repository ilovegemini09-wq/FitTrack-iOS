import SwiftUI

public struct ProgramDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let program: WorkoutProgram

    public init(program: WorkoutProgram) {
        self.program = program
    }

    public var body: some View {
        NavigationStack {
            ProgramDetailView(program: program) {
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Close") { dismiss() }
                }
            }
        }
    }
}

public struct ProgramDetailView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public let program: WorkoutProgram
    public var onStartWorkout: () -> Void

    @State private var selectedDayIndex: Int = 0
    @State private var detailExercise: ExerciseDefinition?
    @State private var importFeedback = false
    @Namespace private var ctaNamespace

    private var exerciseMap: [String: ExerciseDefinition] {
        var map = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        for ex in store.appData.exercises {
            map[ex.id] = ex
        }
        return map
    }

    private var selectedDay: ProgramDay? {
        guard !program.days.isEmpty else { return nil }
        let safeIndex = max(0, min(program.days.count - 1, selectedDayIndex))
        return program.days[safeIndex]
    }

    private var isPinned: Bool {
        store.activeProgramState?.programId == program.id
    }

    private var isImported: Bool {
        store.isProgramImported(program)
    }

    public init(program: WorkoutProgram, onStartWorkout: @escaping () -> Void = {}) {
        self.program = program
        self.onStartWorkout = onStartWorkout
    }

    public var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                heroCard

                if program.days.count > 1 {
                    Picker("Program Day", selection: $selectedDayIndex) {
                        ForEach(Array(program.days.enumerated()), id: \.element.id) { idx, day in
                            Text(L10n.format("Day %lld", day.dayNumber)).tag(idx)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if let day = selectedDay {
                    dayDetailCard(day)
                }
            }
            .responsivePageContainer(
                layout,
                topPadding: 12,
                bottomPadding: layout.isCompactHeight ? 84 : 96
            )
        }
        .softTopAndBottomScrollEdgeEffect()
        .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
        .navigationTitle(program.localizedTitle())
        .navigationBarTitleDisplayMode(.inline)
        .modifier(
            ProgramDetailBottomBar(
                selectedDayNumber: selectedDay?.dayNumber ?? 1,
                isImported: isImported || importFeedback,
                accentColor: program.goal.accentColor,
                namespace: ctaNamespace,
                onStartDay: {
                    guard let day = selectedDay else { return }
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    store.startProgramDay(day, program: program)
                    onStartWorkout()
                },
                onImportProgram: {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    _ = store.importProgramToRoutines(program)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        importFeedback = true
                    }
                }
            )
        )
        .sheet(item: $detailExercise) { ex in
            ExerciseDetailSheet(exercise: ex)
        }
        .onAppear {
            if isPinned,
               let next = store.activeProgramState?.nextDay(in: program),
               let idx = program.days.firstIndex(where: { $0.id == next.id }) {
                selectedDayIndex = idx
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: program.iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(program.goal.accentColor)
                    .frame(width: 42, height: 42)
                    .background(program.goal.accentColor.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(program.goal.localizedTitle())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(program.goal.accentColor)
                    Text(program.localizedAudienceTag())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        store.pinActiveProgram(isPinned ? nil : program)
                    }
                } label: {
                    Label(
                        isPinned ? "Active" : "Pin",
                        systemImage: isPinned ? "pin.fill" : "pin"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isPinned ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(isPinned ? program.goal.accentColor : AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(.liquidGlassPill)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(program.localizedTitle())
                    .font(.system(size: 20, weight: .bold))
                Text(program.localizedOverview())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    metaPill(icon: "calendar", text: program.localizedScheduleBadge())
                    metaPill(icon: "clock", text: L10n.format("~%lld min", program.minutesPerSession))
                    metaPill(icon: "chart.bar.fill", text: program.level.localizedTitle())
                    metaPill(icon: "arrow.triangle.2.circlepath", text: L10n.format("%lld wks", program.durationWeeks))
                }
            }

            if let coachAdjustment = store.resolvedCoachAdjustment(programId: program.id),
               !coachAdjustment.isBaseline {
                let summary = coachAdjustment.activeSummaryChips().joined(separator: " · ")
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                    Text("\(L10n.string("Coach tuned")) · \(summary)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        let generator = UIImpactFeedbackGenerator(style: .light)
                        generator.impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            store.resetCoachAdjustments(forProgramId: program.id)
                        }
                    } label: {
                        Text("Reset")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppTheme.cardBackground(for: colorScheme).opacity(0.8))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.16 : 0.10))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func dayDetailCard(_ day: ProgramDay) -> some View {
        let isCompleted = isPinned && (store.activeProgramState?.completedDayIDs.contains(day.id) ?? false)
        let coachAdjustment = store.resolvedCoachAdjustment(programId: program.id, programDayId: day.id)
        let adjustedTotalSets = day.prescriptions.enumerated().reduce(0) { sum, entry in
            let def = exerciseMap[entry.element.exerciseId]
            let kind = def?.kind ?? .strength
            let isMainLift = isMainLiftPrescription(at: entry.offset, in: day.prescriptions)
            let sets = coachAdjustment?.adjustedSetCount(baseSets: entry.element.sets, kind: kind, isMainLift: isMainLift) ?? entry.element.sets
            return sum + sets
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(day.localizedTitle())
                            .font(.system(size: 17, weight: .bold))
                        if isCompleted {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.tealCyan)
                        }
                    }
                    Text(day.localizedFocus())
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(L10n.format("%lld sets", adjustedTotalSets)) · \(L10n.format("~%lld min", day.estimatedMinutes))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }

            Divider()

            VStack(spacing: 0) {
                ForEach(Array(day.prescriptions.enumerated()), id: \.element.id) { idx, prescription in
                    let def = exerciseMap[prescription.exerciseId]
                    let kind = def?.kind ?? .strength
                    let isMainLift = isMainLiftPrescription(at: idx, in: day.prescriptions)
                    let adjustedPrescription: ProgramExercisePrescription = {
                        guard let coachAdjustment else { return prescription }
                        var copy = prescription
                        copy.sets = coachAdjustment.adjustedSetCount(baseSets: prescription.sets, kind: kind, isMainLift: isMainLift)
                        copy.restSec = coachAdjustment.adjustedRestSec(baseRestSec: prescription.restSec, kind: kind)
                        return copy
                    }()
                    Button {
                        if let def {
                            detailExercise = def
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Text("\(idx + 1)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(program.goal.accentColor)
                                .frame(width: 26, height: 26)
                                .background(program.goal.accentColor.opacity(0.12))
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? prescription.exerciseId)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    if let def {
                                        Text("\(def.muscleGroup.localizedName) · \(ExerciseLocalization.localizedEquipment(def.equipment))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    if let note = prescription.localizedNote() {
                                        Text("· \(note)")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(program.goal.accentColor)
                                            .lineLimit(1)
                                    }
                                }
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(adjustedPrescription.formattedSummary())
                                    .roundedNumeric(size: 12, weight: .bold)
                                    .foregroundStyle(.primary)
                                Text(adjustedPrescription.formattedRest())
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }

                            Image(systemName: "info.circle")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if idx < day.prescriptions.count - 1 {
                        Divider().padding(.leading, 38)
                    }
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func isMainLiftPrescription(at index: Int, in prescriptions: [ProgramExercisePrescription]) -> Bool {
        var strengthCount = 0
        for i in 0..<min(index + 1, prescriptions.count) {
            let rx = prescriptions[i]
            let kind = exerciseMap[rx.exerciseId]?.kind ?? .strength
            if kind == .strength {
                if i == index {
                    return strengthCount < 2
                }
                strengthCount += 1
            } else if i == index {
                return false
            }
        }
        return false
    }

    private func metaPill(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppTheme.secondarySurface(for: colorScheme))
            .clipShape(Capsule())
    }
}

private struct ProgramDetailBottomBar: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let selectedDayNumber: Int
    let isImported: Bool
    let accentColor: Color
    let namespace: Namespace.ID
    let onStartDay: () -> Void
    let onImportProgram: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .bottom, spacing: 0) {
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button(action: onImportProgram) {
                            Label(
                                isImported ? "Imported" : "Import",
                                systemImage: isImported ? "checkmark.circle.fill" : "square.and.arrow.down"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(height: 36)
                            .padding(.horizontal, 6)
                        }
                        .buttonStyle(.glass)
                        .glassEffectID("import-program-action", in: namespace)

                        Button(action: onStartDay) {
                            Label(L10n.format("Start Day %lld", selectedDayNumber), systemImage: "play.fill")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(accentColor)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    HStack(spacing: 10) {
                        Button(action: onImportProgram) {
                            Label(
                                isImported ? "Imported" : "Import",
                                systemImage: isImported ? "checkmark.circle.fill" : "square.and.arrow.down"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .frame(height: 46)
                            .background(AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(action: onStartDay) {
                            Label(L10n.format("Start Day %lld", selectedDayNumber), systemImage: "play.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(accentColor)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(.ultraThinMaterial)
            }
        }
    }
}
