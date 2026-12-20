import SwiftUI

// MARK: - Phase Section Header (Warm-Up / Main Workout / Cool-Down)

public struct WorkoutPhaseSectionHeader: View {
    @Environment(\.colorScheme) private var colorScheme

    public let phase: WorkoutPhase
    public let countText: String
    public let skipTitle: String?
    public let onSkip: (() -> Void)?

    public init(
        phase: WorkoutPhase,
        countText: String,
        skipTitle: String? = nil,
        onSkip: (() -> Void)? = nil
    ) {
        self.phase = phase
        self.countText = countText
        self.skipTitle = skipTitle
        self.onSkip = onSkip
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: phase.iconName)
                .font(.caption.weight(.bold))
                .foregroundStyle(phase.accentColor)
                .frame(width: 24, height: 24)
                .background(phase.accentColor.opacity(0.14))
                .clipShape(Circle())

            Text(phase.localizedTitle())
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)

            Text(countText)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Spacer(minLength: 4)

            if let skipTitle, let onSkip {
                Button(action: onSkip) {
                    Text(skipTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.secondarySurface(for: colorScheme))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 4)
    }
}

// MARK: - Compact Checklist Card for Warm-Up & Cool-Down Items

public struct MobilityChecklistCardView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public let exLog: WorkoutExerciseLog
    public let exercise: ExerciseDefinition?
    public let phase: WorkoutPhase
    public let targetHoldSec: Int?
    public let onInspect: () -> Void
    public let onToggleComplete: () -> Void
    public let onSkip: () -> Void

    @State private var holdEndDate: Date?
    @State private var completedHoldChimeFired = false

    public init(
        exLog: WorkoutExerciseLog,
        exercise: ExerciseDefinition?,
        phase: WorkoutPhase,
        targetHoldSec: Int?,
        onInspect: @escaping () -> Void,
        onToggleComplete: @escaping () -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.exLog = exLog
        self.exercise = exercise
        self.phase = phase
        self.targetHoldSec = targetHoldSec
        self.onInspect = onInspect
        self.onToggleComplete = onToggleComplete
        self.onSkip = onSkip
    }

    private var isCompleted: Bool {
        !exLog.sets.isEmpty && exLog.sets.allSatisfy(\.completed)
    }

    private var displayName: String {
        exercise.map { ExerciseLocalization.localizedName(for: $0, locale: store.resolvedLocale) } ?? exLog.exerciseId
    }

    private var detailSubtitle: String {
        if let note = exLog.note, !note.isEmpty {
            return note
        }
        if let hold = targetHoldSec, hold > 0 {
            return L10n.format("%lld × %llds", locale: store.resolvedLocale, max(1, exLog.sets.count), hold)
        }
        let reps = exLog.sets.first?.reps ?? 10
        return L10n.format("%lld × %lld", locale: store.resolvedLocale, max(1, exLog.sets.count), reps)
    }

    public var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleComplete) {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isCompleted ? phase.accentColor : Color.secondary.opacity(0.6))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: isCompleted)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCompleted ? .secondary : .primary)
                        .strikethrough(isCompleted)
                        .lineLimit(1)

                    Button(action: onInspect) {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Text(detailSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let holdSec = targetHoldSec, holdSec > 0, !isCompleted {
                holdTimerButton(durationSec: holdSec)
            }

            Button(action: onSkip) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Skip", locale: store.resolvedLocale))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(AppTheme.cardBackground(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    isCompleted ? phase.accentColor.opacity(0.35) : AppTheme.cardBorder(for: colorScheme),
                    lineWidth: 1
                )
        )
    }

    @ViewBuilder
    private func holdTimerButton(durationSec: Int) -> some View {
        if let endDate = holdEndDate {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let remaining = max(0, Int(ceil(endDate.timeIntervalSince(context.date))))
                Button {
                    holdEndDate = nil
                    completedHoldChimeFired = false
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill")
                            .font(.caption2.weight(.bold))
                        Text("\(remaining)s")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(phase.accentColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .onChange(of: remaining) { _, next in
                    if next == 0 && !completedHoldChimeFired {
                        completedHoldChimeFired = true
                        store.audioManager.impactLight()
                        store.audioManager.play(.restComplete)
                        holdEndDate = nil
                        if !isCompleted {
                            onToggleComplete()
                        }
                    }
                }
            }
        } else {
            Button {
                completedHoldChimeFired = false
                store.audioManager.impactLight()
                holdEndDate = Date().addingTimeInterval(TimeInterval(durationSec))
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.caption2.weight(.bold))
                    Text("\(durationSec)s")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(phase.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(phase.accentColor.opacity(0.14))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Start Hold", locale: store.resolvedLocale))
        }
    }
}
