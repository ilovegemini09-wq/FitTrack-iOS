import Charts
import SwiftUI
import UIKit

public struct StatsTabView: View {
    public enum SubTab: String, CaseIterable, Identifiable, Hashable, Sendable {
        case stats = "Stats"
        case history = "History"

        public var id: String { rawValue }
        public var displayTitle: String { L10n.string(rawValue) }
    }

    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.responsiveLayout) private var layout

    @Binding public var subTab: SubTab
    public var activationToken: Int
    @Binding public var timeframe: StatsTimeframe
    @Binding public var selectedExerciseID: String
    @Binding public var isScrubbingChart: Bool
    public var onNavigateWorkout: () -> Void
    public var onOpenSettings: () -> Void

    private enum ExerciseChartMetric: String, CaseIterable, Identifiable {
        case estimated1RM = "Est. 1RM"
        case heaviestWeight = "Heaviest"
        case bestSetVolume = "Best Set Vol"
        public var id: String { rawValue }
        public var displayTitle: String { L10n.string(rawValue) }
    }

    private enum MuscleMode: String, CaseIterable, Identifiable {
        case sets = "Sets"
        case volume = "Volume"
        public var id: String { rawValue }
        public var displayTitle: String { L10n.string(rawValue) }
    }

    private struct StatsCacheKey: Equatable {
        let workouts: [WorkoutSession]
        let bodyweight: [BodyweightEntry]
        let exercises: [ExerciseDefinition]
        let weeklyWorkoutGoal: Int
        let timeframe: StatsTimeframe
        let selectedExerciseID: String
        let appLanguage: AppLanguage
    }

    private struct StatsSnapshot {
        let window: StatsTimeframe.ResolvedWindow
        let filteredWorkouts: [WorkoutSession]
        let prevWorkouts: [WorkoutSession]
        let weeklyVol: [WeeklyVolumeBucket]
        let bwSeries: [BodyweightPoint]
        let muscleSplit: [MuscleSplitItem]
        let prTimeline: [PRMilestone]
        let loggedOptions: [ExerciseDefinition]
        let activeEx: ExerciseDefinition?
        let exSeries: [ExerciseProgressPoint]
        let totalCompletedSets: Int
        let activeWeekStreak: Int
    }

    @State private var exerciseMetric: ExerciseChartMetric = .estimated1RM
    @State private var muscleMode: MuscleMode = .sets
    @State private var showBodyModal = false
    @State private var showCustomRangeSheet = false
    @State private var customStartDate = DateKey.addDays(-29, to: Date())
    @State private var customEndDate = Date()
    @State private var statsProgress: Double = 0
    @State private var hasAppeared = false
    @State private var lastAnimatedToken: Int = -1
    @State private var replayTask: Task<Void, Never>?
    @State private var cachedKey: StatsCacheKey?
    @State private var cachedSnapshot: StatsSnapshot?
    @State private var internalIsScrubbingChart = false
    @Namespace private var timeframePillNamespace

    private var wUnit: WeightUnit { store.unitPreferences.weight }
    private var dUnit: DistanceUnit { store.unitPreferences.distance }
    private var lUnit: LengthUnit { store.unitPreferences.length }

    public init(
        subTab: Binding<SubTab> = .constant(.stats),
        activationToken: Int = 0,
        timeframe: Binding<StatsTimeframe>,
        selectedExerciseID: Binding<String>,
        isScrubbingChart: Binding<Bool> = .constant(false),
        onNavigateWorkout: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self._subTab = subTab
        self.activationToken = activationToken
        self._timeframe = timeframe
        self._selectedExerciseID = selectedExerciseID
        self._isScrubbingChart = isScrubbingChart
        self.onNavigateWorkout = onNavigateWorkout
        self.onOpenSettings = onOpenSettings
    }

    private var chartScrubbingBinding: Binding<Bool> {
        Binding(
            get: { internalIsScrubbingChart || isScrubbingChart },
            set: { newValue in
                internalIsScrubbingChart = newValue
                isScrubbingChart = newValue
            }
        )
    }

    private var currentCacheKey: StatsCacheKey {
        StatsCacheKey(
            workouts: store.appData.workouts,
            bodyweight: store.appData.bodyweight,
            exercises: store.appData.exercises,
            weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts,
            timeframe: timeframe,
            selectedExerciseID: selectedExerciseID,
            appLanguage: store.appLanguage
        )
    }

    private func buildSnapshot(for key: StatsCacheKey) -> StatsSnapshot {
        let window = key.timeframe.resolve()
        let filteredWorkouts = filterWorkouts(window: window)
        let prevWorkouts = filterPrevWorkouts(window: window)
        let weeklyVol = AnalyticsEngine.computeWeeklyVolume(key.workouts, exercises: key.exercises, window: window)
        let bwSeries = AnalyticsEngine.computeBodyweightSeries(key.bodyweight, window: window)
        let muscleSplit = AnalyticsEngine.computeMuscleGroupSplit(key.workouts, exercises: key.exercises, window: window)
        let prTimeline = AnalyticsEngine.computePRTimeline(key.workouts, exercises: key.exercises, window: window)

        let usedIDs = Set(key.workouts.flatMap { $0.exercises.map(\.exerciseId) })
        let used = key.exercises.filter { usedIDs.contains($0.id) }
        let loggedOptions = used.isEmpty ? key.exercises : used
        let activeEx = key.exercises.first(where: { $0.id == key.selectedExerciseID }) ?? loggedOptions.first
        let exSeries = activeEx.map {
            AnalyticsEngine.computeExerciseProgressSeries(key.workouts, exerciseId: $0.id, exercises: key.exercises, window: window)
        } ?? []
        let totalSets = totalCompletedSets(in: filteredWorkouts)
        let cal = AnalyticsEngine.computeCalendarAnalytics(
            workouts: key.workouts,
            exercises: key.exercises,
            weeklyWorkoutGoal: key.weeklyWorkoutGoal
        )

        return StatsSnapshot(
            window: window,
            filteredWorkouts: filteredWorkouts,
            prevWorkouts: prevWorkouts,
            weeklyVol: weeklyVol,
            bwSeries: bwSeries,
            muscleSplit: muscleSplit,
            prTimeline: prTimeline,
            loggedOptions: loggedOptions,
            activeEx: activeEx,
            exSeries: exSeries,
            totalCompletedSets: totalSets,
            activeWeekStreak: cal.activeWeekStreak
        )
    }

    public var body: some View {
        let cacheKey = currentCacheKey
        let snapshot = (cachedKey == cacheKey ? cachedSnapshot : nil) ?? buildSnapshot(for: cacheKey)

        NavigationStack {
            ZStack {
                if subTab == .stats {
                    statsPage(snapshot: snapshot)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .leading).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)
                            )
                        )
                } else {
                    historyPage
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)
                            )
                        )
                }
            }
            .softTopScrollEdgeEffect()
            .progressiveTopBarBlur()
            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard !internalIsScrubbingChart && !isScrubbingChart else { return }
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard abs(dx) > abs(dy) * 1.6, abs(dx) > 56 else { return }

                        if dx < 0 && subTab == .stats {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                subTab = .history
                            }
                        } else if dx > 0 && subTab == .history {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                subTab = .stats
                            }
                        }
                    }
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        ForEach(SubTab.allCases) { tab in
                            let isActive = subTab == tab
                            Button {
                                guard subTab != tab else { return }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                    subTab = tab
                                }
                            } label: {
                                Text(tab.displayTitle)
                                    .font(.system(size: layout.isCompactHeight ? 22 : 28, weight: .bold, design: .rounded))
                                    .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(0.55))
                                    .contentTransition(.interpolate)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isActive ? .isSelected : [])
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .hideSharedBackgroundIfAvailable()

                if #available(iOS 26.0, *) {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        TopRightUtilityToolbarButtons(onOpenSettings: onOpenSettings)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopRightUtilityPill(onOpenSettings: onOpenSettings)
                    }
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .sheet(isPresented: $showBodyModal) {
                BodyMetricsSheet()
            }
            .sheet(isPresented: $showCustomRangeSheet) {
                customDateRangeSheet
            }
            .onAppear {
                if cachedKey != cacheKey || cachedSnapshot == nil {
                    cachedKey = cacheKey
                    cachedSnapshot = snapshot
                }
                if !hasAppeared {
                    hasAppeared = true
                    lastAnimatedToken = activationToken
                    replayStatsAnimations()
                } else if activationToken > 0 && activationToken != lastAnimatedToken {
                    lastAnimatedToken = activationToken
                    replayStatsAnimations()
                } else {
                    statsProgress = 1.0
                }
            }
            .onChange(of: cacheKey) { _, newKey in
                cachedKey = newKey
                cachedSnapshot = buildSnapshot(for: newKey)
            }
            .onChange(of: activationToken) { _, newToken in
                guard newToken > 0, newToken != lastAnimatedToken else { return }
                lastAnimatedToken = newToken
                replayStatsAnimations()
            }
            .onChange(of: subTab) { oldSub, newSub in
                guard oldSub != .stats, newSub == .stats else { return }
                replayStatsAnimations()
            }
            .onChange(of: timeframe) { _, _ in
                replayStatsAnimations()
            }
            .onDisappear {
                if replayTask != nil {
                    replayTask?.cancel()
                    replayTask = nil
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        statsProgress = 1.0
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func statsPage(snapshot: StatsSnapshot) -> some View {
        let window = snapshot.window
        let filteredWorkouts = snapshot.filteredWorkouts
        let prevWorkouts = snapshot.prevWorkouts
        let weeklyVol = snapshot.weeklyVol
        let bwSeries = snapshot.bwSeries
        let muscleSplit = snapshot.muscleSplit
        let prTimeline = snapshot.prTimeline
        let loggedOptions = snapshot.loggedOptions
        let activeEx = snapshot.activeEx
        let exSeries = snapshot.exSeries

        ScrollView(.vertical) {
            VStack(spacing: 14) {
                timeframeBar(window: window)
                    .frame(maxWidth: layout.isWide ? 560 : .infinity)

                PulseHeroCard(
                    window: window,
                    filteredWorkouts: filteredWorkouts,
                    prevPeriodWorkouts: prevWorkouts,
                    weeklyVolume: weeklyVol,
                    prTimeline: prTimeline,
                    activationToken: activationToken,
                    precomputedActiveWeekStreak: snapshot.activeWeekStreak,
                    isScrubbingChart: chartScrubbingBinding
                )

                bentoSummaryGrid(
                    window: window,
                    filteredWorkouts: filteredWorkouts,
                    weeklyVol: weeklyVol,
                    bwSeries: bwSeries,
                    prCount: prTimeline.count
                )

                if layout.statsChartColumns == 2 {
                    HStack(alignment: .top, spacing: 14) {
                        exerciseProgressCard(activeEx: activeEx, loggedOptions: loggedOptions, series: exSeries, window: window)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        bodyweightCard(series: bwSeries, window: window)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }

                    HStack(alignment: .top, spacing: 14) {
                        weeklyVolumeCard(buckets: weeklyVol)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        muscleDistributionCard(split: muscleSplit, totalSets: snapshot.totalCompletedSets)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    // 1. Estimated 1RM Progression
                    exerciseProgressCard(activeEx: activeEx, loggedOptions: loggedOptions, series: exSeries, window: window)

                    // 2. Bodyweight Trend (with 7-day moving average)
                    bodyweightCard(series: bwSeries, window: window)

                    // 3. Weekly Volume Bar Chart
                    weeklyVolumeCard(buckets: weeklyVol)

                    // 4. Muscle Group Distribution Donut
                    muscleDistributionCard(split: muscleSplit, totalSets: snapshot.totalCompletedSets)
                }

                // 5. PR Timeline
                prTimelineCard(prs: prTimeline, window: window)
            }
            .responsivePageContainer(
                layout,
                topPadding: layout.isCompactHeight ? 6 : 10,
                bottomPadding: layout.bottomScrollInset(
                    hasOngoingBar: store.activeDraft != nil,
                    hasRestTimer: false,
                    usesNativeTabBar: true
                )
            )
        }
        .softTopScrollEdgeEffect()
    }

    private var historyPage: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Select any day to view, add, edit, or delete workouts")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HistoryCalendarView(onNavigateWorkout: onNavigateWorkout)
            }
            .responsivePageContainer(
                layout,
                topPadding: layout.isCompactHeight ? 6 : 10,
                bottomPadding: layout.bottomScrollInset(
                    hasOngoingBar: store.activeDraft != nil,
                    hasRestTimer: false,
                    usesNativeTabBar: true
                )
            )
        }
        .softTopScrollEdgeEffect()
    }

    private func replayStatsAnimations() {
        replayTask?.cancel()
        replayTask = nil
        if reduceMotion {
            statsProgress = 1.0
            return
        }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            statsProgress = 0
        }
        replayTask = Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.80)) {
                statsProgress = 1.0
            }
            replayTask = nil
        }
    }

    private var loggedExerciseOptions: [ExerciseDefinition] {
        let usedIDs = Set(store.appData.workouts.flatMap { $0.exercises.map(\.exerciseId) })
        let used = store.appData.exercises.filter { usedIDs.contains($0.id) }
        return used.isEmpty ? store.appData.exercises : used
    }

    private func filterWorkouts(window: StatsTimeframe.ResolvedWindow) -> [WorkoutSession] {
        guard let s = window.startISO, let e = window.endISO else { return store.appData.workouts }
        return store.appData.workouts.filter { $0.date >= s && $0.date <= e }
    }

    private func filterPrevWorkouts(window: StatsTimeframe.ResolvedWindow) -> [WorkoutSession] {
        guard let s = window.prevStartISO, let e = window.prevEndISO else { return [] }
        return store.appData.workouts.filter { $0.date >= s && $0.date <= e }
    }

    private func totalCompletedSets(in workouts: [WorkoutSession]) -> Int {
        workouts.reduce(0) { $0 + AnalyticsEngine.computeWorkoutCompletedSets($1) }
    }

    @ViewBuilder
    private func timeframeBar(window: StatsTimeframe.ResolvedWindow) -> some View {
        HStack(spacing: 6) {
            ForEach(TimeRangePreset.allCases) { preset in
                let active = timeframe == .standard(preset)
                Button(preset.displayLabel) {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                        timeframe = .standard(preset)
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(active ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background {
                    if active {
                        Capsule()
                            .fill(AppTheme.electricBlue)
                            .matchedGeometryEffect(id: "StatsTimeframePill", in: timeframePillNamespace)
                    }
                }
                .contentShape(Capsule())
                .buttonStyle(.liquidGlassPill)
            }

            Menu {
                ForEach(QuickRangePreset.allCases) { quick in
                    Button(quick.label) {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                            timeframe = .quick(quick)
                        }
                    }
                }
                Divider()
                Button("Custom Date Range...") {
                    showCustomRangeSheet = true
                }
            } label: {
                let isCustom: Bool = {
                    if case .standard = timeframe { return false }
                    return true
                }()
                Text(isCustom ? window.shortCode : L10n.string("Custom"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isCustom ? .white : .secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background {
                        if isCustom {
                            Capsule()
                                .fill(AppTheme.electricBlue)
                                .matchedGeometryEffect(id: "StatsTimeframePill", in: timeframePillNamespace)
                        }
                    }
                    .contentShape(Capsule())
            }
        }
        .padding(4)
        .background(AppTheme.cardBackground(for: colorScheme))
        .clipShape(Capsule())
    }

    @ViewBuilder
    private func bentoSummaryGrid(
        window: StatsTimeframe.ResolvedWindow,
        filteredWorkouts: [WorkoutSession],
        weeklyVol: [WeeklyVolumeBucket],
        bwSeries: [BodyweightPoint],
        prCount: Int
    ) -> some View {
        let totalSets = totalCompletedSets(in: filteredWorkouts)
        let avgVolKg = weeklyVol.isEmpty ? 0.0 : weeklyVol.reduce(0.0) { $0 + $1.volumeKg } / Double(weeklyVol.count)
        let latestBwAvg = bwSeries.last?.movingAvg7d ?? store.appData.bodyweight.first?.weightKg ?? 75.0
        let latestWaist = store.appData.measurements.first?.waistCm ?? 80.0

        let colCount = layout.statsBentoColumns
        let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: colCount)
        let activeWeightUnit = wUnit
        let activeLengthUnit = lUnit
        LazyVGrid(columns: cols, spacing: 12) {
            bentoCard(
                title: L10n.string("Workouts"),
                subtitle: L10n.format("%@ (%lld sets)", window.displayLabel, totalSets),
                value: Double(filteredWorkouts.count) * statsProgress,
                unit: L10n.string("SESSIONS"),
                color: AppTheme.adaptiveBlue(for: colorScheme),
                formatter: { "\(Int($0.rounded()))" }
            )
            bentoCard(
                title: L10n.string("Avg Volume"),
                subtitle: L10n.string("Per Week"),
                value: UnitConverter.displayVolume(avgVolKg, unit: activeWeightUnit) * statsProgress,
                unit: activeWeightUnit.rawValue.uppercased(),
                color: AppTheme.tealCyan,
                formatter: { UnitConverter.formatInteger($0) }
            )
            Button { showBodyModal = true } label: {
                let targetBw = UnitConverter.displayWeight(latestBwAvg, unit: activeWeightUnit)
                bentoCard(
                    title: L10n.string("Bodyweight"),
                    subtitle: L10n.string("7-Day Average"),
                    value: targetBw * statsProgress,
                    unit: activeWeightUnit.rawValue.uppercased(),
                    color: AppTheme.adaptiveBlue(for: colorScheme),
                    formatter: { UnitConverter.formatNumber($0) }
                )
            }
            .buttonStyle(.liquidGlassCard)

            Button { showBodyModal = true } label: {
                let targetWaist = UnitConverter.displayLength(latestWaist, unit: activeLengthUnit)
                bentoCard(
                    title: L10n.string("Body Tape"),
                    subtitle: L10n.format("%lld PRs · Waist", prCount),
                    value: targetWaist * statsProgress,
                    unit: activeLengthUnit.rawValue.uppercased(),
                    color: AppTheme.coralOrange,
                    formatter: { UnitConverter.formatNumber($0) }
                )
            }
            .buttonStyle(.liquidGlassCard)
        }
    }

    private func bentoCard(
        title: String,
        subtitle: String,
        value: Double,
        unit: String,
        color: Color,
        formatter: @escaping @Sendable (Double) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                CountingNumberText(value: value, formatter: formatter)
                    .roundedNumeric(size: 24, weight: .bold)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 15)
    }

    @ViewBuilder
    private func exerciseProgressCard(
        activeEx: ExerciseDefinition?,
        loggedOptions: [ExerciseDefinition],
        series: [ExerciseProgressPoint],
        window: StatsTimeframe.ResolvedWindow
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Estimated 1RM Progression")
                        .font(.system(size: 18, weight: .bold))
                    if let activeEx {
                        Text("Primary: \(activeEx.muscleGroup.localizedName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Picker("Exercise", selection: $selectedExerciseID) {
                    ForEach(loggedOptions) { ex in
                        Text(ExerciseLocalization.localizedName(for: ex)).tag(ex.id)
                    }
                }
                .pickerStyle(.menu)
            }

            if activeEx?.kind != .cardio {
                Picker("Metric", selection: $exerciseMetric) {
                    ForEach(ExerciseChartMetric.allCases) { m in
                        Text(m.displayTitle).tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            if series.isEmpty {
                emptyChartView(
                    title: L10n.format("No %@ logs in %@", activeEx.map { ExerciseLocalization.localizedName(for: $0) } ?? L10n.string("exercise"), window.displayLabel),
                    cta: L10n.string("Log Workout"),
                    action: onNavigateWorkout
                )
            } else {
                Chart(series) { pt in
                    let yVal: Double = {
                        if activeEx?.kind == .cardio {
                            return UnitConverter.displayDistance(pt.distanceKm, unit: dUnit)
                        }
                        switch exerciseMetric {
                        case .estimated1RM: return UnitConverter.displayWeight(pt.estimated1RM, unit: wUnit)
                        case .heaviestWeight: return UnitConverter.displayWeight(pt.heaviestWeight, unit: wUnit)
                        case .bestSetVolume: return UnitConverter.displayVolume(pt.bestSetVolume, unit: wUnit)
                        }
                    }()

                    AreaMark(x: .value("Date", pt.label), y: .value("Value", yVal))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [AppTheme.electricBlue.opacity(0.22), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    LineMark(x: .value("Date", pt.label), y: .value("Value", yVal))
                        .foregroundStyle(AppTheme.electricBlue)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(x: .value("Date", pt.label), y: .value("Value", yVal))
                        .foregroundStyle(AppTheme.electricBlue)
                }
                .mask {
                    GeometryReader { geo in
                        Rectangle()
                            .frame(width: max(0, geo.size.width * statsProgress))
                    }
                }
                .frame(height: 190)

                if activeEx?.kind != .cardio {
                    let heaviest = series.map(\.heaviestWeight).max() ?? 0
                    let best1RM = series.map(\.estimated1RM).max() ?? 0
                    let bestVol = series.map(\.bestSetVolume).max() ?? 0
                    Divider()
                    HStack {
                        prMini(L10n.string("Heaviest"), UnitConverter.formatWeightWithUnit(heaviest, unit: wUnit), .primary)
                        Spacer()
                        prMini(L10n.string("Best Est. 1RM"), UnitConverter.formatWeightWithUnit(best1RM, unit: wUnit), AppTheme.coralOrange)
                        Spacer()
                        prMini(L10n.string("Best Set Vol"), "\(UnitConverter.formatInteger(UnitConverter.displayVolume(bestVol, unit: wUnit))) \(wUnit.rawValue)", .primary)
                    }
                }
            }
        }
        .fitTrackCard(padding: 18)
    }

    private func prMini(_ label: String, _ val: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(val).roundedNumeric(size: 13, weight: .bold).foregroundStyle(color)
        }
    }

    @ViewBuilder
    private func bodyweightCard(series: [BodyweightPoint], window: StatsTimeframe.ResolvedWindow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bodyweight Trend")
                        .font(.system(size: 18, weight: .bold))
                    Text("Daily weigh-in & 7-day moving average")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Edit") { showBodyModal = true }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Capsule())
            }

            if series.isEmpty {
                emptyChartView(title: L10n.format("No bodyweight logs in %@", window.displayLabel), cta: L10n.string("Log Bodyweight")) {
                    showBodyModal = true
                }
            } else {
                let minW = (series.map { UnitConverter.displayWeight(min($0.weightKg, $0.movingAvg7d), unit: wUnit) }.min() ?? 60) - 1
                let maxW = (series.map { UnitConverter.displayWeight(max($0.weightKg, $0.movingAvg7d), unit: wUnit) }.max() ?? 90) + 1

                Chart {
                    ForEach(series) { pt in
                        PointMark(
                            x: .value("Date", pt.label),
                            y: .value("Daily", UnitConverter.displayWeight(pt.weightKg, unit: wUnit))
                        )
                        .foregroundStyle(AppTheme.electricBlue.opacity(0.45))
                        .symbolSize(28)

                        LineMark(
                            x: .value("Date", pt.label),
                            y: .value("7d Avg", UnitConverter.displayWeight(pt.movingAvg7d, unit: wUnit))
                        )
                        .foregroundStyle(AppTheme.tealCyan)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }
                .chartYScale(domain: minW...maxW)
                .mask {
                    GeometryReader { geo in
                        Rectangle()
                            .frame(width: max(0, geo.size.width * statsProgress))
                    }
                }
                .frame(height: 190)
            }
        }
        .fitTrackCard(padding: 18)
    }

    @ViewBuilder
    private func weeklyVolumeCard(buckets: [WeeklyVolumeBucket]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly Volume")
                .font(.system(size: 18, weight: .bold))
            Text("Total weight lifted per week (\(wUnit.rawValue))")
                .font(.caption)
                .foregroundStyle(.secondary)

            if buckets.isEmpty {
                emptyChartView(title: L10n.string("No training volume recorded"), cta: L10n.string("Start Workout"), action: onNavigateWorkout)
            } else {
                let maxVol = max(1.0, buckets.map { UnitConverter.displayVolume($0.volumeKg, unit: wUnit) }.max() ?? 1.0) * 1.1
                Chart(buckets) { b in
                    BarMark(
                        x: .value("Week", b.label),
                        y: .value("Volume", UnitConverter.displayVolume(b.volumeKg, unit: wUnit) * statsProgress)
                    )
                    .foregroundStyle(AppTheme.tealCyan.gradient)
                    .cornerRadius(6)
                }
                .chartYScale(domain: 0...maxVol)
                .frame(height: 190)
            }
        }
        .fitTrackCard(padding: 18)
    }

    @ViewBuilder
    private func muscleDistributionCard(split: [MuscleSplitItem], totalSets: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Muscle Group Split")
                        .font(.system(size: 18, weight: .bold))
                    Text("Distribution across logged sessions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Mode", selection: $muscleMode) {
                    ForEach(MuscleMode.allCases) { m in
                        Text(m.displayTitle).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 152)
            }

            if split.isEmpty {
                emptyChartView(title: L10n.string("No muscle split data"), cta: L10n.string("Log Workout"), action: onNavigateWorkout)
            } else {
                ZStack {
                    Chart(split) { item in
                        SectorMark(
                            angle: .value(
                                muscleMode.rawValue,
                                (muscleMode == .sets ? Double(item.sets) : UnitConverter.displayVolume(item.volumeKg, unit: wUnit)) * max(0.001, statsProgress)
                            ),
                            innerRadius: .ratio(0.62),
                            angularInset: 1.5
                        )
                        .foregroundStyle(AppTheme.muscleColor(for: item.muscleGroup))
                        .cornerRadius(4)
                    }
                    .rotationEffect(.degrees((1.0 - statsProgress) * -28))
                    .scaleEffect(0.90 + 0.10 * statsProgress)
                    .frame(height: 190)

                    VStack(spacing: 1) {
                        CountingNumberText(value: Double(totalSets) * statsProgress) { val in
                            "\(Int(val.rounded()))"
                        }
                        .roundedNumeric(size: 20, weight: .bold)
                        Text("total sets")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 6) {
                    ForEach(split) { item in
                        HStack {
                            Circle()
                                .fill(AppTheme.muscleColor(for: item.muscleGroup))
                                .frame(width: 10, height: 10)
                            Text(item.muscleGroup.localizedName)
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(
                                muscleMode == .sets
                                    ? L10n.format("%lld sets · %@%%", item.sets, UnitConverter.formatNumber(item.percentage))
                                    : "\(UnitConverter.formatInteger(UnitConverter.displayVolume(item.volumeKg, unit: wUnit))) \(wUnit.rawValue)"
                            )
                            .roundedNumeric(size: 12, weight: .semibold)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .fitTrackCard(padding: 18)
    }

    @ViewBuilder
    private func prTimelineCard(prs: [PRMilestone], window: StatsTimeframe.ResolvedWindow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PR Timeline")
                        .font(.system(size: 18, weight: .bold))
                    Text("Milestones broken during \(window.displayLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "trophy.fill")
                    .foregroundStyle(AppTheme.coralOrange)
                    .frame(width: 32, height: 32)
                    .background(AppTheme.coralOrange.opacity(0.14))
                    .clipShape(Circle())
            }

            if prs.isEmpty {
                emptyChartView(title: L10n.string("No personal records yet"), cta: L10n.string("Log Workout"), action: onNavigateWorkout)
            } else if layout.statsChartColumns == 2 {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
                LazyVGrid(columns: cols, alignment: .leading, spacing: 10) {
                    ForEach(Array(prs.prefix(12))) { pr in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pr.exerciseName)
                                    .font(.subheadline.weight(.semibold))
                                Text("\(pr.label) · \(pr.detail)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(formatPRValue(pr.value, unit: pr.unit))
                                    .roundedNumeric(size: 14, weight: .bold)
                                if let delta = pr.delta {
                                    Text("+\(formatPRValue(delta, unit: pr.unit)) \(pr.metric.localizedTitle)")
                                        .roundedNumeric(size: 11, weight: .bold)
                                        .foregroundStyle(AppTheme.coralOrange)
                                }
                            }
                        }
                        .padding(10)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            } else {
                ForEach(Array(prs.prefix(12).enumerated()), id: \.element.id) { idx, pr in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pr.exerciseName)
                                .font(.subheadline.weight(.semibold))
                            Text("\(pr.label) · \(pr.detail)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formatPRValue(pr.value, unit: pr.unit))
                                .roundedNumeric(size: 14, weight: .bold)
                            if let delta = pr.delta {
                                Text("+\(formatPRValue(delta, unit: pr.unit)) \(pr.metric.localizedTitle)")
                                    .roundedNumeric(size: 11, weight: .bold)
                                    .foregroundStyle(AppTheme.coralOrange)
                            }
                        }
                    }
                    if idx < min(12, prs.count) - 1 {
                        Divider()
                    }
                }
            }
        }
        .fitTrackCard(padding: 18)
    }

    private func formatPRValue(_ val: Double, unit: PRMilestone.Unit) -> String {
        switch unit {
        case .kg: return UnitConverter.formatWeightWithUnit(val, unit: wUnit)
        case .km: return UnitConverter.formatDistanceWithUnit(val, unit: dUnit)
        case .reps: return L10n.format("%lld reps", Int(val.rounded()))
        }
    }

    private func emptyChartView(title: String, cta: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            Button(cta, action: action)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(AppTheme.electricBlue)
                .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var customDateRangeSheet: some View {
        NavigationStack {
            Form {
                DatePicker("Start Date", selection: $customStartDate, displayedComponents: .date)
                DatePicker("End Date", selection: $customEndDate, displayedComponents: .date)
            }
            .navigationTitle("Custom Range")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ModalCloseButton("Cancel") { showCustomRangeSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    ModalConfirmButton("Apply") {
                        timeframe = .custom(
                            startISO: DateKey.format(customStartDate),
                            endISO: DateKey.format(customEndDate)
                        )
                        showCustomRangeSheet = false
                    }
                }
            }
        }
    }
}
