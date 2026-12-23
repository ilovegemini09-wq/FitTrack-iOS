import SwiftUI

private struct EstimatorInfoTarget: Identifiable {
    let id: String
    let log: WorkoutExerciseLog
    let exercise: ExerciseDefinition
}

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
    @State private var replaceTarget: WorkoutExerciseLog?
    @State private var pendingReplaceLog: WorkoutExerciseLog?
    @State private var pendingReplaceDefinition: ExerciseDefinition?
    @State private var pendingReplaceApplyToPlan = false
    @State private var showReplaceScopeAlert = false
    @State private var showReplaceSetsDialog = false
    @State private var showReorderSheet = false
    @State private var estimatorInfoTarget: EstimatorInfoTarget?
    @State private var showProfileSheet = false
    @State private var coachAutoDismissTask: Task<Void, Never>?
    @State private var coachDragOffsetY: CGFloat = 0
    @Namespace private var exerciseDetailNamespace
    @Namespace private var workoutActionsNamespace
    @Namespace private var liveCoachNamespace

    private let restOptions = [0, 60, 90, 120, 150, 180, 210, 240]

    private var exerciseMap: [String: ExerciseDefinition] {
        Dictionary(uniqueKeysWithValues: store.appData.exercises.map { ($0.id, $0) })
    }

    private var prBaselines: [String: AnalyticsEngine.ExercisePRBaseline] {
        AnalyticsEngine.computeExercisePRBaselines(
            workouts: store.appData.workouts,
            exercises: store.appData.exercises
        )
    }

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }

    public init() {}

    public var body: some View {
        if let draft = store.activeDraft {
            ScrollViewReader { scrollProxy in
                ScrollView(.vertical) {
                    VStack(spacing: 14) {
                        headerCard(draft: draft, onFinish: {
                            attemptFinishWorkout(scrollProxy: scrollProxy)
                        })
                        .id("workoutTop")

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

                    if let notice = store.lastInjuryAdaptationNotice, notice.hasContent {
                        injuryAdaptationNoticeBanner(notice)
                    }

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
                    } else if draft.exercises.contains(where: { (draft.exercisePhasesByLogID[$0.id] ?? .main) != .main }) {
                        phaseGroupedExerciseSections(draft: draft)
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

                        // Add Exercise, Finish Workout & Discard Buttons
                        if layout.isWide {
                            HStack(spacing: 12) {
                                addExerciseButton
                                bottomFinishWorkoutButton(onFinish: {
                                    attemptFinishWorkout(scrollProxy: scrollProxy)
                                })
                            }
                            discardWorkoutControls
                        } else {
                            addExerciseButton
                            bottomFinishWorkoutButton(onFinish: {
                                attemptFinishWorkout(scrollProxy: scrollProxy)
                            })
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
            }
            .overlay(alignment: .bottom) {
                bottomFloatingDock
            }
            .onAppear {
                store.workoutMusic.startMonitoring()
            }
            .onDisappear {
                store.workoutMusic.stopMonitoring()
                coachAutoDismissTask?.cancel()
                coachAutoDismissTask = nil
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
            .sensoryFeedback(.selection, trigger: store.activeDraft?.collapsedExerciseIDs)
            .sheet(isPresented: $showExercisePicker) {
                ExercisePickerSheet { selectedEx in
                    let logId = "we_\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(4))"
                    let recommendation = store.buildPreFilledSetsWithHint(for: selectedEx)
                    store.updateActiveDraft { d in
                        d.exercises.append(
                            WorkoutExerciseLog(
                                id: logId,
                                exerciseId: selectedEx.id,
                                restSec: selectedEx.kind == .cardio ? 0 : 90,
                                sets: recommendation.sets,
                                countTowardDailySteps: CardioMetricsEngine.defaultsToOffBodyTreadmill(for: selectedEx) ? true : nil
                            )
                        )
                        if let hint = recommendation.hintText, !hint.isEmpty {
                            d.recommendationHintsByExerciseID[logId] = hint
                        }
                        d.collapsedExerciseIDs.removeAll { $0 == logId }
                    }
                    saveWarning = nil
                }
            }
            .sheet(item: $replaceTarget, onDismiss: {
                presentPendingReplacePromptIfNeeded()
            }) { targetLog in
                let currentDef = exerciseMap[targetLog.exerciseId]
                ExercisePickerSheet(
                    title: "Replace Exercise",
                    initialFilter: currentDef?.muscleGroup,
                    selectionActionTitle: "Replace Exercise"
                ) { selectedEx in
                    guard selectedEx.id != targetLog.exerciseId else { return }
                    pendingReplaceLog = targetLog
                    pendingReplaceDefinition = selectedEx
                    pendingReplaceApplyToPlan = false
                    saveWarning = nil
                }
            }
            .alert(
                L10n.string("Replace Exercise"),
                isPresented: $showReplaceScopeAlert
            ) {
                Button(L10n.string("Switch Only for Today")) {
                    pendingReplaceApplyToPlan = false
                    continueAfterScopeSelection()
                }
                Button(L10n.string("Switch for All")) {
                    pendingReplaceApplyToPlan = true
                    continueAfterScopeSelection()
                }
                Button(L10n.string("Cancel"), role: .cancel) {
                    clearPendingReplace()
                }
            } message: {
                Text("Do you want to switch this exercise for the entire plan?")
            }
            .confirmationDialog(
                L10n.string("Replace Exercise"),
                isPresented: $showReplaceSetsDialog,
                titleVisibility: .visible
            ) {
                if let log = pendingReplaceLog {
                    let oldKind = exerciseMap[log.exerciseId]?.kind ?? .strength
                    if let newDef = pendingReplaceDefinition, oldKind == newDef.kind {
                        Button(L10n.string("Keep Logged Sets")) {
                            performPendingReplace(preserveLoggedSets: true)
                        }
                    }
                    Button(L10n.string("Reset to New Exercise"), role: .destructive) {
                        performPendingReplace(preserveLoggedSets: false)
                    }
                }
                Button(L10n.string("Cancel"), role: .cancel) {
                    clearPendingReplace()
                }
            } message: {
                Text("This exercise already has completed sets. Keep them or start fresh with the new exercise's history?")
            }
            .sheet(isPresented: $showReorderSheet) {
                ReorderExercisesSheet(exercises: draft.exercises) { reordered in
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        store.updateActiveDraft { d in
                            d.exercises = reordered
                        }
                    }
                }
            }
            .sheet(item: $estimatorInfoTarget) { target in
                TreadmillEstimatorInfoSheet(
                    exerciseLog: target.log,
                    exercise: target.exercise,
                    onOpenProfile: { showProfileSheet = true }
                )
            }
            .sheet(isPresented: $showProfileSheet) {
                PersonalProfileSheet()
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
    private func bottomFinishWorkoutButton(onFinish: @escaping () -> Void) -> some View {
        if #available(iOS 26.0, *) {
            Button(action: onFinish) {
                Label("Finish Workout", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .tint(AppTheme.tealCyan)
        } else {
            Button(action: onFinish) {
                Label("Finish Workout", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: layout.isCompactHeight ? 44 : 48)
                    .background(AppTheme.tealCyan)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func attemptFinishWorkout(scrollProxy: ScrollViewProxy) {
        if !store.finishActiveWorkout() {
            saveWarning = L10n.string("Complete at least one set (tap the checkmark) before finishing.")
            withAnimation(.easeInOut(duration: 0.25)) {
                scrollProxy.scrollTo("workoutTop", anchor: .top)
            }
        } else {
            saveWarning = nil
        }
    }

    private func presentPendingReplacePromptIfNeeded() {
        guard let log = pendingReplaceLog, pendingReplaceDefinition != nil else { return }
        if let active = store.activeDraft, store.canApplyExerciseSwapToPlan(in: active) {
            showReplaceScopeAlert = true
        } else if log.sets.contains(where: \.completed) {
            showReplaceSetsDialog = true
        } else {
            performPendingReplace(preserveLoggedSets: false)
        }
    }

    private func continueAfterScopeSelection() {
        guard let log = pendingReplaceLog else {
            clearPendingReplace()
            return
        }
        if log.sets.contains(where: \.completed) {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                guard pendingReplaceLog != nil, pendingReplaceDefinition != nil else { return }
                showReplaceSetsDialog = true
            }
        } else {
            performPendingReplace(preserveLoggedSets: false)
        }
    }

    private func performPendingReplace(preserveLoggedSets: Bool) {
        guard let log = pendingReplaceLog, let newDef = pendingReplaceDefinition else {
            clearPendingReplace()
            return
        }
        let applyToPlan = pendingReplaceApplyToPlan
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            store.replaceActiveExercise(
                exerciseLogId: log.id,
                with: newDef,
                preserveLoggedSets: preserveLoggedSets,
                applyToPlan: applyToPlan
            )
        }
        clearPendingReplace()
    }

    private func clearPendingReplace() {
        pendingReplaceLog = nil
        pendingReplaceDefinition = nil
        pendingReplaceApplyToPlan = false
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
    private func headerCard(draft: ActiveWorkoutDraft, onFinish: @escaping () -> Void) -> some View {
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
                VStack(alignment: .leading, spacing: 10) {
                    TextField(
                        "Workout Title",
                        text: Binding(
                            get: { draft.title },
                            set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                        )
                    )
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 12) {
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

                        Spacer(minLength: 8)

                        timerToggleButton

                        musicBarToggleButton

                        reorderExercisesButton

                        injuryReportButton

                        finishWorkoutButton(onFinish: onFinish)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    TextField(
                        "Workout Title",
                        text: Binding(
                            get: { draft.title },
                            set: { newTitle in store.updateActiveDraft { $0.title = newTitle } }
                        )
                    )
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        timerToggleButton

                        musicBarToggleButton

                        reorderExercisesButton

                        injuryReportButton

                        Spacer(minLength: 6)

                        finishWorkoutButton(onFinish: onFinish)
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
        let showCoachArea = !isKeyboardVisible

        if showRest || showMusic || showCoachArea {
            Group {
                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 8) {
                        floatingDockContent(showRest: showRest, showMusic: showMusic, showCoach: showCoachArea)
                    }
                } else {
                    floatingDockContent(showRest: showRest, showMusic: showMusic, showCoach: showCoachArea)
                }
            }
            .frame(maxWidth: layout.isWide ? 520 : 440)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func floatingDockContent(showRest: Bool, showMusic: Bool, showCoach: Bool) -> some View {
        VStack(spacing: 8) {
            if showCoach, let draft = store.activeDraft {
                liveCoachBottomPopup(draft: draft)
            }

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

    private var reorderExercisesButton: some View {
        let canReorder = (store.activeDraft?.exercises.count ?? 0) > 1
        return Button {
            store.audioManager.impactLight()
            showReorderSheet = true
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 38, height: 38)
                .background(AppTheme.secondarySurface(for: colorScheme))
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
        .opacity(canReorder ? 1.0 : 0.38)
        .disabled(!canReorder)
        .accessibilityLabel(L10n.string("Reorder Exercises", locale: store.resolvedLocale))
    }

    @ViewBuilder
    private func injuryAdaptationNoticeBanner(_ notice: InjuryAdaptationNotice) -> some View {
        let locale = store.resolvedLocale
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "shield.checkered")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.tealCyan)
                Text(
                    !notice.swappedPairs.isEmpty
                        ? L10n.format("Adapted for %@", locale: locale, notice.areasLabel)
                        : (notice.restoredCount > 0
                            ? L10n.format("Restored %lld exercise(s)", locale: locale, notice.restoredCount)
                            : L10n.format("Adjusted for %@", locale: locale, notice.areasLabel))
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                Spacer()
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        store.dismissInjuryAdaptationNotice()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("Dismiss", locale: locale))
            }

            if !notice.swappedPairs.isEmpty {
                let preview = notice.swappedPairs.prefix(3).map { "\($0.fromName) → \($0.toName)" }.joined(separator: " · ")
                Text(preview)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if !notice.flaggedStartedNames.isEmpty {
                Text(L10n.format("Review started/flagged: %@", locale: locale, notice.flaggedStartedNames.joined(separator: ", ")))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xF59E0B))
                    .lineLimit(2)
            }
            if notice.gentleAdjustedCount > 0 {
                Text(L10n.format("Lightened %lld exercise(s) to gentle load", locale: locale, notice.gentleAdjustedCount))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.14 : 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AppTheme.tealCyan.opacity(0.28), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func injuryExerciseWarningBar(
        exLog: WorkoutExerciseLog,
        def: ExerciseDefinition,
        assessment: InjuryExerciseAssessment
    ) -> some View {
        let locale = store.resolvedLocale
        let isAvoid = assessment.riskLevel == .avoid
        let accent: Color = isAvoid ? Color(hex: 0xEF4444) : Color(hex: 0xF59E0B)
        let hasCompleted = exLog.sets.contains(where: \.completed)

        HStack(spacing: 8) {
            Image(systemName: isAvoid ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)

            VStack(alignment: .leading, spacing: 1) {
                Text(isAvoid ? L10n.string("Avoid", locale: locale) : L10n.string("Caution", locale: locale))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(accent)
                if let reason = assessment.localizedReason(locale: locale) {
                    Text(reason)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            Button {
                store.audioManager.impactLight()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    _ = store.swapActiveExerciseToSafeAlternative(exerciseLogId: exLog.id)
                }
            } label: {
                Text("Swap Safe")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            if !hasCompleted {
                Button {
                    store.audioManager.impactLight()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.removeActiveExercise(exerciseLogId: exLog.id)
                    }
                } label: {
                    Text("Remove")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(accent.opacity(0.14))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(accent.opacity(colorScheme == .dark ? 0.14 : 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var injuryReportButton: some View {
        let isActive = store.injuryProfile.isActive
        return Button {
            store.audioManager.impactLight()
            showInjurySheet = true
        } label: {
            Image(systemName: "bandage.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(isActive ? Color(hex: 0xF59E0B) : .primary)
                .frame(width: 38, height: 38)
                .background(
                    isActive
                        ? Color(hex: 0xF59E0B).opacity(colorScheme == .dark ? 0.22 : 0.14)
                        : AppTheme.secondarySurface(for: colorScheme)
                )
                .clipShape(Circle())
        }
        .buttonStyle(.liquidGlassIcon)
        .accessibilityLabel(
            isActive
                ? L10n.string("Update Injury & Recovery", locale: store.resolvedLocale)
                : L10n.string("Report Injury / Joint Pain", locale: store.resolvedLocale)
        )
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
    private func finishWorkoutButton(onFinish: @escaping () -> Void) -> some View {
        if #available(iOS 26.0, *) {
            Button("Finish", action: onFinish)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.glassProminent)
                .tint(AppTheme.electricBlue)
        } else {
            Button("Finish", action: onFinish)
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
        let isCollapsed = store.activeDraft?.collapsedExerciseIDs.contains(exLog.id) ?? false
        let completedCount = exLog.sets.filter(\.completed).count
        let allDone = !exLog.sets.isEmpty && completedCount == exLog.sets.count
        let recHint = store.activeDraft?.recommendationHintsByExerciseID[exLog.id]

        VStack(alignment: .leading, spacing: layout.isCompactHeight ? 10 : 12) {
            // Exercise Header
            HStack(alignment: .center, spacing: 6) {
                Button {
                    if let def { detailExercise = def }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: allDone ? "checkmark" : (kind == .cardio ? "figure.run" : "dumbbell.fill"))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(allDone ? Color.white : AppTheme.adaptiveBlue(for: colorScheme))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 40, height: 40)
                            .background(allDone ? AppTheme.tealCyan : AppTheme.electricBlue.opacity(0.12))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(def.map { ExerciseLocalization.localizedName(for: $0) } ?? exLog.exerciseId)
                                    .font(.headline)
                                    .foregroundStyle(allDone ? AppTheme.tealCyan : AppTheme.adaptiveBlue(for: colorScheme))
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
                            Text(collapsedSubtitle(def: def, exLog: exLog, kind: kind, allDone: allDone, isCollapsed: isCollapsed))
                                .font(.caption)
                                .foregroundStyle(allDone && isCollapsed ? AppTheme.tealCyan : .secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .matchedZoomSourceIfAvailable(id: exLog.exerciseId, in: exerciseDetailNamespace)

                if layout.isWide && !isCollapsed {
                    restPillButton(exLog: exLog)
                    notePillButton(exLog: exLog)
                }

                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                        store.toggleExerciseCollapsed(exerciseLogId: exLog.id)
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isCollapsed ? 0 : 180))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    isCollapsed
                        ? L10n.string("Expand exercise", locale: store.resolvedLocale)
                        : L10n.string("Minimize exercise", locale: store.resolvedLocale)
                )

                exerciseCardMenu(exLog: exLog)
            }

            if !exLog.sets.isEmpty {
                if isCollapsed {
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            store.toggleExerciseCollapsed(exerciseLogId: exLog.id)
                        }
                    } label: {
                        exerciseProgressStrip(sets: exLog.sets)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("Expand exercise", locale: store.resolvedLocale))
                } else {
                    exerciseProgressStrip(sets: exLog.sets)
                }
            }

            if store.injuryProfile.isActive,
               let originId = store.activeDraft?.injurySwapOriginByLogID[exLog.id] {
                let originName = (exerciseMap[originId] ?? SeedData.defaultExercises.first(where: { $0.id == originId }))
                    .map { ExerciseLocalization.localizedName(for: $0, locale: store.resolvedLocale) } ?? originId
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.tealCyan)
                    Text(L10n.format("Swapped from %@ for %@", locale: store.resolvedLocale, originName, store.injuryProfile.areasLabel(locale: store.resolvedLocale)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.14 : 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if store.injuryProfile.isActive,
               let def,
               case let assessment = InjurySafetyEngine.assess(def, against: store.injuryProfile),
               assessment.riskLevel != .safe {
                injuryExerciseWarningBar(exLog: exLog, def: def, assessment: assessment)
            }

            if !isCollapsed {
                if let recHint, !recHint.isEmpty, !allDone {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        Text(recHint)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .transition(.opacity)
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
                                completed: false,
                                inclinePercent: kind == .cardio ? last?.inclinePercent : nil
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

                if let def, CardioMetricsEngine.supportsTreadmillMetrics(for: def) {
                    treadmillEstimationFooter(exLog: exLog, def: def)
                }
            }
        }
        .fitTrackCard(padding: isCollapsed ? 14 : 16)
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: isCollapsed)
    }

    private func collapsedSubtitle(
        def: ExerciseDefinition?,
        exLog: WorkoutExerciseLog,
        kind: ExerciseKind,
        allDone: Bool,
        isCollapsed: Bool
    ) -> String {
        let baseMeta = "\(def?.muscleGroup.localizedName ?? L10n.string("Strength")) · \(ExerciseLocalization.localizedEquipment(def?.equipment ?? "Gym"))"
        guard isCollapsed else { return baseMeta }

        if allDone {
            let bestText = bestSetSummary(for: exLog.sets, kind: kind)
            return "\(baseMeta) · \(L10n.format("Best: %@", locale: store.resolvedLocale, bestText))"
        }
        if let targetSet = exLog.sets.first(where: { !$0.completed && $0.setType != .warmup }) ?? exLog.sets.first(where: { !$0.completed }) {
            let targetText = formatCompactSetSummary(targetSet, kind: kind)
            return "\(baseMeta) · \(L10n.format("Suggested: %@", locale: store.resolvedLocale, targetText))"
        }
        return baseMeta
    }

    private func bestSetSummary(for sets: [WorkoutSet], kind: ExerciseKind) -> String {
        let working = sets.filter { $0.completed && $0.setType != .warmup }
        let pool = working.isEmpty ? sets.filter(\.completed) : working
        guard let first = pool.first else { return "—" }

        switch kind {
        case .cardio:
            let best = pool.max { ($0.distanceKm ?? 0) < ($1.distanceKm ?? 0) } ?? first
            return formatCompactSetSummary(best, kind: kind)
        case .reps:
            let best = pool.max { $0.reps < $1.reps } ?? first
            return formatCompactSetSummary(best, kind: kind)
        case .strength:
            let best = pool.max {
                AnalyticsEngine.estimate1RM(weightKg: $0.weightKg, reps: $0.reps)
                    < AnalyticsEngine.estimate1RM(weightKg: $1.weightKg, reps: $1.reps)
            } ?? first
            return formatCompactSetSummary(best, kind: kind)
        }
    }

    private func formatCompactSetSummary(_ s: WorkoutSet, kind: ExerciseKind) -> String {
        switch kind {
        case .cardio:
            let dist = UnitConverter.formatDistanceWithUnit(s.distanceKm ?? 0, unit: dUnit)
            let dur = DurationInputFormatter.formatAdaptive(s.durationSec ?? 0)
            return (s.distanceKm ?? 0) > 0 ? "\(dist) · \(dur)" : dur
        case .reps:
            return L10n.format("%lld reps", locale: store.resolvedLocale, s.reps)
        case .strength:
            let w = UnitConverter.formatWeightValue(s.weightKg, unit: wUnit)
            return "\(w) \(wUnit.rawValue) × \(s.reps)"
        }
    }

    @ViewBuilder
    private func exerciseCardMenu(exLog: WorkoutExerciseLog) -> some View {
        let exercises = store.activeDraft?.exercises ?? []
        let index = exercises.firstIndex(where: { $0.id == exLog.id })
        let canMoveUp = (index ?? 0) > 0
        let canMoveDown = index.map { $0 < exercises.count - 1 } ?? false

        Menu {
            Button {
                replaceTarget = exLog
            } label: {
                Label("Replace Exercise", systemImage: "arrow.triangle.2.circlepath")
            }

            if exercises.count > 1 {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.moveActiveExercise(id: exLog.id, direction: -1)
                    }
                } label: {
                    Label("Move Up", systemImage: "arrow.up")
                }
                .disabled(!canMoveUp)

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.moveActiveExercise(id: exLog.id, direction: 1)
                    }
                } label: {
                    Label("Move Down", systemImage: "arrow.down")
                }
                .disabled(!canMoveDown)

                Button {
                    showReorderSheet = true
                } label: {
                    Label("Reorder Exercises…", systemImage: "arrow.up.arrow.down")
                }
            }

            Divider()

            Button(role: .destructive) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    store.updateActiveDraft { d in
                        d.exercises.removeAll { $0.id == exLog.id }
                    }
                }
            } label: {
                Label("Remove Exercise", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 44)
                .contentShape(Circle())
        }
        .accessibilityLabel(L10n.string("Exercise options"))
    }

    @ViewBuilder
    private func treadmillEstimationFooter(exLog: WorkoutExerciseLog, def: ExerciseDefinition) -> some View {
        let biometrics = store.resolvedBiometrics()
        let custom = store.hasCustomHeightAndWeight()
        let estimates = exLog.sets.compactMap {
            CardioMetricsEngine.estimateSet(
                $0,
                exercise: def,
                explicitGait: exLog.cardioGait,
                biometrics: biometrics,
                hasCustomHeight: custom.hasHeight,
                hasCustomWeight: custom.hasWeight
            )
        }
        let totalSteps = estimates.reduce(0) { $0 + $1.steps }
        let primary = estimates.first
        let activeGait = exLog.cardioGait ?? primary?.gait ?? CardioMetricsEngine.defaultGait(for: def)
        let countSteps = exLog.countTowardDailySteps ?? false

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "shoeprints.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.skyAccent)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(totalSteps > 0 ? "~\(UnitConverter.formatInteger(Double(totalSteps)))" : "—")
                            .nativeNumeric(.subheadline, weight: .bold)
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                        Text("est. steps")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    if let primary, primary.cadenceSpm > 0 {
                        Text("~\(primary.cadenceSpm) spm · \(primary.method.localizedTitle(locale: store.resolvedLocale))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                // Walk / Run Gait Toggle Pill
                Button {
                    let nextGait: CardioGait = (activeGait == .walking) ? .running : .walking
                    store.setActiveExerciseCardioGait(exerciseLogId: exLog.id, gait: nextGait)
                } label: {
                    Text(activeGait.localizedName(locale: store.resolvedLocale))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.electricBlue.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    estimatorInfoTarget = EstimatorInfoTarget(id: exLog.id, log: exLog, exercise: def)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("Step estimator details"))
            }

            Toggle(
                isOn: Binding(
                    get: { countSteps },
                    set: { enabled in
                        store.setActiveExerciseCountTowardDailySteps(exerciseLogId: exLog.id, enabled: enabled)
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Add to Daily Steps")
                        .font(.caption.weight(.semibold))
                    Text("Count off-body treadmill steps toward Home goal")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(AppTheme.skyAccent)

            if !custom.hasHeight || !custom.hasWeight {
                Button {
                    showProfileSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.crop.circle.badge.exclamationmark")
                            .font(.caption.weight(.semibold))
                        Text("Set height & weight in Profile for sharper steps")
                            .font(.caption2.weight(.medium))
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func liveCoachBottomPopup(draft: ActiveWorkoutDraft) -> some View {
        TimelineView(.periodic(from: .now, by: 30.0)) { context in
            if let outcome = lastCoachOutcome {
                liveCoachConfirmationBanner(outcome)
                    .offset(y: max(0, coachDragOffsetY))
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { val in
                                if val.translation.height > 0 {
                                    coachDragOffsetY = val.translation.height
                                }
                            }
                            .onEnded { val in
                                if val.translation.height > 44 {
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                                        lastCoachOutcome = nil
                                        coachDragOffsetY = 0
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                        coachDragOffsetY = 0
                                    }
                                }
                            }
                    )
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else if let prompt = LiveWorkoutCoachEngine.evaluate(
                draft: draft,
                exercises: store.appData.exercises,
                now: context.date
            ) {
                liveCoachPromptBanner(prompt)
                    .offset(y: max(0, coachDragOffsetY))
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { val in
                                if val.translation.height > 0 {
                                    coachDragOffsetY = val.translation.height
                                }
                            }
                            .onEnded { val in
                                if val.translation.height > 44 {
                                    store.audioManager.impactLight()
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                                        store.dismissLiveCoachPrompt(prompt.id)
                                        coachDragOffsetY = 0
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                        coachDragOffsetY = 0
                                    }
                                }
                            }
                    )
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func liveCoachPromptBanner(_ prompt: LiveCoachPrompt) -> some View {
        let accent = prompt.accentColor

        let cardBody = VStack(alignment: .leading, spacing: 10) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 34, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, -4)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: prompt.iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 34, height: 34)
                    .background(accent.opacity(0.16))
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
                        .font(.caption2.weight(.bold))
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

        if #available(iOS 26.0, *) {
            cardBody
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 16, x: 0, y: 6)
        } else {
            cardBody
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(accent.opacity(colorScheme == .dark ? 0.34 : 0.24), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 14, x: 0, y: 6)
        }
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

    @ViewBuilder
    private func liveCoachConfirmationBanner(_ outcome: LiveCoachActionOutcome) -> some View {
        let toastBody = HStack(spacing: 8) {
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
                    coachAutoDismissTask?.cancel()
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
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.liquidGlassPill)
            }

            Button {
                coachAutoDismissTask?.cancel()
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                    lastCoachOutcome = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Circle())
            }
            .buttonStyle(.liquidGlassIcon)
            .accessibilityLabel(L10n.string("Dismiss"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)

        if #available(iOS 26.0, *) {
            toastBody
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.10), radius: 12, x: 0, y: 4)
        } else {
            toastBody
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(AppTheme.tealCyan.opacity(0.32), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.10), radius: 12, x: 0, y: 4)
        }
    }

    private func handleLiveCoachAction(_ action: LiveCoachAction, for promptID: LiveCoachPromptID) {
        store.audioManager.impactLight()
        coachAutoDismissTask?.cancel()
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82)) {
            if let outcome = store.applyLiveCoachAction(action, for: promptID) {
                lastCoachOutcome = outcome
                coachDragOffsetY = 0
                coachAutoDismissTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(8))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.84)) {
                        lastCoachOutcome = nil
                    }
                }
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

    private func exerciseProgressStrip(sets: [WorkoutSet]) -> some View {
        let completedCount = sets.filter(\.completed).count
        let totalCount = max(1, sets.count)
        let progress = Double(completedCount) / Double(totalCount)
        let allDone = completedCount == sets.count && !sets.isEmpty
        let barColor = allDone ? AppTheme.tealCyan : AppTheme.adaptiveBlue(for: colorScheme)

        return HStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppTheme.secondarySurface(for: colorScheme))
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 3.5)

            HStack(spacing: 3) {
                if allDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.tealCyan)
                        .transition(.scale.combined(with: .opacity))
                }
                Text("\(completedCount)/\(sets.count)")
                    .nativeNumeric(.caption2, weight: .semibold)
                    .foregroundStyle(allDone ? AppTheme.tealCyan : Color.secondary)
            }
            .fixedSize()
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: completedCount)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: sets.count)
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
        let isTreadmill = CardioMetricsEngine.supportsTreadmillMetrics(for: def)
        let estCal = isTreadmill
            ? CardioMetricsEngine.estimateSet(
                set,
                exercise: def,
                explicitGait: exLog.cardioGait,
                biometrics: store.resolvedBiometrics()
            )?.estimatedActiveKcal
            : CardioMetricsEngine.estimateCaloriesForCardioSet(
                set,
                exercise: def,
                explicitGait: exLog.cardioGait,
                biometrics: store.resolvedBiometrics()
            )
        let isPR = AnalyticsEngine.isLivePRSet(
            set,
            kind: kind,
            baseline: prBaselines[exLog.exerciseId]
        )
        let isRecommended = !(store.activeDraft?.manuallyEditedSetIDs.contains(set.id) ?? false)
        return SetRowView(
            set: set,
            index: idx,
            workingNumber: item.workingNumber,
            kind: kind,
            prevSet: idx < prevSets.count ? prevSets[idx] : nil,
            canDropSet: item.canDropSet,
            canDeleteSet: exLog.sets.count > 1,
            isWide: isWide,
            supportsTreadmillMetrics: isTreadmill,
            estimatedCaloriesPlaceholder: estCal,
            isLivePR: isPR,
            isRecommended: isRecommended,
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
                if completed,
                   let draft = store.activeDraft,
                   draft.exercises.count > 1,
                   let updatedEx = draft.exercises.first(where: { $0.id == exLog.id }),
                   !updatedEx.sets.isEmpty,
                   updatedEx.sets.allSatisfy(\.completed) {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(650))
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            store.autoAdvanceAfterExerciseFinished(exerciseLogId: exLog.id)
                        }
                    }
                }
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

    @ViewBuilder
    private func phaseGroupedExerciseSections(draft: ActiveWorkoutDraft) -> some View {
        let warmupLogs = draft.exercises.filter { (draft.exercisePhasesByLogID[$0.id] ?? .main) == .warmup }
        let mainLogs = draft.exercises.filter { (draft.exercisePhasesByLogID[$0.id] ?? .main) == .main }
        let cooldownLogs = draft.exercises.filter { (draft.exercisePhasesByLogID[$0.id] ?? .main) == .cooldown }

        if !warmupLogs.isEmpty {
            let hasIncomplete = warmupLogs.contains { !$0.sets.allSatisfy(\.completed) }
            WorkoutPhaseSectionHeader(
                phase: .warmup,
                countText: L10n.format("%lld drills", locale: store.resolvedLocale, warmupLogs.count),
                skipTitle: hasIncomplete ? L10n.string("Skip Warm-Up", locale: store.resolvedLocale) : nil,
                onSkip: hasIncomplete ? {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        store.skipWorkoutPhase(.warmup)
                    }
                } : nil
            )
            ForEach(warmupLogs) { exLog in
                MobilityChecklistCardView(
                    exLog: exLog,
                    exercise: exerciseMap[exLog.exerciseId],
                    phase: .warmup,
                    targetHoldSec: draft.targetHoldSecByLogID[exLog.id],
                    onInspect: {
                        if let def = exerciseMap[exLog.exerciseId] {
                            detailExercise = def
                        }
                    },
                    onToggleComplete: {
                        store.toggleMobilityExerciseCompleted(logId: exLog.id)
                    },
                    onSkip: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.skipMobilityExercise(logId: exLog.id)
                        }
                    }
                )
            }
        }

        if !mainLogs.isEmpty {
            WorkoutPhaseSectionHeader(
                phase: .main,
                countText: L10n.format("%lld lifts", locale: store.resolvedLocale, mainLogs.count)
            )
            if layout.workoutExerciseColumns == 2 {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
                LazyVGrid(columns: cols, alignment: .leading, spacing: 14) {
                    ForEach(mainLogs) { exLog in
                        exerciseCard(exLog: exLog)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            } else {
                ForEach(mainLogs) { exLog in
                    exerciseCard(exLog: exLog)
                }
            }
        }

        if !cooldownLogs.isEmpty {
            let hasIncomplete = cooldownLogs.contains { !$0.sets.allSatisfy(\.completed) }
            WorkoutPhaseSectionHeader(
                phase: .cooldown,
                countText: L10n.format("%lld stretches", locale: store.resolvedLocale, cooldownLogs.count),
                skipTitle: hasIncomplete ? L10n.string("Skip Cool-Down", locale: store.resolvedLocale) : nil,
                onSkip: hasIncomplete ? {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        store.skipWorkoutPhase(.cooldown)
                    }
                } : nil
            )
            ForEach(cooldownLogs) { exLog in
                MobilityChecklistCardView(
                    exLog: exLog,
                    exercise: exerciseMap[exLog.exerciseId],
                    phase: .cooldown,
                    targetHoldSec: draft.targetHoldSecByLogID[exLog.id],
                    onInspect: {
                        if let def = exerciseMap[exLog.exerciseId] {
                            detailExercise = def
                        }
                    },
                    onToggleComplete: {
                        store.toggleMobilityExerciseCompleted(logId: exLog.id)
                    },
                    onSkip: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.skipMobilityExercise(logId: exLog.id)
                        }
                    }
                )
            }
        }
    }
}
