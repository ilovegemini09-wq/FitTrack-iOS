import SwiftUI

public struct WorkoutHubView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @State private var editingRoutine: RoutineTemplate?
    @State private var isNewRoutine = false
    @State private var expandedWorkoutIDs: Set<String> = []
    @State private var showProgramLibrary = false
    @State private var selectedProgram: WorkoutProgram?
    @State private var previewProgramDayId: String?
    @State private var showInjurySheet = false
    @Namespace private var programZoomNamespace

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init() {}

    public var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: layout.isCompactHeight ? 14 : 18) {
                HStack {
                    Text("Fast logging with automatic last-session pre-fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        openNewRoutine()
                    } label: {
                        Label("New Routine", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.liquidGlassPill)
                }

                // Recovery Check-In Prompt (only when an injury timeline has expired)
                if store.injuryProfile.isRecoveryCheckInDue() {
                    recoveryCheckInCard
                }

                // Active Personalized Plan (Promoted to top)
                if let activeState = store.activeProgramState,
                   let activeAdaptation = store.resolvedActiveProgramAdaptation(),
                   let nextDay = activeState.nextDay(in: activeAdaptation.program) {
                    activePlanHeroCard(
                        program: activeAdaptation.program,
                        state: activeState,
                        nextDay: nextDay
                    )
                }

                // Start Empty Workout + Repeat Last Session
                if layout.usesSideBySideDashboard, let last = store.appData.workouts.first {
                    HStack(alignment: .top, spacing: 12) {
                        startEmptyWorkoutCard
                            .frame(maxWidth: .infinity)
                        repeatLastSessionCard(last)
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    startEmptyWorkoutCard
                }

                // Quick Start Routines
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Quick Start Routines")
                            .font(.title3.bold())
                        Spacer()
                        Button("Create Routine") {
                            openNewRoutine()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }

                    let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: layout.routineGridColumns)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(store.routines) { routine in
                            routineCard(routine)
                        }
                    }

                    if !layout.usesSideBySideDashboard, let last = store.appData.workouts.first {
                        repeatLastSessionCard(last)
                    }
                }

                // Structured Programs
                programsSection

                // Recent Workouts
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Recent Workouts (\(store.appData.workouts.count))")
                            .font(.title3.bold())
                        Spacer()
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(.secondary)
                    }

                    if store.appData.workouts.isEmpty {
                        VStack(spacing: 6) {
                            Text("No workouts logged yet")
                                .font(.subheadline.weight(.semibold))
                            Text("Tap \"Start Empty Workout\" or pick a routine above to log your first session.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .fitTrackCard(padding: 24)
                    } else if layout.usesSideBySideDashboard {
                        let recent = Array(store.appData.workouts.prefix(20))
                        let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 12) {
                            ForEach(recent) { workout in
                                recentWorkoutRow(workout)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                                    .fitTrackCard(padding: 0)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            let recent = Array(store.appData.workouts.prefix(20))
                            ForEach(Array(recent.enumerated()), id: \.element.id) { idx, workout in
                                recentWorkoutRow(workout)
                                if idx < recent.count - 1 {
                                    Divider().padding(.horizontal, 16)
                                }
                            }
                        }
                        .fitTrackCard(padding: 0)
                    }
                }
            }
            .responsivePageContainer(
                layout,
                topPadding: layout.isCompactHeight ? 6 : 10,
                bottomPadding: layout.bottomScrollInset(hasOngoingBar: false, hasRestTimer: false, usesNativeTabBar: true)
            )
        }
        .softTopScrollEdgeEffect()
        .sheet(item: $editingRoutine) { routine in
            RoutineEditorSheet(
                routine: routine,
                isNew: isNewRoutine,
                canDelete: !isNewRoutine && store.routines.count > 1,
                onSave: { store.saveRoutine($0) },
                onDelete: { store.deleteRoutine(id: $0) }
            )
        }
        .sheet(isPresented: $showProgramLibrary) {
            ProgramLibrarySheet()
        }
        .sheet(item: $selectedProgram) { program in
            ProgramDetailSheet(program: program)
                .zoomSheetTransitionIfAvailable(sourceID: program.id, in: programZoomNamespace)
        }
        .sheet(isPresented: $showInjurySheet) {
            InjuryRecoverySheet()
                .environment(store)
                .environment(\.locale, store.resolvedLocale)
        }
        .onChange(of: store.activeProgramState) { _, _ in
            previewProgramDayId = nil
        }
    }

    private var startEmptyWorkoutCard: some View {
        Button {
            store.startEmptyWorkout()
        } label: {
            VStack(alignment: .leading, spacing: layout.isCompactHeight ? 10 : 14) {
                HStack {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(AppTheme.coralOrange)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.coralOrange.opacity(0.14))
                        .clipShape(Circle())
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.coralOrange)
                        .clipShape(Circle())
                        .shadow(color: AppTheme.coralOrange.opacity(0.35), radius: 6, x: 0, y: 3)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Start Empty Workout")
                        .font(.title3.bold())
                    Text("Open session · Add any exercises on the fly")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fitTrackCard(padding: layout.isCompactHeight ? 16 : 18)
        }
        .buttonStyle(.liquidGlassCard)
    }

    private func repeatLastSessionCard(_ last: WorkoutSession) -> some View {
        Button {
            store.startRoutine(
                title: last.title,
                exerciseIDs: last.exercises.map(\.exerciseId)
            )
        } label: {
            VStack(alignment: .leading, spacing: layout.isCompactHeight ? 10 : 14) {
                HStack {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        .frame(width: 44, height: 44)
                        .background(AppTheme.electricBlue.opacity(0.12))
                        .clipShape(Circle())
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        .frame(width: 40, height: 40)
                        .background(AppTheme.electricBlue.opacity(0.12))
                        .clipShape(Circle())
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Repeat Last Session")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    Text("\(last.title) · \(DateKey.formatShort(last.date))")
                        .font(.headline)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fitTrackCard(padding: layout.isCompactHeight ? 16 : 18)
        }
        .buttonStyle(.liquidGlassCard)
    }

    private func routineCard(_ routine: RoutineTemplate) -> some View {
        let isCardio = routine.ids.contains { exerciseMap[$0]?.kind == .cardio }
        let needsInjuryAdapt = store.injuryProfile.isActive && routine.ids.contains { id in
            guard let def = exerciseMap[id] ?? SeedData.defaultExercises.first(where: { $0.id == id }) else { return false }
            return InjurySafetyEngine.assess(def, against: store.injuryProfile).riskLevel == .avoid
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: isCardio ? "figure.run" : "dumbbell.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppTheme.coralOrange)
                    .frame(width: 38, height: 38)
                    .background(AppTheme.coralOrange.opacity(0.14))
                    .clipShape(Circle())

                Spacer()

                Button {
                    store.startRoutine(routine)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(AppTheme.coralOrange)
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(routine.localizedTitle())
                    .font(.system(size: 16, weight: .bold))
                    .lineLimit(1)
                Text(routine.localizedSubtitle())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(height: 30, alignment: .topLeading)
            }

            HStack {
                if needsInjuryAdapt {
                    Label(L10n.string("Auto-adapts", locale: store.resolvedLocale), systemImage: "checkmark.shield.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(hex: 0xF59E0B))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: 0xF59E0B).opacity(colorScheme == .dark ? 0.16 : 0.10))
                        .clipShape(Capsule())
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    isNewRoutine = false
                    editingRoutine = routine
                } label: {
                    Label("Edit", systemImage: "pencil")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            store.startRoutine(routine)
        }
        .fitTrackCard(padding: 14)
    }

    @ViewBuilder
    private var programsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Structured Programs")
                    .font(.system(size: 18, weight: .bold))
                Spacer()
                browseProgramsPillButton
            }

            if layout.usesSideBySideDashboard {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: layout.usableWidth >= 860 ? 3 : 2)
                LazyVGrid(columns: cols, spacing: 12) {
                    ForEach(ProgramCatalog.allPrograms) { program in
                        programShowcaseCard(program)
                            .frame(maxWidth: .infinity)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(ProgramCatalog.allPrograms) { program in
                            programShowcaseCard(program)
                                .frame(width: 266)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    @ViewBuilder
    private var browseProgramsPillButton: some View {
        if #available(iOS 26.0, *) {
            Button {
                showProgramLibrary = true
            } label: {
                Label("Browse All", systemImage: "square.grid.2x2")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.glass)
            .tint(.primary)
        } else {
            Button {
                showProgramLibrary = true
            } label: {
                Label("Browse All", systemImage: "square.grid.2x2")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    private func activePlanHeroCard(
        program: WorkoutProgram,
        state: ActiveProgramState,
        nextDay: ProgramDay
    ) -> some View {
        let displayedDay = program.days.first(where: { $0.id == previewProgramDayId }) ?? nextDay
        let isShowingUpNext = displayedDay.id == nextDay.id
        let coachAdjustment = store.resolvedCoachAdjustment(programId: program.id, programDayId: displayedDay.id)
        let accent = program.goal.accentColor
        let mainPrescriptions = displayedDay.mainPrescriptions
        let adjustedTotalSets = mainPrescriptions.enumerated().reduce(0) { sum, entry in
            let def = exerciseMap[entry.element.exerciseId] ?? SeedData.defaultExercises.first { $0.id == entry.element.exerciseId }
            let kind = def?.kind ?? .strength
            let isMainLift = isMainLiftPrescription(at: entry.offset, in: mainPrescriptions)
            let count = coachAdjustment?.adjustedSetCount(baseSets: entry.element.sets, kind: kind, isMainLift: isMainLift) ?? entry.element.sets
            return sum + count
        }

        return VStack(alignment: .leading, spacing: 12) {
            // Top eyebrow + View Plan
            HStack(spacing: 10) {
                Button {
                    selectedProgram = program
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: program.iconName)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 40, height: 40)
                            .background(accent.opacity(0.14))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(
                                    isShowingUpNext
                                        ? L10n.format("Up Next · %@", program.localizedTitle())
                                        : L10n.format("Previewing · %@", program.localizedTitle())
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accent)
                                .lineLimit(1)

                                if state.completedCycles > 0 {
                                    Text(L10n.format("Cycle %lld", state.completedCycles + 1))
                                        .font(.caption2.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(AppTheme.secondarySurface(for: colorScheme))
                                        .clipShape(Capsule())
                                }
                            }
                            Text(displayedDay.localizedTitle())
                                .font(.title3.bold())
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                viewPlanPillButton(program: program)
            }

            // Focus & metadata
            HStack(spacing: 8) {
                Text(displayedDay.localizedFocus())
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(L10n.format("~%lld min", displayedDay.estimatedMinutes)) · \(L10n.format("%lld sets", adjustedTotalSets))")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }

            // Interactive D1..Dn pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(program.days) { day in
                        let done = state.completedDayIDs.contains(day.id)
                        let isSelected = day.id == displayedDay.id
                        let isNext = day.id == nextDay.id

                        Button {
                            let generator = UIImpactFeedbackGenerator(style: .light)
                            generator.impactOccurred()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                previewProgramDayId = (day.id == nextDay.id) ? nil : day.id
                            }
                        } label: {
                            HStack(spacing: 3) {
                                if done {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 9, weight: .bold))
                                } else if isNext && !isSelected {
                                    Circle()
                                        .fill(accent)
                                        .frame(width: 5, height: 5)
                                }
                                Text("D\(day.dayNumber)")
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(
                                isSelected
                                    ? .white
                                    : (done ? .white : (isNext ? accent : .secondary))
                            )
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                isSelected
                                    ? accent
                                    : (done ? AppTheme.tealCyan : (isNext ? accent.opacity(0.14) : AppTheme.secondarySurface(for: colorScheme)))
                            )
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.white.opacity(0.32) : (isNext ? accent.opacity(0.45) : Color.clear),
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.liquidGlassPill)
                        .accessibilityLabel(L10n.format("Day %lld", day.dayNumber))
                    }
                }
            }

            // Active Injury Notice (subtle, single-line, tappable; hidden when healthy)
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

            // Active Coach Tuning summary pill + one-tap Reset
            if let coachAdjustment, !coachAdjustment.isBaseline {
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

            // Compact 3-exercise preview
            VStack(alignment: .leading, spacing: 6) {
                let previewItems = Array(displayedDay.prescriptions.prefix(3))
                ForEach(Array(previewItems.enumerated()), id: \.element.id) { idx, rx in
                    let def = exerciseMap[rx.exerciseId] ?? SeedData.defaultExercises.first { $0.id == rx.exerciseId }
                    let kind = def?.kind ?? .strength
                    let isMainLift = isMainLiftPrescription(at: idx, in: displayedDay.prescriptions)
                    let sets = coachAdjustment?.adjustedSetCount(baseSets: rx.sets, kind: kind, isMainLift: isMainLift) ?? rx.sets
                    let restSec = coachAdjustment?.adjustedRestSec(baseRestSec: rx.restSec, kind: kind) ?? rx.restSec
                    let exName = def.map { ExerciseLocalization.localizedName(for: $0) } ?? rx.exerciseId

                    HStack(spacing: 8) {
                        Text(exName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text("\(sets) × \(rx.localizedRepRange())")
                            .roundedNumeric(size: 11, weight: .bold)
                            .foregroundStyle(.secondary)
                        if restSec > 0 {
                            Text(formatCompactRest(restSec))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                if displayedDay.prescriptions.count > 3 {
                    Text(L10n.format("+%lld more exercises", displayedDay.prescriptions.count - 3))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)
                }
            }
            .padding(10)
            .background(AppTheme.secondarySurface(for: colorScheme).opacity(colorScheme == .dark ? 0.72 : 0.75))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Prominent primary CTA
            startActivePlanButton(
                title: isShowingUpNext
                    ? L10n.string("Start Today's Workout")
                    : L10n.format("Start Day %lld", displayedDay.dayNumber),
                accent: accent
            ) {
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                store.startProgramDay(displayedDay, program: program)
            }
        }
        .fitTrackCard(padding: 16)
    }

    private var recoveryCheckInCard: some View {
        let areasText = store.injuryProfile.areasLabel(locale: store.resolvedLocale)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.tealCyan)
                    .frame(width: 36, height: 36)
                    .background(AppTheme.tealCyan.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Recovery Check-In")
                        .font(.subheadline.weight(.bold))
                    Text(L10n.format("How is your %@ feeling now?", locale: store.resolvedLocale, areasText))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                    store.markInjuryHealed()
                }
            } label: {
                Label("Healed — Restore Full Plan", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(AppTheme.tealCyan)
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)

            HStack(spacing: 6) {
                extendPill(L10n.string("+1 wk", locale: store.resolvedLocale)) {
                    store.extendInjuryRecovery(byWeeks: 1)
                }
                extendPill(L10n.string("+2 wks", locale: store.resolvedLocale)) {
                    store.extendInjuryRecovery(byWeeks: 2)
                }
                extendPill(L10n.string("+4 wks", locale: store.resolvedLocale)) {
                    store.extendInjuryRecovery(byWeeks: 4)
                }
                extendPill(L10n.string("Ongoing", locale: store.resolvedLocale)) {
                    store.markInjuryOngoing()
                }
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func extendPill(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                action()
            }
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.liquidGlassPill)
    }

    @ViewBuilder
    private func viewPlanPillButton(program: WorkoutProgram) -> some View {
        if #available(iOS 26.0, *) {
            Button {
                selectedProgram = program
            } label: {
                Text("View Plan")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.glass)
            .tint(.primary)
        } else {
            Button {
                selectedProgram = program
            } label: {
                Text("View Plan")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    @ViewBuilder
    private func startActivePlanButton(
        title: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        if #available(iOS 26.0, *) {
            Button(action: action) {
                Label(title, systemImage: "play.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
            }
            .buttonStyle(.glassProminent)
            .tint(accent)
        } else {
            Button(action: action) {
                Label(title, systemImage: "play.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(accent)
                    .clipShape(Capsule())
                    .shadow(color: accent.opacity(0.32), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.liquidGlassPill)
        }
    }

    private func isMainLiftPrescription(at index: Int, in prescriptions: [ProgramExercisePrescription]) -> Bool {
        var strengthCount = 0
        for i in 0..<min(index + 1, prescriptions.count) {
            let rx = prescriptions[i]
            guard rx.resolvedPhase == .main else { continue }
            let def = exerciseMap[rx.exerciseId] ?? SeedData.defaultExercises.first { $0.id == rx.exerciseId }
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

    private func formatCompactRest(_ seconds: Int) -> String {
        if seconds <= 0 { return L10n.string("No rest") }
        let mins = seconds / 60
        let rem = seconds % 60
        if mins > 0 && rem > 0 {
            return "\(mins)m \(rem)s"
        }
        if mins > 0 {
            return "\(mins)m"
        }
        return "\(seconds)s"
    }

    private func programShowcaseCard(_ program: WorkoutProgram) -> some View {
        Button {
            selectedProgram = program
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: program.iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(program.goal.accentColor)
                        .frame(width: 34, height: 34)
                        .background(program.goal.accentColor.opacity(0.14))
                        .clipShape(Circle())

                    Text(program.goal.localizedShortBadge())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(program.goal.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(program.goal.accentColor.opacity(0.12))
                        .clipShape(Capsule())

                    Spacer()

                    Text(program.localizedScheduleBadge())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(program.localizedTitle())
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(height: 40, alignment: .topLeading)

                    Text(program.localizedSubtitle())
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(height: 32, alignment: .topLeading)
                }

                HStack(spacing: 6) {
                    Text(program.level.localizedTitle())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Capsule())

                    Text(L10n.format("~%lld min", program.minutesPerSession))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Capsule())

                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fitTrackCard(padding: 14)
        }
        .buttonStyle(.liquidGlassCard)
        .matchedZoomSourceIfAvailable(id: program.id, in: programZoomNamespace)
    }

    @ViewBuilder
    private func recentWorkoutRow(_ w: WorkoutSession) -> some View {
        let expanded = expandedWorkoutIDs.contains(w.id)
        let vol = AnalyticsEngine.computeWorkoutVolume(w, exercises: store.appData.exercises)
        let setsCount = AnalyticsEngine.computeWorkoutCompletedSets(w)
        let mins = max(1, w.durationSec / 60)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if expanded {
                            expandedWorkoutIDs.remove(w.id)
                        } else {
                            expandedWorkoutIDs.insert(w.id)
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(w.title)
                            .font(.headline)
                            .lineLimit(1)
                        Text("\(DateKey.formatShort(w.date)) · \(L10n.format("%lld min", mins)) · \(L10n.format("%lld sets", setsCount))\(vol > 0 ? " · \(UnitConverter.formatInteger(UnitConverter.displayVolume(vol, unit: wUnit))) \(wUnit.rawValue)" : "")")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        if expanded {
                            expandedWorkoutIDs.remove(w.id)
                        } else {
                            expandedWorkoutIDs.insert(w.id)
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.deleteWorkout(id: w.id)
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(width: 32, height: 32)
                        .background(Color.red.opacity(0.1))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
            }

            if expanded {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(w.exercises) { log in
                        let def = exerciseMap[log.exerciseId]
                        VStack(alignment: .leading, spacing: 2) {
                            Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? log.exerciseId)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                            Text(formatSetsSummary(log.sets, kind: def?.kind ?? .strength))
                                .font(.footnote)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(16)
    }

    private func formatSetsSummary(_ sets: [WorkoutSet], kind: ExerciseKind) -> String {
        sets.map { s in
            let prefix = s.setType?.badgeText.map { "\($0) · " } ?? ""
            let rpeSuffix = s.rpe.map { " @ \(UnitConverter.formatNumber($0))" } ?? ""
            switch kind {
            case .cardio:
                let dist = UnitConverter.formatDistanceWithUnit(s.distanceKm ?? 0, unit: dUnit)
                return "\(prefix)\(dist) (\(DateKey.formatDurationMMSS(s.durationSec ?? 0)))\(rpeSuffix)"
            case .reps:
                return "\(prefix)\(L10n.format("%lld reps", s.reps))\(rpeSuffix)"
            case .strength:
                return "\(prefix)\(UnitConverter.formatWeightValue(s.weightKg, unit: wUnit)) \(wUnit.rawValue) × \(s.reps)\(rpeSuffix)"
            }
        }
        .joined(separator: "  ·  ")
    }

    private func openNewRoutine() {
        isNewRoutine = true
        editingRoutine = RoutineTemplate(
            id: "routine-\(Int(Date().timeIntervalSince1970 * 1000))",
            title: "",
            subtitle: "",
            ids: Array(store.appData.exercises.prefix(3).map(\.id))
        )
    }
}
