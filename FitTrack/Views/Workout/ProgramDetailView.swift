import SwiftUI

public struct ProgramDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let program: WorkoutProgram
    public let isAdaptedPreview: Bool

    public init(program: WorkoutProgram, isAdaptedPreview: Bool = false) {
        self.program = program
        self.isAdaptedPreview = isAdaptedPreview
    }

    public var body: some View {
        NavigationStack {
            ProgramDetailView(program: program, isAdaptedPreview: isAdaptedPreview) {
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
    public let isAdaptedPreview: Bool
    public var onStartWorkout: () -> Void

    @State private var selectedDayIndex: Int = 0
    @State private var detailExercise: ExerciseDefinition?
    @State private var importFeedback = false
    @State private var showInjurySheet = false
    @State private var showTuneSessionSheet = false
    @Namespace private var ctaNamespace

    private var resolvedProgram: WorkoutProgram {
        if isAdaptedPreview {
            return program
        }
        return store.resolvedProgram(id: program.id) ?? program
    }

    private var exerciseMap: [String: ExerciseDefinition] {
        var map = Dictionary(uniqueKeysWithValues: SeedData.defaultExercises.map { ($0.id, $0) })
        for ex in store.appData.exercises {
            map[ex.id] = ex
        }
        return map
    }

    private var selectedDay: ProgramDay? {
        let days = resolvedProgram.days
        guard !days.isEmpty else { return nil }
        let safeIndex = max(0, min(days.count - 1, selectedDayIndex))
        return days[safeIndex]
    }

    private var isPinned: Bool {
        store.activeProgramState?.programId == program.id
    }

    private var isImported: Bool {
        store.isProgramImported(resolvedProgram)
    }

    public init(
        program: WorkoutProgram,
        isAdaptedPreview: Bool = false,
        onStartWorkout: @escaping () -> Void = {}
    ) {
        self.program = program
        self.isAdaptedPreview = isAdaptedPreview
        self.onStartWorkout = onStartWorkout
    }

    public var body: some View {
        let activeProgram = resolvedProgram

        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                heroCard(for: activeProgram)

                if activeProgram.days.count > 1 {
                    Picker("Program Day", selection: $selectedDayIndex) {
                        ForEach(Array(activeProgram.days.enumerated()), id: \.element.id) { idx, day in
                            Text(L10n.format("Day %lld", day.dayNumber)).tag(idx)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if let day = selectedDay {
                    dayDetailCard(day, in: activeProgram)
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
        .navigationTitle(activeProgram.localizedTitle())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isAdaptedPreview {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showTuneSessionSheet = true
                        } label: {
                            Label(
                                L10n.string("Tune Session", locale: store.resolvedLocale),
                                systemImage: "slider.horizontal.3"
                            )
                        }
                        Button {
                            showInjurySheet = true
                        } label: {
                            Label(
                                store.injuryProfile.isActive
                                    ? L10n.string("Update Injury & Recovery", locale: store.resolvedLocale)
                                    : L10n.string("Report Injury / Joint Pain", locale: store.resolvedLocale),
                                systemImage: "bandage.fill"
                            )
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .tint(.primary)
                }
            }
        }
        .modifier(
            ProgramDetailBottomBar(
                selectedDayNumber: selectedDay?.dayNumber ?? 1,
                isImported: isImported || importFeedback,
                accentColor: activeProgram.goal.accentColor,
                namespace: ctaNamespace,
                onStartDay: {
                    guard let day = selectedDay else { return }
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    store.startProgramDay(day, program: activeProgram)
                    onStartWorkout()
                },
                onImportProgram: {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    _ = store.importProgramToRoutines(activeProgram)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        importFeedback = true
                    }
                }
            )
        )
        .sheet(item: $detailExercise) { ex in
            ExerciseDetailSheet(exercise: ex)
        }
        .sheet(isPresented: $showInjurySheet) {
            InjuryRecoverySheet()
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
        }
        .sheet(isPresented: $showTuneSessionSheet) {
            let currentSurvey = (store.activeProgramState?.programId == program.id ? store.activeProgramState?.appliedSurvey : nil)
                ?? store.lastOnboardingSurvey
            TuneProgramSessionSheet(
                program: activeProgram,
                initialMinutes: currentSurvey?.minutesPerSession ?? activeProgram.minutesPerSession,
                initialIncludeMobility: currentSurvey?.includeWarmupAndCooldown ?? (selectedDay?.hasMobilityPhases ?? true)
            )
            .environment(store)
            .environment(\.locale, store.resolvedLocale)
        }
        .onAppear {
            if isPinned,
               let next = store.activeProgramState?.nextDay(in: activeProgram),
               let idx = activeProgram.days.firstIndex(where: { $0.id == next.id }) {
                selectedDayIndex = idx
            }
        }
    }

    private func heroCard(for activeProgram: WorkoutProgram) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: activeProgram.iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(activeProgram.goal.accentColor)
                    .frame(width: 42, height: 42)
                    .background(activeProgram.goal.accentColor.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(activeProgram.goal.localizedTitle())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(activeProgram.goal.accentColor)
                    Text(activeProgram.localizedAudienceTag())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        store.pinActiveProgram(isPinned ? nil : activeProgram)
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
                    .background(isPinned ? activeProgram.goal.accentColor : AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
                }
                .buttonStyle(.liquidGlassPill)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(activeProgram.localizedTitle())
                    .font(.system(size: 20, weight: .bold))
                Text(activeProgram.localizedOverview())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    metaPill(icon: "calendar", text: activeProgram.localizedScheduleBadge())
                    metaPill(icon: "clock", text: L10n.format("~%lld min", activeProgram.minutesPerSession))
                    metaPill(icon: "chart.bar.fill", text: activeProgram.level.localizedTitle())
                    metaPill(icon: "arrow.triangle.2.circlepath", text: L10n.format("%lld wks", activeProgram.durationWeeks))
                    if !isAdaptedPreview {
                        Button {
                            showTuneSessionSheet = true
                        } label: {
                            Label(L10n.string("Tune Session", locale: store.resolvedLocale), systemImage: "slider.horizontal.3")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if store.injuryProfile.isActive {
                Button {
                    showInjurySheet = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: 0xF59E0B))
                        Text(store.injuryProfile.shortBannerLabel(locale: store.resolvedLocale))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text("Update")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(hex: 0xF59E0B).opacity(colorScheme == .dark ? 0.16 : 0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if let coachAdjustment = store.resolvedCoachAdjustment(programId: activeProgram.id),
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
                            store.resetCoachAdjustments(forProgramId: activeProgram.id)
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

    private func dayDetailCard(_ day: ProgramDay, in activeProgram: WorkoutProgram) -> some View {
        let isCompleted = isPinned && (store.activeProgramState?.completedDayIDs.contains(day.id) ?? false)
        let coachAdjustment = store.resolvedCoachAdjustment(programId: activeProgram.id, programDayId: day.id)
        let warmupList = day.warmupPrescriptions
        let mainList = day.mainPrescriptions
        let cooldownList = day.cooldownPrescriptions
        let adjustedTotalSets = mainList.enumerated().reduce(0) { sum, entry in
            let def = exerciseMap[entry.element.exerciseId]
            let kind = def?.kind ?? .strength
            let isMainLift = isMainLiftPrescription(at: entry.offset, in: mainList)
            let sets = coachAdjustment?.adjustedSetCount(baseSets: entry.element.sets, kind: kind, isMainLift: isMainLift) ?? entry.element.sets
            return sum + sets
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(day.localizedTitle())
                            .font(.headline.weight(.bold))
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
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }

            Divider()

            if day.hasMobilityPhases {
                VStack(alignment: .leading, spacing: 14) {
                    if !warmupList.isEmpty {
                        phaseSectionBlock(
                            phase: .warmup,
                            prescriptions: warmupList,
                            countText: "\(L10n.format("%lld drills", locale: store.resolvedLocale, warmupList.count)) · ~\(MobilityPrescriptionBuilder.estimatePhaseMinutes(prescriptions: warmupList, exerciseByID: exerciseMap))m",
                            coachAdjustment: nil,
                            numbered: false,
                            accentColor: WorkoutPhase.warmup.accentColor
                        )
                    }

                    if !mainList.isEmpty {
                        phaseSectionBlock(
                            phase: .main,
                            prescriptions: mainList,
                            countText: "\(L10n.format("%lld lifts", locale: store.resolvedLocale, mainList.count)) · \(L10n.format("%lld sets", locale: store.resolvedLocale, adjustedTotalSets))",
                            coachAdjustment: coachAdjustment,
                            numbered: true,
                            accentColor: activeProgram.goal.accentColor
                        )
                    }

                    if !cooldownList.isEmpty {
                        phaseSectionBlock(
                            phase: .cooldown,
                            prescriptions: cooldownList,
                            countText: "\(L10n.format("%lld stretches", locale: store.resolvedLocale, cooldownList.count)) · ~\(MobilityPrescriptionBuilder.estimatePhaseMinutes(prescriptions: cooldownList, exerciseByID: exerciseMap))m",
                            coachAdjustment: nil,
                            numbered: false,
                            accentColor: WorkoutPhase.cooldown.accentColor
                        )
                    }
                }
            } else {
                prescriptionRowsBlock(
                    prescriptions: mainList,
                    coachAdjustment: coachAdjustment,
                    numbered: true,
                    phase: .main,
                    accentColor: activeProgram.goal.accentColor
                )
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func phaseSectionBlock(
        phase: WorkoutPhase,
        prescriptions: [ProgramExercisePrescription],
        countText: String,
        coachAdjustment: CoachAdjustmentProfile?,
        numbered: Bool,
        accentColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: phase.iconName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(accentColor)
                Text(phase.localizedTitle(locale: store.resolvedLocale))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accentColor)
                Spacer()
                Text(countText)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            prescriptionRowsBlock(
                prescriptions: prescriptions,
                coachAdjustment: coachAdjustment,
                numbered: numbered,
                phase: phase,
                accentColor: accentColor
            )
        }
    }

    private func prescriptionRowsBlock(
        prescriptions: [ProgramExercisePrescription],
        coachAdjustment: CoachAdjustmentProfile?,
        numbered: Bool,
        phase: WorkoutPhase,
        accentColor: Color
    ) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(prescriptions.enumerated()), id: \.element.id) { idx, prescription in
                let def = exerciseMap[prescription.exerciseId]
                let kind = def?.kind ?? .strength
                let isMainLift = numbered && isMainLiftPrescription(at: idx, in: prescriptions)
                let adjustedPrescription: ProgramExercisePrescription = {
                    guard let coachAdjustment, phase == .main else { return prescription }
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
                        Group {
                            if numbered {
                                Text("\(idx + 1)")
                                    .nativeNumeric(.caption, weight: .semibold)
                            } else {
                                Image(systemName: phase.iconName)
                                    .font(.caption2.weight(.bold))
                            }
                        }
                        .foregroundStyle(accentColor)
                        .frame(width: 26, height: 26)
                        .background(accentColor.opacity(0.12))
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
                                        .foregroundStyle(accentColor)
                                        .lineLimit(1)
                                }
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(adjustedPrescription.formattedSummary())
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                            if phase == .main {
                                Text(adjustedPrescription.formattedRest())
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < prescriptions.count - 1 {
                    Divider().padding(.leading, 38)
                }
            }
        }
    }

    private func isMainLiftPrescription(at index: Int, in prescriptions: [ProgramExercisePrescription]) -> Bool {
        var strengthCount = 0
        for i in 0..<min(index + 1, prescriptions.count) {
            let rx = prescriptions[i]
            guard rx.resolvedPhase == .main else { continue }
            let def = exerciseMap[rx.exerciseId]
            if def?.isMobilityOrWarmup == true { continue }
            let kind = def?.kind ?? .strength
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
                        .tint(.primary)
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
