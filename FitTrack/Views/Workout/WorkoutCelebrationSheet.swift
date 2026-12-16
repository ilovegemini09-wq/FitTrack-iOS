import Charts
import SwiftUI

public struct WorkoutCelebrationSheet: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let session: WorkoutSession
    public let context: CompletedWorkoutContext?
    public let onDone: () -> Void

    @State private var weightText: String = ""
    @State private var hasEditedWeight = false
    @State private var isLoadingInitialWeight = false
    @State private var cachedInsights: CelebrationInsights?
    @State private var selectedEffort: WorkoutEffortFeedback?
    @State private var selectedCoachAction: CoachAdjustmentAction?

    // Trophy achievement animation state
    @State private var trophyOffsetY: CGFloat = 34
    @State private var trophyScale: CGFloat = 0.35
    @State private var trophyOpacity: Double = 0
    @State private var trophyRotation: Double = 0
    @State private var sheenOffset: CGFloat = -90
    @State private var auraScale1: CGFloat = 0.75
    @State private var auraOpacity1: Double = 0
    @State private var auraScale2: CGFloat = 0.75
    @State private var auraOpacity2: Double = 0
    @State private var sparkleVisible = false
    @State private var statsCountProgress: Double = 0
    @State private var statsOpacity: Double = 0

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    private var insights: CelebrationInsights {
        cachedInsights ?? AnalyticsEngine.computeCelebrationInsights(
            session: session,
            previousWorkouts: store.appData.workouts.filter { $0.id != session.id },
            exercises: store.appData.exercises,
            goals: store.appData.goals
        )
    }

    public init(
        session: WorkoutSession,
        context: CompletedWorkoutContext? = nil,
        onDone: @escaping () -> Void
    ) {
        self.session = session
        self.context = context
        self.onDone = onDone
    }

    public var body: some View {
        let data = insights

        ResponsiveLayoutReader { sheetLayout in
            NavigationStack {
                ZStack {
                    ScrollView(.vertical) {
                        Group {
                            if sheetLayout.isWide {
                                HStack(alignment: .top, spacing: 14) {
                                    VStack(spacing: 12) {
                                        trophyHeroHeader(compact: sheetLayout.isCompactHeight)
                                        keyTotalsRow(data: data)
                                        cardioSummaryCardIfPresent
                                        bodyweightQuickLogCard
                                    }
                                    .frame(maxWidth: .infinity)

                                    VStack(spacing: 12) {
                                        effortRatingCard(data: data)
                                        trainerCheckInCard
                                        if !data.brokenPRs.isEmpty {
                                            brokenPRsCard(data: data)
                                        }
                                        if !data.sparklinePoints.isEmpty, let name = data.featuredExerciseName {
                                            sparklineCard(data: data, name: name)
                                        }
                                        if !data.overloadTips.isEmpty {
                                            overloadTipsCard(data: data)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            } else {
                                VStack(spacing: 16) {
                                    trophyHeroHeader(compact: false)
                                    keyTotalsRow(data: data)
                                    cardioSummaryCardIfPresent
                                    bodyweightQuickLogCard
                                    effortRatingCard(data: data)
                                    trainerCheckInCard
                                    if !data.brokenPRs.isEmpty {
                                        brokenPRsCard(data: data)
                                    }
                                    if !data.sparklinePoints.isEmpty, let name = data.featuredExerciseName {
                                        sparklineCard(data: data, name: name)
                                    }
                                    if !data.overloadTips.isEmpty {
                                        overloadTipsCard(data: data)
                                    }
                                }
                            }
                        }
                        .responsivePageContainer(
                            sheetLayout,
                            topPadding: sheetLayout.isCompactHeight ? 8 : 16,
                            bottomPadding: 16
                        )
                    }

                    ConfettiOverlayView()
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                .modifier(
                    CelebrationBottomBarModifier(
                        isWide: sheetLayout.isWide,
                        isCompactHeight: sheetLayout.isCompactHeight,
                        onDone: { dismissCelebration() }
                    )
                )
                .softTopAndBottomScrollEdgeEffect()
                .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
                .navigationTitle("Summary")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        ModalCloseButton("Done") {
                            dismissCelebration()
                        }
                    }
                }
                .onAppear {
                    if cachedInsights == nil {
                        cachedInsights = AnalyticsEngine.computeCelebrationInsights(
                            session: session,
                            previousWorkouts: store.appData.workouts.filter { $0.id != session.id },
                            exercises: store.appData.exercises,
                            goals: store.appData.goals
                        )
                    }
                    isLoadingInitialWeight = true
                    if let latestKg = store.appData.bodyweight.first?.weightKg ?? store.userProfile.currentWeightKg {
                        weightText = UnitConverter.formatWeightValue(latestKg, unit: wUnit)
                    } else {
                        weightText = ""
                    }
                    hasEditedWeight = false
                    isLoadingInitialWeight = false
                    if let existing = store.programCoachState.checkIn(forSessionId: session.id) {
                        selectedEffort = existing.feedback
                        selectedCoachAction = existing.action
                    }
                }
                .onChange(of: weightText) { _, _ in
                    if !isLoadingInitialWeight {
                        hasEditedWeight = true
                    }
                }
                .onChange(of: store.appLanguage) { _, _ in
                    cachedInsights = AnalyticsEngine.computeCelebrationInsights(
                        session: session,
                        previousWorkouts: store.appData.workouts.filter { $0.id != session.id },
                        exercises: store.appData.exercises,
                        goals: store.appData.goals
                    )
                }
                .task {
                    await runCelebrationChoreography()
                }
            }
        }
    }

    @ViewBuilder
    private var cardioSummaryCardIfPresent: some View {
        let totalSteps = session.exercises.flatMap(\.sets).filter(\.completed).compactMap(\.estimatedSteps).reduce(0) { acc, step in
            acc.saturatingAdd(max(0, step), max: DomainBounds.maxSteps * 10)
        }
        let calEst = store.workoutCalorieEstimate(for: session)
        let hasCardio = session.exercises.contains { ex in
            store.appData.exercises.first(where: { $0.id == ex.exerciseId })?.kind == .cardio
        }
        if hasCardio && (totalSteps > 0 || calEst.caloriesKcal > 0) {
            HStack(spacing: 12) {
                if totalSteps > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "shoeprints.fill")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(AppTheme.skyAccent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("~\(UnitConverter.formatInteger(Double(totalSteps)))")
                                .nativeNumeric(.headline, weight: .bold)
                            Text("Est. Steps")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if calEst.caloriesKcal > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(AppTheme.coralOrange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(calEst.caloriesKcal.clampedInt(min: 0, max: 100_000)) kcal")
                                .nativeNumeric(.headline, weight: .bold)
                            Text("Workout Burn")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .fitTrackCard(padding: 14)
            .opacity(statsOpacity)
        }
    }

    @ViewBuilder
    private func keyTotalsRow(data: CelebrationInsights) -> some View {
        HStack(spacing: 10) {
            let displayVol = UnitConverter.displayVolume(data.totalVolumeKg, unit: wUnit)
            let unitLabel = wUnit.rawValue
            statPill(
                label: L10n.string("Volume"),
                value: displayVol * statsCountProgress,
                color: AppTheme.tealCyan,
                formatter: { val in
                    "\(UnitConverter.formatInteger(val)) \(unitLabel)"
                }
            )
            statPill(
                label: L10n.string("Working Sets"),
                value: Double(data.workingSetsCount) * statsCountProgress,
                color: AppTheme.electricBlue,
                formatter: { val in
                    "\(Int(val.rounded()))"
                }
            )
            statPill(
                label: L10n.string("Streak"),
                value: Double(data.currentStreakDays) * statsCountProgress,
                color: AppTheme.coralOrange,
                formatter: { val in
                    L10n.format("%lldd", Int(val.rounded()))
                }
            )
        }
        .opacity(statsOpacity)
        .offset(y: statsOpacity > 0 ? 0 : 12)
    }

    private func effortRatingCard(data: CelebrationInsights) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(data.effortRating.title)
                .font(.headline)
            Text(data.effortRating.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 16)
    }

    private var trainerCheckInCard: some View {
        let targetProgramId = context?.programId ?? store.activeProgramState?.programId
        let targetProgram = targetProgramId.flatMap { ProgramCatalog.program(id: $0) }

        return VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "figure.mind.and.body")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(AppTheme.tealCyan)
                    .frame(width: 36, height: 36)
                    .background(AppTheme.tealCyan.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Trainer Check-In")
                        .font(.headline)
                    Text("How did today's workout feel?")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            // Warm mid-workout acknowledgment (Phase B -> Phase A bridge)
            if let midKind = context?.midWorkoutAdjustmentKind {
                HStack(spacing: 8) {
                    Image(systemName: midKind == .easedOff ? "heart.circle.fill" : "bolt.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(midKind == .easedOff ? Color(hex: 0xF59E0B) : AppTheme.tealCyan)
                    Text(
                        midKind == .easedOff
                            ? L10n.string("You eased up mid-workout — smart listening to your body. Want to carry that into next session too?")
                            : L10n.string("You bumped weights mid-workout — great momentum! Want to lock that in for next time?")
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    (midKind == .easedOff ? Color(hex: 0xF59E0B) : AppTheme.tealCyan)
                        .opacity(colorScheme == .dark ? 0.16 : 0.10)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Step 1: 5 effort chips
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 92), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(WorkoutEffortFeedback.allCases) { effort in
                    let isSelected = selectedEffort == effort
                    Button {
                        let generator = UIImpactFeedbackGenerator(style: .light)
                        generator.impactOccurred()
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            selectedEffort = effort
                            if let currentAction = selectedCoachAction,
                               !effort.suggestedActions.contains(currentAction) {
                                selectedCoachAction = nil
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: effort.iconName)
                                .font(.caption2.weight(.semibold))
                            Text(effort.localizedTitle())
                                .font(.footnote.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(
                            isSelected
                                ? effort.accentColor
                                : AppTheme.secondarySurface(for: colorScheme)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.liquidGlassPill)
                }
            }

            // Step 2: Adaptive follow-up
            if let effort = selectedEffort {
                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(effort.trainerPrompt())
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        if let targetProgram {
                            Text(L10n.format("Next session tune-up · %@", targetProgram.localizedTitle()))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Saved to your Coach log")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(spacing: 8) {
                        ForEach(effort.suggestedActions) { action in
                            let isChosen = selectedCoachAction == action
                            Button {
                                let generator = UIImpactFeedbackGenerator(style: .light)
                                generator.impactOccurred()
                                store.recordCoachCheckIn(
                                    sessionId: session.id,
                                    programId: context?.programId,
                                    programDayId: context?.programDayId,
                                    feedback: effort,
                                    action: action
                                )
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                    selectedCoachAction = action
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: isChosen ? "checkmark.circle.fill" : action.iconName)
                                        .font(.callout.weight(.semibold))
                                        .foregroundStyle(isChosen ? effort.accentColor : .secondary)
                                        .frame(width: 22)

                                    Text(action.localizedTitle(for: effort))
                                        .font(.subheadline.weight(isChosen ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)

                                    Spacer(minLength: 6)

                                    if let badge = action.localizedBadge() {
                                        Text(badge)
                                            .font(.caption.weight(.semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(isChosen ? .white : effort.accentColor)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(
                                                isChosen
                                                    ? effort.accentColor
                                                    : effort.accentColor.opacity(0.14)
                                            )
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    isChosen
                                        ? effort.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10)
                                        : AppTheme.secondarySurface(for: colorScheme).opacity(0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(
                                            isChosen ? effort.accentColor.opacity(0.55) : Color.clear,
                                            lineWidth: 1.2
                                        )
                                )
                            }
                            .buttonStyle(.liquidGlassCard)
                        }
                    }

                    if let action = selectedCoachAction {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.tealCyan)
                            Text(confirmationText(for: action, targetProgram: targetProgram))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.tealCyan)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.tealCyan.opacity(colorScheme == .dark ? 0.16 : 0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Gentle recovery/deload nudge on 2+ consecutive hard sessions
            let hardStreak = store.programCoachState.consecutiveHardSessionCount(
                forProgramId: targetProgramId,
                excludingSessionId: session.id,
                currentFeedback: selectedEffort
            )
            if hardStreak >= 2 {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "bed.double.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.coralOrange)
                        .padding(.top, 1)
                    Text("That's 2+ tough sessions in a row — consider lighter weights or an extra rest day to bounce back stronger.")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.coralOrange.opacity(colorScheme == .dark ? 0.16 : 0.10))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 16)
    }

    private func confirmationText(
        for action: CoachAdjustmentAction,
        targetProgram: WorkoutProgram?
    ) -> String {
        if action == .keepAsIs {
            return L10n.string("Got it — keeping your current plan as-is.")
        }
        if targetProgram != nil, let badge = action.localizedBadge() {
            return L10n.format("Saved — next session tuned (%@).", badge)
        }
        return L10n.string("Feedback saved to your Coach log.")
    }

    private func brokenPRsCard(data: CelebrationInsights) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("New Personal Records", systemImage: "flame.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.coralOrange)

            ForEach(data.brokenPRs) { pr in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pr.exerciseName)
                            .font(.subheadline.weight(.semibold))
                        Text(pr.badges.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(AppTheme.coralOrange)
                    }
                    Spacer()
                    Text("\(UnitConverter.formatWeightValue(pr.weightKg, unit: wUnit)) \(wUnit.rawValue) × \(pr.reps)")
                        .nativeNumeric(.subheadline, weight: .semibold)
                }
                .padding(10)
                .background(AppTheme.coralOrange.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .fitTrackCard(padding: 16)
    }

    private func sparklineCard(data: CelebrationInsights, name: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(name) · Est. 1RM Trend")
                .font(.headline)
            Chart(data.sparklinePoints) { pt in
                let val = UnitConverter.displayWeight(pt.estimated1RM, unit: wUnit)
                LineMark(
                    x: .value("Session", pt.label),
                    y: .value("1RM", val)
                )
                .foregroundStyle(AppTheme.electricBlue)
                PointMark(
                    x: .value("Session", pt.label),
                    y: .value("1RM", val)
                )
                .foregroundStyle(pt.isToday ? AppTheme.coralOrange : AppTheme.electricBlue)
            }
            .frame(height: 140)
        }
        .fitTrackCard(padding: 16)
    }

    private func overloadTipsCard(data: CelebrationInsights) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Next Session Targets", systemImage: "arrow.up.right.circle.fill")
                .font(.headline)
                .foregroundStyle(AppTheme.tealCyan)
            ForEach(data.overloadTips) { tip in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tip.exerciseName)
                        .font(.subheadline.weight(.semibold))
                    Text(tip.tip)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 16)
    }

    private var bodyweightQuickLogCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Log Today's Bodyweight (\(wUnit.rawValue))")
                .font(.headline)
            HStack(spacing: 10) {
                weightStepButton("-0.5", delta: -0.5)
                TextField("75.0", text: $weightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .nativeNumeric(.headline, weight: .bold)
                    .frame(height: 44)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                weightStepButton("+0.5", delta: 0.5)
            }
        }
        .fitTrackCard(padding: 16)
    }

    @ViewBuilder
    private func weightStepButton(_ title: String, delta: Double) -> some View {
        if #available(iOS 26.0, *) {
            Button(title) { adjustWeight(delta) }
                .nativeNumeric(.subheadline, weight: .semibold)
                .buttonStyle(.glass)
                .tint(.primary)
        } else {
            Button(title) { adjustWeight(delta) }
                .nativeNumeric(.subheadline, weight: .semibold)
                .buttonStyle(.bordered)
        }
    }

    // MARK: - Trophy Achievement Hero

    private func trophyHeroHeader(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 10) {
            ZStack {
                // Radiant Expanding Aura Rings
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [AppTheme.coralOrange, AppTheme.skyAccent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 3
                    )
                    .frame(width: 82, height: 82)
                    .scaleEffect(auraScale1)
                    .opacity(auraOpacity1)

                Circle()
                    .stroke(
                        Color(hex: 0xF59E0B).opacity(0.7),
                        lineWidth: 2
                    )
                    .frame(width: 82, height: 82)
                    .scaleEffect(auraScale2)
                    .opacity(auraOpacity2)

                // Orbiting Sparkles
                sparkleCluster

                // Trophy Badge with Metallic Sheen
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xF59E0B), AppTheme.coralOrange, AppTheme.electricBlue],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 78, height: 78)
                        .overlay(
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [.clear, .white.opacity(0.48), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .rotationEffect(.degrees(35))
                                .offset(x: sheenOffset)
                                .clipShape(Circle())
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.5)
                        )
                        .shadow(color: AppTheme.coralOrange.opacity(0.42), radius: 14, x: 0, y: 6)

                    Image(systemName: "trophy.fill")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(trophyRotation))
                }
                .scaleEffect(trophyScale * (compact ? 0.84 : 1.0))
                .offset(y: trophyOffsetY)
                .opacity(trophyOpacity)
            }
            .frame(height: compact ? 86 : 112)

            Text("Workout Complete!")
                .font(compact ? .title3.weight(.bold) : .title2.weight(.bold))
            Text("\(session.title) · \(DateKey.formatDurationMMSS(session.durationSec))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }

    private var sparkleCluster: some View {
        let offsets: [(x: CGFloat, y: CGFloat, size: CGFloat, color: Color)] = [
            (-52, -26, 13, Color(hex: 0xF59E0B)),
            (54, -22, 11, AppTheme.skyAccent),
            (-48, 28, 10, AppTheme.tealCyan),
            (50, 26, 14, AppTheme.coralOrange),
            (-18, -50, 11, .yellow),
            (22, -48, 10, AppTheme.electricBlue),
        ]
        return ZStack {
            ForEach(Array(offsets.enumerated()), id: \.offset) { idx, item in
                Image(systemName: "sparkle")
                    .font(.system(size: item.size, weight: .bold))
                    .foregroundStyle(item.color)
                    .offset(x: sparkleVisible ? item.x : 0, y: sparkleVisible ? item.y : 0)
                    .scaleEffect(sparkleVisible ? 1.0 : 0.2)
                    .opacity(sparkleVisible ? 0.95 : 0)
                    .animation(
                        reduceMotion
                            ? nil
                            : .spring(response: 0.55, dampingFraction: 0.62).delay(Double(idx) * 0.04),
                        value: sparkleVisible
                    )
            }
        }
    }

    private func runCelebrationChoreography() async {
        if reduceMotion {
            trophyOffsetY = 0
            trophyScale = 1.0
            trophyOpacity = 1.0
            sparkleVisible = true
            statsOpacity = 1.0
            statsCountProgress = 1.0
            return
        }

        // Phase 1: Trophy rises up with spring overshoot
        withAnimation(.spring(response: 0.50, dampingFraction: 0.56)) {
            trophyOffsetY = 0
            trophyScale = 1.08
            trophyOpacity = 1.0
        }

        withAnimation(.easeOut(duration: 0.95)) {
            auraScale1 = 1.9
            auraOpacity1 = 0
        }
        auraOpacity1 = 0.65

        withAnimation(.easeOut(duration: 0.7)) {
            statsOpacity = 1.0
            statsCountProgress = 1.0
        }

        try? await Task.sleep(for: .milliseconds(220))
        sparkleVisible = true
        store.audioManager.impactMedium()

        withAnimation(.easeOut(duration: 1.0)) {
            auraScale2 = 1.7
            auraOpacity2 = 0
        }
        auraOpacity2 = 0.55

        // Phase 2: Celebratory shake sequence
        let shakeSteps: [(angle: Double, scale: CGFloat, ms: Int)] = [
            (-14, 1.12, 70),
            (14, 1.12, 75),
            (-10, 1.08, 75),
            (8, 1.05, 70),
            (-4, 1.02, 65),
            (0, 1.0, 90),
        ]
        for step in shakeSteps {
            withAnimation(.easeInOut(duration: Double(step.ms) / 1000.0)) {
                trophyRotation = step.angle
                trophyScale = step.scale
            }
            try? await Task.sleep(for: .milliseconds(step.ms))
        }

        // Phase 3: Diagonal metallic light sheen sweep
        withAnimation(.easeInOut(duration: 0.65)) {
            sheenOffset = 90
        }
    }

    private func statPill(
        label: String,
        value: Double,
        color: Color,
        formatter: @escaping @Sendable (Double) -> String
    ) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            CountingNumberText(value: value, formatter: formatter)
                .nativeNumeric(.title3, weight: .bold)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .fitTrackCard(padding: 12, cornerRadius: 16)
    }

    private func dismissCelebration() {
        commitWeightIfValid()
        onDone()
    }

    private func adjustWeight(_ deltaDisplay: Double) {
        let fallback = UnitConverter.displayWeight(
            store.appData.bodyweight.first?.weightKg ?? store.userProfile.currentWeightKg ?? 70.0,
            unit: wUnit
        )
        let current = Double(weightText.replacingOccurrences(of: ",", with: ".")) ?? fallback
        let next = max(20.0, min(500.0, ((current + deltaDisplay) * 10.0).rounded() / 10.0))
        weightText = UnitConverter.formatNumber(next)
        hasEditedWeight = true
    }

    private func commitWeightIfValid() {
        guard hasEditedWeight else { return }
        guard let val = Double(weightText.replacingOccurrences(of: ",", with: ".")), val >= 20, val <= 500 else {
            return
        }
        let canonicalKg = UnitConverter.canonicalWeight(val, unit: wUnit)
        store.addBodyweight(
            BodyweightEntry(
                id: "bw_\(Int(Date().timeIntervalSince1970 * 1000))",
                date: DateKey.format(Date()),
                weightKg: canonicalKg
            )
        )
    }
}

private struct CelebrationBottomBarModifier: ViewModifier {
    let isWide: Bool
    let isCompactHeight: Bool
    let onDone: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.safeAreaBar(edge: .bottom, spacing: 0) {
                Button(action: onDone) {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: isWide ? 340 : .infinity)
                        .frame(height: isCompactHeight ? 34 : 40)
                }
                .buttonStyle(.glassProminent)
                .tint(AppTheme.electricBlue)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
            }
        } else {
            content.safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Divider()
                    Button(action: onDone) {
                        Text("Done")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: isWide ? 340 : .infinity)
                            .frame(height: isCompactHeight ? 42 : 50)
                            .background(AppTheme.electricBlue)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, isCompactHeight ? 8 : 12)
                }
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
            }
        }
    }
}
