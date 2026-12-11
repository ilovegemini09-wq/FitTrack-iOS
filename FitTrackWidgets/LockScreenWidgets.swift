import SwiftUI
import WidgetKit

struct FitTrackSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct FitTrackSnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> FitTrackSnapshotEntry {
        FitTrackSnapshotEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (FitTrackSnapshotEntry) -> Void) {
        let snapshot = SharedAppGroup.readSnapshot() ?? .placeholder
        completion(FitTrackSnapshotEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitTrackSnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedAppGroup.readSnapshot() ?? .placeholder
        let entry = FitTrackSnapshotEntry(date: now, snapshot: snapshot)

        // Refresh shortly after local midnight so daily kcal/steps roll over cleanly.
        let nextMidnight = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(60 * 60)

        completion(Timeline(entries: [entry], policy: .after(nextMidnight)))
    }
}

// MARK: - 1. Weekly Goal Ring (accessoryCircular)

struct WeeklyGoalLockScreenWidget: Widget {
    let kind = "com.minh.fittrack.native.widget.weeklyGoal"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FitTrackSnapshotProvider()) { entry in
            WeeklyGoalAccessoryView(snapshot: entry.snapshot)
                .containerBackground(.clear, for: .widget)
                .widgetURL(FitTrackDeepLink.url(for: .home))
        }
        .configurationDisplayName("Weekly Goal")
        .description("Track workouts completed toward your weekly goal.")
        .supportedFamilies([.accessoryCircular])
    }
}

private struct WeeklyGoalAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        Gauge(value: snapshot.weeklyProgressFraction) {
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 10, weight: .bold))
        } currentValueLabel: {
            Text("\(snapshot.weeklyWorkoutsCompleted)/\(snapshot.weeklyWorkoutsGoal)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.75)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(WidgetPalette.coralOrange)
        .widgetAccentable()
    }
}

// MARK: - 2. Up Next Program Day (accessoryRectangular)

struct UpNextProgramLockScreenWidget: Widget {
    let kind = "com.minh.fittrack.native.widget.upNext"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FitTrackSnapshotProvider()) { entry in
            UpNextProgramAccessoryView(snapshot: entry.snapshot)
                .containerBackground(.clear, for: .widget)
                .widgetURL(deepLinkURL(for: entry.snapshot))
        }
        .configurationDisplayName("Up Next Workout")
        .description("Jump into your active workout or next scheduled program day.")
        .supportedFamilies([.accessoryRectangular])
    }

    private func deepLinkURL(for snapshot: WidgetSnapshot) -> URL {
        if snapshot.hasActiveWorkout {
            return FitTrackDeepLink.url(for: .activeWorkout)
        }
        if snapshot.upNextDayTitle != nil {
            return FitTrackDeepLink.url(
                for: .startUpNextProgramDay(programId: snapshot.upNextProgramId, dayId: snapshot.upNextDayId)
            )
        }
        return FitTrackDeepLink.url(for: .quickStart)
    }
}

private struct UpNextProgramAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let lang = snapshot.languageCode

        VStack(alignment: .leading, spacing: 2) {
            if snapshot.hasActiveWorkout {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.caption2.weight(.bold))
                    Text(WidgetL10n.string("ACTIVE WORKOUT", languageCode: lang))
                        .font(.caption2.weight(.heavy))
                }
                .widgetAccentable()

                Text(snapshot.activeWorkoutTitle ?? WidgetL10n.string("Workout", languageCode: lang))
                    .font(.headline.weight(.bold))
                    .lineLimit(1)

                Text(WidgetL10n.string("Tap to resume", languageCode: lang))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if let dayTitle = snapshot.upNextDayTitle {
                HStack(spacing: 4) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.caption2.weight(.bold))
                    Text(WidgetL10n.string("UP NEXT", languageCode: lang))
                        .font(.caption2.weight(.heavy))
                    if let mins = snapshot.upNextEstimatedMinutes, mins > 0 {
                        Text("· \(mins)m")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .widgetAccentable()

                Text(dayTitle)
                    .font(.headline.weight(.bold))
                    .lineLimit(1)

                Text(snapshot.upNextDaySubtitle ?? snapshot.upNextProgramName ?? "")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "dumbbell.fill")
                        .font(.caption2.weight(.bold))
                    Text(WidgetL10n.string("QUICK START", languageCode: lang))
                        .font(.caption2.weight(.heavy))
                }
                .widgetAccentable()

                Text(WidgetL10n.string("Quick Workout", languageCode: lang))
                    .font(.headline.weight(.bold))
                    .lineLimit(1)

                Text(WidgetL10n.string("Tap to start training", languageCode: lang))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Today's Burn & Steps (accessoryRectangular / accessoryInline)

struct TodayBurnStepsLockScreenWidget: Widget {
    let kind = "com.minh.fittrack.native.widget.todayBurnSteps"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FitTrackSnapshotProvider()) { entry in
            TodayBurnStepsAccessoryView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(.clear, for: .widget)
                .widgetURL(FitTrackDeepLink.url(for: .home))
        }
        .configurationDisplayName("Today's Burn & Steps")
        .description("See today's active calories burned and step count on your Lock Screen.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

private struct TodayBurnStepsAccessoryView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot
    let date: Date

    var body: some View {
        let lang = snapshot.languageCode
        let todayKey = WidgetSnapshot.currentLocalDateKey(now: date)
        let kcal = snapshot.effectiveTodayActiveKcal(forDateKey: todayKey)
        let steps = snapshot.effectiveTodaySteps(forDateKey: todayKey)
        let kcalText = WidgetL10n.formatInteger(kcal, languageCode: lang)
        let stepsText = WidgetL10n.formatInteger(steps, languageCode: lang)

        if family == .accessoryInline {
            Label {
                Text("\(kcalText) kcal · \(WidgetL10n.formatCompactSteps(steps))")
            } icon: {
                Image(systemName: "flame.fill")
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(WidgetL10n.string("TODAY", languageCode: lang))
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.caption.weight(.bold))
                        .widgetAccentable()
                    Text("\(kcalText) kcal")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    Image(systemName: "figure.walk")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(WidgetL10n.format("%@ steps", languageCode: lang, stepsText))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
