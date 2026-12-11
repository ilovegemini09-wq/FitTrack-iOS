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
                        .font(.system(size: 13, weight: .medium))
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
                            .font(.system(size: 18, weight: .bold))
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
                            .font(.system(size: 18, weight: .bold))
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
                        .font(.system(size: 20, weight: .bold))
                    Text("Open session · Add any exercises on the fly")
                        .font(.system(size: 13, weight: .medium))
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
                        .font(.system(size: 16, weight: .bold))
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

            if let activeState = store.activeProgramState,
               let activeProgram = ProgramCatalog.program(id: activeState.programId),
               let nextDay = activeState.nextDay(in: activeProgram) {
                activeProgramUpNextCard(program: activeProgram, state: activeState, nextDay: nextDay)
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

    private func activeProgramUpNextCard(
        program: WorkoutProgram,
        state: ActiveProgramState,
        nextDay: ProgramDay
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: program.iconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(program.goal.accentColor)
                    .frame(width: 36, height: 36)
                    .background(program.goal.accentColor.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.format("Up Next · %@", program.localizedTitle()))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(program.goal.accentColor)
                        .lineLimit(1)
                    Text(nextDay.localizedTitle())
                        .font(.system(size: 16, weight: .bold))
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    store.startProgramDay(nextDay, program: program)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(program.goal.accentColor)
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
            }

            HStack(spacing: 6) {
                ForEach(program.days) { day in
                    let done = state.completedDayIDs.contains(day.id)
                    let isNext = day.id == nextDay.id
                    HStack(spacing: 3) {
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                        Text("D\(day.dayNumber)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(done ? .white : (isNext ? program.goal.accentColor : .secondary))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        done
                            ? AppTheme.tealCyan
                            : (isNext ? program.goal.accentColor.opacity(0.14) : AppTheme.secondarySurface(for: colorScheme))
                    )
                    .clipShape(Capsule())
                }
                Spacer()
                Text(nextDay.localizedFocus())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedProgram = program
        }
        .fitTrackCard(padding: 14)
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
                            .font(.system(size: 16, weight: .bold))
                            .lineLimit(1)
                        Text("\(DateKey.formatShort(w.date)) · \(L10n.format("%lld min", mins)) · \(L10n.format("%lld sets", setsCount))\(vol > 0 ? " · \(UnitConverter.formatInteger(UnitConverter.displayVolume(vol, unit: wUnit))) \(wUnit.rawValue)" : "")")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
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
                                .font(.system(size: 12, weight: .regular, design: .rounded))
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
