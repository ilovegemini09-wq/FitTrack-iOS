import Charts
import SwiftUI

public struct PulseHeroCard: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.responsiveLayout) private var layout

    public enum HeroMode: String, CaseIterable, Identifiable {
        case volume = "Volume"
        case consistency = "Consistency"
        case prs = "PRs"
        public var id: String { rawValue }
    }

    public struct ChartPoint: Identifiable, Equatable {
        public let id: Int
        public let label: String
        public let sublabel: String
        public let value: Double
    }

    public let window: StatsTimeframe.ResolvedWindow
    public let filteredWorkouts: [WorkoutSession]
    public let prevPeriodWorkouts: [WorkoutSession]
    public let weeklyVolume: [WeeklyVolumeBucket]
    public let prTimeline: [PRMilestone]
    public let activationToken: Int
    public var precomputedActiveWeekStreak: Int?
    @Binding public var isScrubbingChart: Bool

    @State private var mode: HeroMode = .volume
    @State private var selectedIndex: Int?
    @State private var animProgress: Double = 0
    @State private var revealProgress: CGFloat = 0
    @State private var beaconPulse = false
    @State private var hasAppeared = false
    @State private var lastAnimatedToken: Int = -1
    @State private var replayTask: Task<Void, Never>?
    @Namespace private var heroModeNamespace

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    public init(
        window: StatsTimeframe.ResolvedWindow,
        filteredWorkouts: [WorkoutSession],
        prevPeriodWorkouts: [WorkoutSession],
        weeklyVolume: [WeeklyVolumeBucket],
        prTimeline: [PRMilestone],
        activationToken: Int = 0,
        precomputedActiveWeekStreak: Int? = nil,
        isScrubbingChart: Binding<Bool> = .constant(false)
    ) {
        self.window = window
        self.filteredWorkouts = filteredWorkouts
        self.prevPeriodWorkouts = prevPeriodWorkouts
        self.weeklyVolume = weeklyVolume
        self.prTimeline = prTimeline
        self.activationToken = activationToken
        self.precomputedActiveWeekStreak = precomputedActiveWeekStreak
        self._isScrubbingChart = isScrubbingChart
    }

    private var pulsePayload: (
        points: [ChartPoint],
        headlineValue: Double,
        unitTag: String,
        trendBadge: String,
        caption: String
    ) {
        let totalVolDisplay = UnitConverter.displayVolume(
            filteredWorkouts.reduce(0) { $0 + AnalyticsEngine.computeWorkoutVolume($1, exercises: store.appData.exercises) },
            unit: wUnit
        )
        let prevVolDisplay = UnitConverter.displayVolume(
            prevPeriodWorkouts.reduce(0) { $0 + AnalyticsEngine.computeWorkoutVolume($1, exercises: store.appData.exercises) },
            unit: wUnit
        )

        switch mode {
        case .volume:
            let pts: [ChartPoint] = if weeklyVolume.isEmpty {
                (0..<4).map { ChartPoint(id: $0, label: "W\($0 + 1)", sublabel: "0 sessions", value: 0) }
            } else {
                weeklyVolume.enumerated().map { idx, b in
                    ChartPoint(
                        id: idx,
                        label: b.label,
                        sublabel: "\(b.sessions) session\(b.sessions == 1 ? "" : "s")",
                        value: UnitConverter.displayVolume(b.volumeKg, unit: wUnit)
                    )
                }
            }
            let trendPct: Int
            if window.startISO == nil {
                let mid = pts.count / 2
                let firstHalf = pts.prefix(mid).reduce(0) { $0 + $1.value }
                let secondHalf = pts.dropFirst(mid).reduce(0) { $0 + $1.value }
                trendPct = firstHalf > 0 ? Int(((secondHalf - firstHalf) / firstHalf * 100).rounded()) : (secondHalf > 0 ? 100 : 0)
            } else {
                trendPct = prevVolDisplay > 0 ? Int(((totalVolDisplay - prevVolDisplay) / prevVolDisplay * 100).rounded()) : (totalVolDisplay > 0 ? 100 : 0)
            }
            return (pts, totalVolDisplay, wUnit.rawValue.uppercased(), "\(trendPct >= 0 ? "+" : "")\(trendPct)% vs \(window.trendPeriodTag)", window.eyebrowVolume)

        case .consistency:
            let pts: [ChartPoint] = if weeklyVolume.isEmpty {
                (0..<4).map { ChartPoint(id: $0, label: "W\($0 + 1)", sublabel: "0 \(wUnit.rawValue)", value: 0) }
            } else {
                weeklyVolume.enumerated().map { idx, b in
                    ChartPoint(
                        id: idx,
                        label: b.label,
                        sublabel: "\(UnitConverter.formatInteger(UnitConverter.displayVolume(b.volumeKg, unit: wUnit))) \(wUnit.rawValue)",
                        value: Double(b.sessions)
                    )
                }
            }
            let totalSessions = Double(filteredWorkouts.count)
            let weeksCount = window.daysSpan.map { max(1.0, Double($0) / 7.0) } ?? Double(max(1, weeklyVolume.count))
            let avgPerWeek = String(format: "%.1f", totalSessions / weeksCount)
            return (pts, totalSessions, "SESSIONS", "\(avgPerWeek) / wk avg", window.eyebrowConsistency)

        case .prs:
            let reversedPRs = Array(prTimeline.reversed())
            let pts: [ChartPoint] = if reversedPRs.isEmpty {
                (0..<4).map { ChartPoint(id: $0, label: "—", sublabel: "No PRs", value: 0) }
            } else {
                reversedPRs.enumerated().map { idx, pr in
                    let val = pr.unit == .kg ? UnitConverter.displayWeight(pr.value, unit: wUnit) : pr.value
                    return ChartPoint(id: idx, label: pr.label, sublabel: "\(pr.exerciseName) · \(pr.detail)", value: val)
                }
            }
            return (pts, Double(prTimeline.count), "PRs", "\(prTimeline.count) milestones", window.eyebrowPRs)
        }
    }

    private var miniPills: (topLift: Double, activeStreakWeeks: Int, peakSession: Double) {
        var maxWeightKg = 0.0
        var peakVolKg = 0.0
        for w in filteredWorkouts {
            let vol = AnalyticsEngine.computeWorkoutVolume(w, exercises: store.appData.exercises)
            peakVolKg = max(peakVolKg, vol)
            for ex in w.exercises {
                for s in ex.sets where s.completed && s.setType != .warmup {
                    maxWeightKg = max(maxWeightKg, s.weightKg)
                }
            }
        }
        let streak: Int
        if let precomputedActiveWeekStreak {
            streak = precomputedActiveWeekStreak
        } else {
            let cal = AnalyticsEngine.computeCalendarAnalytics(
                workouts: store.appData.workouts,
                exercises: store.appData.exercises,
                weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts
            )
            streak = cal.activeWeekStreak
        }
        return (
            UnitConverter.displayWeight(maxWeightKg, unit: wUnit),
            streak,
            UnitConverter.displayVolume(peakVolKg, unit: wUnit)
        )
    }

    public var body: some View {
        let payload = pulsePayload
        let pills = miniPills
        let scrubbedPoint = selectedIndex.flatMap { idx in
            payload.points.first(where: { $0.id == idx })
        }
        let maxChartY = max(1.0, payload.points.map(\.value).max() ?? 1.0) * 1.12

        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(scrubbedPoint?.label ?? payload.caption)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 8)
                    heroModePill
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(scrubbedPoint?.label ?? payload.caption)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    heroModePill
                }
            }

            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let scrubbedPoint {
                        Text(UnitConverter.formatInteger(scrubbedPoint.value))
                            .roundedNumeric(size: 34, weight: .bold)
                    } else {
                        CountingNumberText(value: payload.headlineValue * animProgress) { val in
                            UnitConverter.formatInteger(val)
                        }
                        .roundedNumeric(size: 34, weight: .bold)
                    }
                    Text(payload.unitTag)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                }

                Spacer()

                Text(scrubbedPoint?.sublabel ?? payload.trendBadge)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.tealCyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppTheme.tealCyan.opacity(0.12))
                    .clipShape(Capsule())
                    .lineLimit(1)
            }

            Chart(payload.points) { pt in
                let animatedValue = pt.value * animProgress

                AreaMark(
                    x: .value("Index", pt.id),
                    y: .value("Value", animatedValue)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.tealCyan.opacity(0.26), AppTheme.electricBlue.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Index", pt.id),
                    y: .value("Value", animatedValue)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))

                if let last = payload.points.last, pt.id == last.id {
                    PointMark(
                        x: .value("Index", pt.id),
                        y: .value("Value", animatedValue)
                    )
                    .foregroundStyle(AppTheme.coralOrange.opacity(beaconPulse ? 0.18 : 0.45))
                    .symbolSize(beaconPulse ? 185 : 80)

                    PointMark(
                        x: .value("Index", pt.id),
                        y: .value("Value", animatedValue)
                    )
                    .foregroundStyle(AppTheme.coralOrange)
                    .symbolSize(60)
                }

                if let scrubbedPoint, pt.id == scrubbedPoint.id {
                    RuleMark(x: .value("Selected", pt.id))
                        .foregroundStyle(AppTheme.electricBlue.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    PointMark(
                        x: .value("Selected", pt.id),
                        y: .value("Value", animatedValue)
                    )
                    .foregroundStyle(AppTheme.electricBlue)
                    .symbolSize(70)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...maxChartY)
            .chartXSelection(value: $selectedIndex)
            .mask {
                GeometryReader { geo in
                    Rectangle()
                        .frame(width: max(0, geo.size.width * revealProgress))
                }
            }
            .frame(height: layout.isCompactHeight ? 96 : 120)

            Divider()

            HStack(spacing: 8) {
                miniPill(
                    title: "Top Lift",
                    value: pills.topLift * animProgress,
                    unit: wUnit.rawValue.uppercased(),
                    unitColor: AppTheme.adaptiveBlue(for: colorScheme),
                    formatter: { UnitConverter.formatNumber($0) }
                )
                miniPill(
                    title: "Active Streak",
                    value: Double(pills.activeStreakWeeks) * animProgress,
                    unit: pills.activeStreakWeeks == 1 ? "WEEK" : "WEEKS",
                    unitColor: AppTheme.coralOrange,
                    valueColor: AppTheme.coralOrange,
                    formatter: { "\(Int($0.rounded()))" }
                )
                miniPill(
                    title: "Peak Session",
                    value: pills.peakSession * animProgress,
                    unit: wUnit.rawValue.uppercased(),
                    unitColor: AppTheme.tealCyan,
                    formatter: { UnitConverter.formatInteger($0) }
                )
            }
        }
        .fitTrackCard(padding: layout.isCompactHeight ? 14 : 18)
        .onAppear {
            if !hasAppeared {
                hasAppeared = true
                lastAnimatedToken = activationToken
                replayAnimation()
            } else if activationToken > 0 && activationToken != lastAnimatedToken {
                lastAnimatedToken = activationToken
                replayAnimation()
            } else {
                animProgress = 1.0
                revealProgress = 1.0
            }
            if !reduceMotion && !beaconPulse {
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                    beaconPulse = true
                }
            }
        }
        .onChange(of: activationToken) { _, newToken in
            guard newToken > 0, newToken != lastAnimatedToken else { return }
            lastAnimatedToken = newToken
            selectedIndex = nil
            replayAnimation()
        }
        .onChange(of: mode) { _, _ in
            selectedIndex = nil
            replayAnimation()
        }
        .onChange(of: window.displayLabel) { _, _ in
            selectedIndex = nil
            replayAnimation()
        }
        .onChange(of: selectedIndex) { _, newVal in
            isScrubbingChart = (newVal != nil)
        }
        .onDisappear {
            if replayTask != nil {
                replayTask?.cancel()
                replayTask = nil
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    animProgress = 1.0
                    revealProgress = 1.0
                }
            }
        }
    }

    private func replayAnimation() {
        replayTask?.cancel()
        replayTask = nil
        if reduceMotion {
            animProgress = 1.0
            revealProgress = 1.0
            return
        }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            animProgress = 0
            revealProgress = 0.02
        }
        replayTask = Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.85)) {
                animProgress = 1.0
                revealProgress = 1.0
            }
            replayTask = nil
        }
    }

    private func miniPill(
        title: String,
        value: Double,
        unit: String,
        unitColor: Color,
        valueColor: Color = .primary,
        formatter: @escaping @Sendable (Double) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                CountingNumberText(value: value, formatter: formatter)
                    .roundedNumeric(size: 15, weight: .bold)
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(unitColor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var heroModePill: some View {
        HStack(spacing: 2) {
            ForEach(HeroMode.allCases) { m in
                let isSelected = mode == m
                Button {
                    guard mode != m else { return }
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                        mode = m
                    }
                } label: {
                    Text(m.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AppTheme.cardBackground(for: colorScheme))
                                    .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "PulseHeroModePill", in: heroModeNamespace)
                            }
                        }
                }
                .buttonStyle(.liquidGlassPill)
            }
        }
        .padding(3)
        .background(AppTheme.secondarySurface(for: colorScheme))
        .clipShape(Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }
}
