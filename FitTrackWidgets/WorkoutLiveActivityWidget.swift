import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            let banner = LockScreenWorkoutLiveActivityView(context: context)
                .widgetURL(FitTrackDeepLink.url(for: .activeWorkout))

            if #available(iOS 26.0, *) {
                banner
                    .activityBackgroundTint(.clear)
                    .activitySystemActionForegroundColor(WidgetPalette.skyAccent)
            } else {
                banner
                    .activityBackgroundTint(Color.black.opacity(0.68))
                    .activitySystemActionForegroundColor(WidgetPalette.skyAccent)
            }
        } dynamicIsland: { context in
            let activelyResting = isActivelyResting(context: context)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(activelyResting ? WidgetPalette.tealCyan : WidgetPalette.liveGreen)
                                .frame(width: 7, height: 7)
                            Text(context.state.workoutTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Text(activelyResting ? context.state.currentExerciseName : context.state.displayNextExerciseName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        if activelyResting,
                           let restStart = context.state.restStartDate,
                           let restEnd = context.state.restEndDate {
                            let safeStart = min(restStart, restEnd)
                            Text(timerInterval: safeStart...restEnd, countsDown: true)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(WidgetPalette.tealCyan)
                                .multilineTextAlignment(.trailing)
                        } else {
                            Text(context.attributes.startedAt, style: .timer)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(WidgetPalette.skyAccent)
                                .multilineTextAlignment(.trailing)
                        }

                        Text("\(context.state.completedSets)/\(context.state.totalSets)")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if activelyResting,
                       let restStart = context.state.restStartDate,
                       let restEnd = context.state.restEndDate {
                        let safeStart = min(restStart, restEnd)
                        VStack(spacing: 8) {
                            ProgressView(timerInterval: safeStart...restEnd, countsDown: true) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .tint(WidgetPalette.tealCyan)

                            RestActionButtonsRow(languageCode: context.state.languageCode, compact: true)
                        }
                        .padding(.top, 4)
                    } else {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                if context.state.restEndDate != nil && context.isStale {
                                    Text(WidgetL10n.string("Rest Complete", languageCode: context.state.languageCode))
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(WidgetPalette.coralOrange)
                                }
                                Text(context.state.nextSetSummary)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            LogOrFinishActionPill(
                                hasUncompletedSet: context.state.hasUncompletedSet,
                                languageCode: context.state.languageCode
                            )
                        }
                        .padding(.top, 4)
                    }
                }
            } compactLeading: {
                Image(systemName: activelyResting ? "timer" : "dumbbell.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(activelyResting ? WidgetPalette.tealCyan : WidgetPalette.skyAccent)
            } compactTrailing: {
                if activelyResting,
                   let restStart = context.state.restStartDate,
                   let restEnd = context.state.restEndDate {
                    let safeStart = min(restStart, restEnd)
                    Text(timerInterval: safeStart...restEnd, countsDown: true)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WidgetPalette.tealCyan)
                        .frame(maxWidth: 46)
                        .multilineTextAlignment(.trailing)
                } else {
                    Text(context.attributes.startedAt, style: .timer)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WidgetPalette.skyAccent)
                        .frame(maxWidth: 48)
                        .multilineTextAlignment(.trailing)
                }
            } minimal: {
                Image(systemName: activelyResting ? "timer" : "dumbbell.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(activelyResting ? WidgetPalette.tealCyan : WidgetPalette.skyAccent)
            }
            .widgetURL(FitTrackDeepLink.url(for: .activeWorkout))
            .keylineTint(activelyResting ? WidgetPalette.tealCyan : WidgetPalette.electricBlue)
        }
    }

    private func isActivelyResting(context: ActivityViewContext<WorkoutActivityAttributes>) -> Bool {
        context.state.restEndDate != nil && !context.isStale && context.state.isResting()
    }
}

private struct LockScreenWorkoutLiveActivityView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    private var activelyResting: Bool {
        context.state.restEndDate != nil && !context.isStale && context.state.isResting()
    }

    private var restJustFinished: Bool {
        context.state.restEndDate != nil && context.isStale
    }

    var body: some View {
        let lang = context.state.languageCode

        VStack(alignment: .leading, spacing: 10) {
            if activelyResting,
               let restStart = context.state.restStartDate,
               let restEnd = context.state.restEndDate {
                let safeStart = min(restStart, restEnd)

                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "timer")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(WidgetPalette.tealCyan)
                        Text(WidgetL10n.string("REST", languageCode: lang))
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(WidgetPalette.tealCyan)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(WidgetPalette.tealCyan.opacity(0.18))
                    .clipShape(Capsule())

                    Text(context.state.currentExerciseName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(timerInterval: safeStart...restEnd, countsDown: true)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WidgetPalette.tealCyan)
                        .multilineTextAlignment(.trailing)
                }

                ProgressView(timerInterval: safeStart...restEnd, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(WidgetPalette.tealCyan)

                HStack(spacing: 8) {
                    Text(context.state.nextSetSummary)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    RestActionButtonsRow(languageCode: lang, compact: false)
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(restJustFinished ? WidgetPalette.coralOrange : WidgetPalette.liveGreen)
                            .frame(width: 8, height: 8)
                        Text(restJustFinished
                             ? WidgetL10n.string("Rest Complete", languageCode: lang)
                             : context.state.workoutTitle)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(restJustFinished ? WidgetPalette.coralOrange : .secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Text("\(context.state.completedSets)/\(context.state.totalSets)")
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.10))
                        .clipShape(Capsule())

                    Text(context.attributes.startedAt, style: .timer)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WidgetPalette.skyAccent)
                        .multilineTextAlignment(.trailing)
                }

                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.displayNextExerciseName)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(context.state.nextSetSummary)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    LogOrFinishActionPill(
                        hasUncompletedSet: context.state.hasUncompletedSet,
                        languageCode: lang
                    )
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

private struct RestActionButtonsRow: View {
    let languageCode: String
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button(intent: AdjustRestTimerIntent(deltaSeconds: -15)) {
                Text("-15s")
                    .font(.system(size: compact ? 11 : 12, weight: .bold, design: .rounded))
                    .padding(.horizontal, compact ? 9 : 10)
                    .padding(.vertical, compact ? 5 : 6)
                    .background(Color.primary.opacity(0.14))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: AdjustRestTimerIntent(deltaSeconds: 15)) {
                Text("+15s")
                    .font(.system(size: compact ? 11 : 12, weight: .bold, design: .rounded))
                    .padding(.horizontal, compact ? 9 : 10)
                    .padding(.vertical, compact ? 5 : 6)
                    .background(Color.primary.opacity(0.14))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: SkipRestTimerIntent()) {
                Text(WidgetL10n.string("Skip", languageCode: languageCode))
                    .font(.system(size: compact ? 11 : 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, compact ? 10 : 12)
                    .padding(.vertical, compact ? 5 : 6)
                    .background(WidgetPalette.electricBlue)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct LogOrFinishActionPill: View {
    let hasUncompletedSet: Bool
    let languageCode: String

    var body: some View {
        if hasUncompletedSet {
            Button(intent: LogNextSetIntent()) {
                Label(
                    WidgetL10n.string("Log Set", languageCode: languageCode),
                    systemImage: "checkmark.circle.fill"
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(WidgetPalette.electricBlue)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        } else {
            Text(WidgetL10n.string("Open to Finish", languageCode: languageCode))
                .font(.caption2.weight(.bold))
                .foregroundStyle(WidgetPalette.tealCyan)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(WidgetPalette.tealCyan.opacity(0.18))
                .clipShape(Capsule())
        }
    }
}
