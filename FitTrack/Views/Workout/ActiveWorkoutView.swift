import SwiftUI

public struct ActiveWorkoutView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showExercisePicker = false
    @State private var detailExercise: ExerciseDefinition?
    @State private var openNoteIDs: Set<String> = []
    @State private var saveWarning: String?
    @State private var confirmDiscard = false
    @State private var isKeyboardVisible = false
    @State private var lastCoachOutcome: LiveCoachActionOutcome?
    @State private var showInjurySheet = false
    @Namespace private var exerciseDetailNamespace
    @Namespace private var workoutActionsNamespace
    @Namespace private var liveCoachNamespace

    private let restOptions = [0, 60, 90, 120, 150, 180, 210, 240]

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init() {}

    public var body: some View {
        if let draft = store.activeDraft {
            ScrollView(.vertical) {
                VStack(spacing: 14) {
                    headerCard(draft: draft)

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
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(hex: 0xF59E0B).opacity(colorScheme == .dark ? 0.16 : 0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    liveCoachSection(draft: draft)

                    if let saveWarning {
                        Text(saveWarning)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if draft.exercises.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                .frame(width: 52, height: 52)
                                .background(AppTheme.electricBlue.opacity(0.12))
                                .clipShape(Circle())
                            Text("Ready to train")
                                .font(.headline)
                            Text("Add your first exercise below. Your previous weights and reps will pre-fill automatically.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .fitTrackCard(padding: 24)
                    } else if layout.workoutExerciseColumns == 2 {
                        let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
                        LazyVGrid(columns: cols, alignment: .leading, spacing: 14) {
                            ForEach(draft.exercises) { exLog in
                                exerciseCard(exLog: exLog)
                                    .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                        }
                    } else {
                        ForEach(draft.exercises) { exLog in
                            exerciseCard(exLog: exLog)
                        }
                    }

                    // Add Exercise & Discard Buttons
                    if layout.isWide {
                        HStack(spacing: 12) {
                            addExerciseButton
                            discardWorkoutControls
                        }
                    } else {
                        addExerciseButton
                        discardWorkoutControls
                    }
                }
                .responsivePageContainer(
                    layout,
                    topPadding: layout.isCompactHeight ? 6 : 10,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: false,
                        hasRestTimer: store.restTimer.isActive,
                        hasMusicBar: store.workoutMusic.isBarEnabled && !isKeyboardVisible,
                        isMusicBarExpanded: store.workoutMusic.isExpanded,
                        usesNativeTabBar: true
                    )
                )
            }
            .softTopScrollEdgeEffect()
            .overlay(alignment: .bottom) {
                bottomFloatingDock
            }
            .onAppear {
                store.workoutMusic.startMonitoring()
            }
            .onDisappear {
                store.workoutMusic.stopMonitoring()
            }
            .onChange(of: store.restTimer.isActive) { _, active in
                if active && store.workoutMusic.isExpanded {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        store.workoutMusic.isExpanded = false
                    }
                }
            }
            .onChange(of: layout.isCompactHeight) { _, compact in
                if compact && store.workoutMusic.isExpanded {
                    store.workoutMusic.isExpanded = false
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isKeyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isKeyboardVisible = false
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showExercisePicker) {
                ExercisePickerSheet { selectedEx in
                    store.updateActiveDraft { d in
                        d.exercises.append(
                            WorkoutExerciseLog(
                                id: "we_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                                exerciseId: selectedEx.id,
                                restSec: selectedEx.kind == .cardio ? 0 : 90,
                                sets: store.buildPreFilledSets(for: selectedEx)
                            )
                        )
                    }
                    saveWarning = nil
                }
            }
            .sheet(item: $detailExercise) { ex in
                ExerciseDetailSheet(exercise: ex)
                    .zoomSheetTransitionIfAvailable(sourceID: ex.id, in: exerciseDetailNamespace)
            }
            .sheet(isPresented: $showInjurySheet) {
                InjuryRecoverySheet()
                    .environment(store)
                    .environment(\.locale, store.resolvedLocale)
            }
        }
    }

    @ViewBuilder
    private var addExerciseButton: some View {
        if #available(iOS 26.0, *) {
            Button {
                showExercisePicker = true
            } label: {
                Label("Add Exercise", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .tint(AppTheme.electricBlue)
        } else {
            Button {
                showExercisePicker = true
            } label: {
                Label("Add Exercise", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: layout.isCompactHeight ? 44 : 48)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var discardWorkoutControls: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                if confirmDiscard {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                                confirmDiscard = false
                            }
                        } label: {
                            Text("Keep Workout")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .tint(.primary)
                        .controlSize(.large)
                        .glassEffectID("keepWorkout", in: workoutActionsNamespace)

                        Button {
                            store.discardActiveWorkout()
                            confirmDiscard = false
                        } label: {
                            Text("Confirm Discard")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .tint(.red)
                        .glassEffectID("discardWorkout", in: workoutActionsNamespace)
                    }
                } else {
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                            confirmDiscard = true
                        }
                    } label: {
                        Text("Discard Workout")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .tint(.red)
                    .glassEffectID("discardWorkout", in: workoutActionsNamespace)
                }
            }
        } else if confirmDiscard {
            HStack(spacing: 10) {
                Button("Keep Workout") {
                    confirmDiscard = false
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())

                Button("Confirm Discard") {
                    store.discardActiveWorkout()
                    confirmDiscard = false
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Color.red)
                .clipShape(Capsule())
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
        } else {
            Button("Discard Workout") {
                confirmDiscard = true
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color.red.opacity(0.10))
            .clipShape(Capsule())
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func headerCard(draft: ActiveWorkoutDraft) -> some View {
        let fakeSession = WorkoutSession(
            id: "draft",
            title: draft.title,
            date: DateKey.format(Date()),
            startedAt: "",
            durationSec: 0,
            exercises: draft.exercises
        )
        let liveVol = AnalyticsEngine.computeWorkoutVolume(fakeSession, exercises: store.appData.exercises)
        let liveSets = AnalyticsEngine.computeWorkoutCompletedSets(fakeSession)

        Group {
            if layout.isWide {
                HStack(spacing: 12) {
                    TextField(
                        "Workout Title",
                        text: Binding(
                            get: { draft.title },
                            set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                        )
                    )
                    .font(.title3.bold())
                    .frame(minWidth: 140)

                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))
                        HStack(spacing: 12) {
                            compactMetricChip(
                                value: DateKey.formatDurationMMSS(elapsed),
                                label: L10n.string("MIN"),
                                color: AppTheme.adaptiveBlue(for: colorScheme)
                            )
                            compactMetricChip(
                                value: UnitConverter.formatInteger(UnitConverter.displayVolume(liveVol, unit: wUnit)),
                                label: wUnit.rawValue.uppercased(),
                                color: .primary
                            )
                            compactMetricChip(
                                value: "\(liveSets)",
                                label: L10n.string("SETS"),
                                color: AppTheme.tealCyan
                            )
                        }
                    }

                    timerToggleButton

                    musicBarToggleButton

                    workoutOptionsMenu

                    finishWorkoutButton
                }
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        TextField(
                            "Workout Title",
                            text: Binding(
                                get: { draft.title },
                                set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                            )
                        )
                        .font(.title3.bold())

                        timerToggleButton

                        musicBarToggleButton

                        workoutOptionsMenu

                        finishWorkoutButton
                    }

                    Divider()

                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))
                        HStack(spacing: 0) {
                            metricCell(
                                title: L10n.string("Duration"),
                                value: DateKey.formatDurationMMSS(elapsed),
                                unit: L10n.string("MIN"),
                                color: AppTheme.adaptiveBlue(for: colorScheme)
                            )
                            Divider().frame(height: 36)
                            metricCell(
                                title: L10n.string("Volume"),
                                value: UnitConverter.formatInteger(UnitConverter.displayVolume(liveVol, unit: wUnit)),
                                unit: wUnit.rawValue.uppercased(),
                                color: .primary
                            )
                            Divider().frame(height: 36)
                            metricCell(
                                title: L10n.string("Sets"),
                                value: "\(liveSets)",
                                unit: L10n.string("SETS"),
                                color: AppTheme.tealCyan
                            )
                        }
                    }
                }
            }
        }
        .fitTrackCard(padding: layout.isCompactHeight ? 12 : 16)
    }

    private var musicBarToggleButton: some View {
        Button {
            store.audioManager.impactLight()
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                store.workoutMusic.isBarEnabled.toggle()
            }
        } label: {
            Image(systemName: "music.note")
                .font(.callout.weight(.semibold))
                .foregroundStyle(store.workoutMusic.isBarEnabled ? AppTheme.adaptiveBlue(for: colorScheme) : .secondary)
                .frame(width: 38, height: 38)
                .background(
                    store.workoutMusic.isBarEnabled
                        ? AppTheme.electricBlue.opacity(0.15)
                        : AppTheme.secondarySurface(for: colorScheme)
                )
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
        .accessibilityLabel(
            store.workoutMusic.isBarEnabled
                ? L10n.string("Hide workout music bar")
                : L10n.string("Show workout music bar")
        )
    }

    @ViewBuilder
    private var bottomFloatingDock: some View {
        let showRest = store.restTimer.isActive
        let showMusic = store.workoutMusic.isBarEnabled && !isKeyboardVisible

        if showRest || showMusic {
            Group {
                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 8) {
                        floatingDockContent(showRest: showRest, showMusic: showMusic)
                    }
                } else {
                    floatingDockContent(showRest: showRest, showMusic: showMusic)
                }
            }
            .frame(maxWidth: layout.isWide ? 520 : 440)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func floatingDockContent(showRest: Bool, showMusic: Bool) -> some View {
        VStack(spacing: 8) {
            if showRest {
                RestTimerDockView(
                    restTimer: store.restTimer,
                    onAdjust: { delta in
                        store.restTimer.adjust(by: delta)
                        store.syncRestTimerMetadataToDraft()
                    },
                    onSkip: {
                        store.restTimer.clear()
                        store.syncRestTimerMetadataToDraft()
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showMusic {
                WorkoutMusicBarView(
                    musicManager: store.workoutMusic,
                    audioManager: store.audioManager
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var workoutOptionsMenu: some View {
        Menu {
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
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Circle())
        }
        .accessibilityLabel(L10n.string("Workout options", locale: store.resolvedLocale))
    }

    private var timerToggleButton: some View {
        Button {
            if store.restTimer.isActive {
                store.restTimer.clear()
            } else {
                store.restTimer.start(seconds: 90)
            }
            store.syncRestTimerMetadataToDraft()
        } label: {
            Image(systemName: "timer")
                .font(.callout.weight(.semibold))
                .foregroundStyle(store.restTimer.isActive ? AppTheme.tealCyan : .primary)
                .frame(width: 38, height: 38)
                .background(store.restTimer.isActive ? AppTheme.tealCyan.opacity(0.15) : AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
    }

    @ViewBuilder
    private var finishWorkoutButton: some View {
        if #available(iOS 26.0, *) {
            Button("Finish") {
                if !store.finishActiveWorkout() {
                    saveWarning = L10n.string("Complete at least one set (tap the checkmark) before finishing.")
                } else {
                    saveWarning = nil
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.glassProminent)
            .tint(AppTheme.electricBlue)
        } else {
            Button("Finish") {
                if !store.finishActiveWorkout() {
                    saveWarning = L10n.string("Complete at least one set (tap the checkmark) before finishing.")
                } else {
                    saveWarning = nil
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(AppTheme.electricBlue)
            .clipShape(Capsule())
            .buttonStyle(.plain)
        }
    }

    private func compactMetricChip(value: String, label: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .nativeNumeric(.subheadline, weight: .bold)
                .foregroundStyle(color)
                .lineLimit(1)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(Capsule())
    }

    private func metricCell(title: String, value: String, unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .nativeNumeric(.title2, weight: .bold)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private func exerciseCard(exLog: WorkoutExerciseLog) -> some View {
        let def = exerciseMap[exLog.exerciseId]
        let kind = def?.kind ?? .strength
        let prevSets = AnalyticsEngine.getLastExerciseSets(workouts: store.appData.workouts, exerciseId: exLog.exerciseId)
        let showNote = openNoteIDs.contains(exLog.id) || !(exLog.note?.isEmpty ?? true)
        let isWide = layout.usesWideSetRow
        let groups = SetGrouping.buildGroups(from: exLog.sets)

        VStack(alignment: .leading, spacing: layout.isCompactHeight ? 10 : 12) {
            // Exercise Header
            HStack(alignment: .center, spacing: 10) {
                Button {
                    if let def { detailExercise = def }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: kind == .cardio ? "figure.run" : "dumbbell.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                            .frame(width: 40, height: 40)
                            .background(AppTheme.electricBlue.opacity(0.12))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? exLog.exerciseId)
                                    .font(.headline)
                                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                    .lineLimit(1)
                                if def?.isUnilateral == true {
                                    Text("×2 vol")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(AppTheme.electricBlue.opacity(0.12))
                                        .clipShape(Capsule())
                                }
                            }
                            Text("\(def?.muscleGroup.localizedName ?? L10n.string("Strength")) · \(ExerciseLocalization.localizedEquipment(def?.equipment ?? "Gym"))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .matchedZoomSourceIfAvailable(id: exLog.exerciseId, in: exerciseDetailNamespace)

                if layout.isWide {
                    restPillButton(exLog: exLog)
                    notePillButton(exLog: exLog)
                }

                Button {
                    store.updateActiveDraft { d in
                        d.exercises.removeAll { $0.id == exLog.id }
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
            }

            if !layout.isWide {
                HStack(spacing: 8) {
                    restPillButton(exLog: exLog)
                    notePillButton(exLog: exLog)
                }
            }

            if showNote {
                TextField(
                    "Add form cue or note...",
                    text: Binding(
                        get: { exLog.note ?? "" },
                        set: { newNote in
                            store.updateActiveDraft { d in
                                if let i = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                                    d.exercises[i].note = newNote
                                }
                            }
                        }
                    )
                )
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Column Header
            HStack(spacing: isWide ? SetRowMetrics.wideSpacing : SetRowMetrics.compactSpacing) {
                Text("Set")
                    .frame(width: isWide ? SetRowMetrics.wideBadgeWidth : SetRowMetrics.compactBadgeWidth)
                Text("Previous")
                    .frame(
                        minWidth: isWide ? SetRowMetrics.widePreviousMinWidth : SetRowMetrics.compactPreviousWidth,
                        maxWidth: isWide ? .infinity : SetRowMetrics.compactPreviousWidth,
                        alignment: isWide ? .center : .leading
                    )
                if kind != .reps {
                    Text(kind == .cardio ? "Dist (\(dUnit.rawValue))" : "Weight (\(wUnit.rawValue))")
                        .frame(maxWidth: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : .infinity)
                        .frame(width: isWide ? SetRowMetrics.wideWeightOrDistanceWidth : nil)
                }
                Text(kind == .cardio ? "Time" : "Reps")
                    .frame(
                        maxWidth: kind == .reps
                            ? (isWide ? SetRowMetrics.wideRepsOnlyWidth : .infinity)
                            : (isWide ? SetRowMetrics.wideRepsOrDurationWidth : (kind == .cardio ? SetRowMetrics.compactDurationWidth : SetRowMetrics.compactRepsWidth))
                    )
                    .frame(
                        width: isWide
                            ? (kind == .reps ? SetRowMetrics.wideRepsOnlyWidth : SetRowMetrics.wideRepsOrDurationWidth)
                            : (kind == .reps ? nil : (kind == .cardio ? SetRowMetrics.compactDurationWidth : SetRowMetrics.compactRepsWidth))
                    )
                if isWide {
                    Text("RPE")
                        .frame(width: SetRowMetrics.wideRPEWidth)
                }
                Text("Done")
                    .frame(width: isWide ? SetRowMetrics.wideCompleteSize : SetRowMetrics.compactCompleteSize)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, isWide ? SetRowMetrics.wideHorizontalPadding : SetRowMetrics.compactHorizontalPadding)

            // Grouped Set Rows
            ForEach(groups) { group in
                setGroupContainer(
                    group: group,
                    exLog: exLog,
                    def: def,
                    kind: kind,
                    prevSets: prevSets,
                    isWide: isWide
                )
            }

            Button {
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                        let last = d.exercises[ei].sets.last
                        let newSet = WorkoutSet(
                            id: "set_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))",
                            weightKg: last?.weightKg ?? (kind == .strength ? 20 : 0),
                            reps: last?.reps ?? 10,
                            distanceKm: last?.distanceKm,
                            durationSec: last?.durationSec,
                            completed: false
                        )
                        d.exercises[ei].sets.append(newSet)
                    }
                }
            } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }
            .buttonStyle(.liquidGlassPill)
        }
        .fitTrackCard(padding: 16)
    }

    @ViewBuilder
    private func liveCoachSection(draft: ActiveWorkoutDraft) -> some View {
        TimelineView(.periodic(from: .now, by: 30.0)) { context in
            if let outcome = lastCoachOutcome {
                liveCoachConfirmationBanner(outcome)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            } else if let prompt = LiveWorkoutCoachEngine.evaluate(
                draft: draft,
                exercises: store.appData.exercises,
                now: context.date
            ) {
                liveCoachPromptBanner(prompt)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func liveCoachPromptBanner(_ prompt: LiveCoachPrompt) -> some View {
        let accent = prompt.accentColor

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: prompt.iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 34, height: 34)
                    .background(accent.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(prompt.localizedTitle())
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(prompt.localizedMessage())
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button {
                    store.audioManager.impactLight()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.82)) {
                        store.dismissLiveCoachPrompt(prompt.id)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)
                .accessibilityLabel(L10n.string("Dismiss"))
            }

            liveCoachActionPills(prompt: prompt, accent: accent)
        }
        .padding(14)
        .background(AppTheme.cardBackground(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(accent.opacity(colorScheme == .dark ? 0.34 : 0.24), lineWidth: 1)
        )
        .shadow(
            color: colorScheme == .dark ? .clear : Color.black.opacity(0.04),
            radius: 8,
            x: 0,
            y: 2
        )
    }

    @ViewBuilder
    private func liveCoachActionPills(prompt: LiveCoachPrompt, accent: Color) -> some View {
        let primaryAction = prompt.actions.first { !$0.isDismissOnly }
        let columns = [GridItem(.adaptive(minimum: 145), spacing: 8)]

        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 8) {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(prompt.actions) { action in
                        let isPrimary = (action == primaryAction)
                        if isPrimary {
                            Button {
                                handleLiveCoachAction(action, for: prompt.id)
                            } label: {
                                Label(action.localizedTitle(), systemImage: action.iconName)
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                            }
                            .buttonStyle(.glassProminent)
                            .tint(accent)
                            .glassEffectID(action.rawValue, in: liveCoachNamespace)
                        } else {
                            Button {
                                handleLiveCoachAction(action, for: prompt.id)
                            } label: {
                                Label(action.localizedTitle(), systemImage: action.iconName)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                            }
                            .buttonStyle(.glass)
                            .tint(.primary)
                            .glassEffectID(action.rawValue, in: liveCoachNamespace)
                        }
                    }
                }
            }
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(prompt.actions) { action in
                    let isPrimary = (action == primaryAction)
                    Button {
                        handleLiveCoachAction(action, for: prompt.id)
                    } label: {
                        Label(action.localizedTitle(), systemImage: action.iconName)
                            .font(.caption.weight(isPrimary ? .bold : .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                            .foregroundStyle(isPrimary ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .background(isPrimary ? accent : AppTheme.secondarySurface(for: colorScheme))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.liquidGlassPill)
                }
            }
        }
    }

    private func liveCoachConfirmationBanner(_ outcome: LiveCoachActionOutcome) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppTheme.tealCyan)

            Text(outcome.summaryText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)

            Spacer(minLength: 4)

            if outcome.canUndo {
                Button {
                    store.audioManager.impactLight()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.82)) {
                        store.undoLiveCoachAction(outcome)
                        lastCoachOutcome = nil
                    }
                } label: {
                    Text("Undo")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.cardBackground(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.liquidGlassPill)
            }

            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                    lastCoachOutcome = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.cardBackground(for: colorScheme).opacity(0.8))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .accessibilityLabel(L10n.string("Dismiss"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.16 : 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(AppTheme.tealCyan.opacity(0.28), lineWidth: 1)
        )
    }

    private func handleLiveCoachAction(_ action: LiveCoachAction, for promptID: LiveCoachPromptID) {
        store.audioManager.impactLight()
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
            if let outcome = store.applyLiveCoachAction(action, for: promptID) {
                lastCoachOutcome = outcome
            }
        }
    }

    private func restPillButton(exLog: WorkoutExerciseLog) -> some View {
        Button {
            let current = exLog.restSec ?? 0
            let next = restOptions.first(where: { $0 > current }) ?? 0
            store.updateActiveDraft { d in
                if let i = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                    d.exercises[i].restSec = next
                }
            }
        } label: {
            let restVal = exLog.restSec ?? 0
            Label(
                restVal > 0 ? L10n.format("Rest: %llds", restVal) : L10n.string("Rest: OFF"),
                systemImage: "timer"
            )
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.liquidGlassPill)
    }

    private func notePillButton(exLog: WorkoutExerciseLog) -> some View {
        Button {
            if openNoteIDs.contains(exLog.id) {
                openNoteIDs.remove(exLog.id)
            } else {
                openNoteIDs.insert(exLog.id)
            }
        } label: {
            Label("Note", systemImage: "note.text")
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Capsule())
        }
        .buttonStyle(.liquidGlassPill)
    }

    @ViewBuilder
    private func setGroupContainer(
        group: SetDisplayGroup,
        exLog: WorkoutExerciseLog,
        def: ExerciseDefinition?,
        kind: ExerciseKind,
        prevSets: [WorkoutSet],
        isWide: Bool
    ) -> some View {
        SetGroupContainerView(group: group) { item in
            makeSetRow(item: item, exLog: exLog, def: def, kind: kind, prevSets: prevSets, isWide: isWide)
        }
    }

    private func makeSetRow(
        item: SetDisplayItem,
        exLog: WorkoutExerciseLog,
        def: ExerciseDefinition?,
        kind: ExerciseKind,
        prevSets: [WorkoutSet],
        isWide: Bool
    ) -> some View {
        let set = item.workoutSet
        let idx = item.index
        return SetRowView(
            set: set,
            index: idx,
            workingNumber: item.workingNumber,
            kind: kind,
            prevSet: idx < prevSets.count ? prevSets[idx] : nil,
            canDropSet: item.canDropSet,
            canDeleteSet: exLog.sets.count > 1,
            isWide: isWide,
            unitPreferences: store.unitPreferences,
            onUpdate: { updatedSet in
                store.updateWorkoutSet(
                    exerciseLogId: exLog.id,
                    setId: set.id,
                    updatedSet: updatedSet
                )
            },
            onToggleComplete: { completed in
                store.setWorkoutSetCompleted(
                    exerciseLogId: exLog.id,
                    setId: set.id,
                    completed: completed
                )
                saveWarning = nil
            },
            onDelete: {
                store.updateActiveDraft { d in
                    if let ei = d.exercises.firstIndex(where: { $0.id == exLog.id }) {
                        d.exercises[ei].sets.removeAll { $0.id == set.id }
                    }
                }
            }
        )
    }
}
