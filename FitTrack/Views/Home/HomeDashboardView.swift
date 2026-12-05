import SwiftUI

public struct HomeDashboardView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @State private var showGoalEditor = false

    private var wUnit: WeightUnit { store.unitPreferences.weight }

    private var goalProgress: GoalProgressSummary {
        AnalyticsEngine.computeGoalProgress(
            workouts: store.appData.workouts,
            bodyweight: store.appData.bodyweight,
            goals: store.appData.goals,
            exercises: store.appData.exercises
        )
    }

    private var calendarAnalytics: CalendarAnalytics {
        AnalyticsEngine.computeCalendarAnalytics(
            workouts: store.appData.workouts,
            exercises: store.appData.exercises,
            weeklyWorkoutGoal: store.appData.goals.weeklyWorkouts
        )
    }

    private var weeklySparkline: (days: [(label: String, iso: String, volumeKg: Double)], maxVol: Double) {
        let monday = DateKey.mondayStartDate(for: Date())
        let labels = ["M", "T", "W", "T", "F", "S", "S"]
        var days: [(label: String, iso: String, volumeKg: Double)] = []
        for i in 0..<7 {
            let d = DateKey.addDays(i, to: monday)
            let iso = DateKey.format(d)
            let vol = store.appData.workouts
                .filter { $0.date == iso }
                .reduce(0.0) { $0 + AnalyticsEngine.computeWorkoutVolume($1, exercises: store.appData.exercises) }
            days.append((labels[i], iso, vol))
        }
        let maxVol = max(1.0, days.map(\.volumeKg).max() ?? 1.0)
        return (days, maxVol)
    }

    public init() {}

    public var body: some View {
        let progress = goalProgress
        let streaks = calendarAnalytics
        let spark = weeklySparkline
        let todayISO = DateKey.format(Date())

        Group {
            if layout.usesThreeColumnHome {
                HStack(alignment: .top, spacing: 12) {
                    activityRingCard(progress: progress, streaks: streaks)
                        .frame(maxWidth: .infinity)
                    weeklyVolumeCard(progress: progress, spark: spark, todayISO: todayISO)
                        .frame(maxWidth: .infinity)
                    targetWeightCard(progress: progress, streaks: streaks)
                        .frame(maxWidth: .infinity)
                }
            } else if layout.usesSideBySideDashboard {
                HStack(alignment: .top, spacing: 12) {
                    activityRingCard(progress: progress, streaks: streaks)
                        .frame(maxWidth: .infinity)

                    VStack(spacing: 12) {
                        weeklyVolumeCard(progress: progress, spark: spark, todayISO: todayISO)
                        targetWeightCard(progress: progress, streaks: streaks)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 12) {
                    activityRingCard(progress: progress, streaks: streaks)

                    HStack(alignment: .top, spacing: 12) {
                        weeklyVolumeCard(progress: progress, spark: spark, todayISO: todayISO)
                        targetWeightCard(progress: progress, streaks: streaks)
                    }
                }
            }
        }
        .sheet(isPresented: $showGoalEditor) {
            GoalEditorSheet()
        }
    }

    @ViewBuilder
    private func activityRingCard(progress: GoalProgressSummary, streaks: CalendarAnalytics) -> some View {
        let ringSize: CGFloat = layout.usesThreeColumnHome ? 116 : (layout.isCompactHeight ? 120 : 148)
        let ringLineWidth: CGFloat = ringSize < 130 ? 13 : 16

        VStack(alignment: .leading, spacing: layout.isCompactHeight ? 12 : 16) {
            HStack {
                Text("Activity Ring")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Button {
                    showGoalEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit training goals")
            }

            HStack(spacing: layout.isCompactHeight ? 16 : 22) {
                ActivityRingView(
                    percentage: progress.weekSessionsPct,
                    size: ringSize,
                    lineWidth: ringLineWidth
                )

                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Workouts")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(progress.weekSessionsDone)/\(progress.weekSessionsTarget)")
                                .roundedNumeric(size: layout.isCompactHeight ? 24 : 28, weight: .bold)
                                .foregroundStyle(AppTheme.coralOrange)
                            Text("SESSIONS")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.coralOrange)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly Volume")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(UnitConverter.formatInteger(UnitConverter.displayVolume(progress.weekVolumeKg, unit: wUnit)))
                                .roundedNumeric(size: layout.isCompactHeight ? 22 : 26, weight: .bold)
                                .foregroundStyle(AppTheme.tealCyan)
                                .minimumScaleFactor(0.75)
                                .lineLimit(1)
                            Text(wUnit.rawValue.uppercased())
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.tealCyan)
                        }
                        Text("Target: \(UnitConverter.formatInteger(UnitConverter.displayVolume(progress.weekVolumeTargetKg, unit: wUnit))) \(wUnit.rawValue) (\(progress.weekVolumePct)%)")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if layout.usesSideBySideDashboard && !layout.usesThreeColumnHome {
                Divider()
                HStack(spacing: 12) {
                    Label("\(streaks.activeWeekStreak)w active streak", systemImage: "flame.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.coralOrange)
                    Spacer()
                    Label("\(streaks.goalWeekStreak)w goal streak", systemImage: "trophy.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.tealCyan)
                }
            }
        }
        .fitTrackCard(padding: layout.isCompactHeight ? 15 : 18)
    }

    @ViewBuilder
    private func weeklyVolumeCard(
        progress: GoalProgressSummary,
        spark: (days: [(label: String, iso: String, volumeKg: Double)], maxVol: Double),
        todayISO: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Volume")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.secondarySurface(for: colorScheme))
                    .clipShape(Circle())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("This Week")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(UnitConverter.formatInteger(UnitConverter.displayVolume(progress.weekVolumeKg, unit: wUnit)))
                        .roundedNumeric(size: 24, weight: .bold)
                        .foregroundStyle(AppTheme.tealCyan)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    Text(wUnit.rawValue.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.tealCyan)
                }
            }

            Divider()

            VStack(spacing: 4) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(spark.days, id: \.iso) { day in
                        let pct = day.volumeKg > 0
                            ? max(0.18, day.volumeKg / spark.maxVol)
                            : 0.10
                        let isToday = day.iso == todayISO
                        GeometryReader { geo in
                            ZStack(alignment: .bottom) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.05))
                                Capsule()
                                    .fill(
                                        day.volumeKg > 0
                                            ? AppTheme.tealCyan
                                            : (isToday ? AppTheme.tealCyan.opacity(0.35) : Color.clear)
                                    )
                                    .frame(height: geo.size.height * pct)
                            }
                        }
                        .frame(height: 44)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(spark.days, id: \.iso) { day in
                        Text(day.label)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(day.iso == todayISO ? Color.primary : Color.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitTrackCard(padding: 15)
    }

    @ViewBuilder
    private func targetWeightCard(progress: GoalProgressSummary, streaks: CalendarAnalytics) -> some View {
        Button {
            showGoalEditor = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Target Weight")
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Circle())
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Goal")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(UnitConverter.formatWeightValue(progress.targetBodyweightKg, unit: wUnit))
                            .roundedNumeric(size: 24, weight: .bold)
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                        Text(wUnit.rawValue.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(
                            progress.currentBodyweightKg.map {
                                "Now \(UnitConverter.formatWeightWithUnit($0, unit: wUnit))"
                            } ?? "Start \(UnitConverter.formatWeightWithUnit(store.appData.goals.startBodyweightKg, unit: wUnit))"
                        )
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        Spacer()
                        Text("\(progress.bodyweightPct)%")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.adaptiveBlue(for: colorScheme))
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [AppTheme.electricBlue, AppTheme.tealCyan],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, geo.size.width * max(0.06, min(1.0, Double(progress.bodyweightPct) / 100.0))))
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text("\(streaks.activeWeekStreak)w streak")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fitTrackCard(padding: 15)
        }
        .buttonStyle(.plain)
    }
}
