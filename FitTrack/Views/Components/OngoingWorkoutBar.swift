import SwiftUI

public struct OngoingWorkoutBar: View {
    @Environment(\.responsiveLayout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let draft: ActiveWorkoutDraft
    public let exercises: [ExerciseDefinition]
    public let isNativeTabAccessory: Bool
    public let onExpand: () -> Void
    public let onDiscard: () -> Void

    @State private var confirmDiscard = false
    @State private var livePulse = false

    public init(
        draft: ActiveWorkoutDraft,
        exercises: [ExerciseDefinition],
        isNativeTabAccessory: Bool = false,
        onExpand: @escaping () -> Void,
        onDiscard: @escaping () -> Void
    ) {
        self.draft = draft
        self.exercises = exercises
        self.isNativeTabAccessory = isNativeTabAccessory
        self.onExpand = onExpand
        self.onDiscard = onDiscard
    }

    private var subtitle: String {
        let count = draft.exercises.count
        if count == 0 { return L10n.string("No exercise") }
        if count == 1 {
            let firstID = draft.exercises[0].exerciseId
            if let def = exercises.first(where: { $0.id == firstID }) {
                return ExerciseLocalization.localizedName(for: def)
            }
            return L10n.string("1 exercise")
        }
        return L10n.format("%lld exercises", count)
    }

    public var body: some View {
        if #available(iOS 26.0, *), isNativeTabAccessory {
            NativeAccessoryOngoingWorkoutContent(
                draft: draft,
                subtitle: subtitle,
                confirmDiscard: $confirmDiscard,
                livePulse: $livePulse,
                onExpand: onExpand,
                onDiscard: onDiscard
            )
        } else {
            standardBarBody
        }
    }

    private var standardBarBody: some View {
        let compact = layout.isCompactHeight
        let buttonSize: CGFloat = compact ? 28 : 32

        return TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))

            HStack(spacing: compact ? 8 : 10) {
                Button(action: onExpand) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: compact ? 12 : 13, weight: .bold))
                        .frame(width: buttonSize, height: buttonSize)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.liquidGlassIcon)

                if confirmDiscard {
                    HStack(spacing: 8) {
                        Text("Discard?")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button("Keep") {
                            confirmDiscard = false
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Capsule())

                        Button("Discard") {
                            confirmDiscard = false
                            onDiscard()
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.red)
                        .clipShape(Capsule())
                    }
                } else {
                    Button(action: onExpand) {
                        VStack(spacing: compact ? 0 : 1) {
                            HStack(spacing: 6) {
                                ZStack {
                                    if !reduceMotion {
                                        Circle()
                                            .fill(Color.green.opacity(livePulse ? 0.0 : 0.45))
                                            .frame(width: livePulse ? 16 : 8, height: livePulse ? 16 : 8)
                                    }
                                    Circle()
                                        .fill(Color.green)
                                        .frame(width: 8, height: 8)
                                }
                                .onAppear {
                                    guard !reduceMotion, !livePulse else { return }
                                    withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                                        livePulse = true
                                    }
                                }
                                Text("Workout")
                                    .font(compact ? .caption.weight(.bold) : .subheadline.weight(.bold))
                                Text(DateKey.formatDurationMMSS(elapsed))
                                    .roundedNumeric(size: compact ? 13 : 14, weight: .bold)
                                    .contentTransition(.numericText())
                            }
                            if !compact {
                                Text(subtitle)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.liquidGlassPill)
                }

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                        confirmDiscard.toggle()
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(width: buttonSize, height: buttonSize)
                }
                .buttonStyle(.liquidGlassIcon)
            }
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 6 : 8)
            .liquidGlassCapsule()
        }
    }
}

@available(iOS 26.0, *)
private struct NativeAccessoryOngoingWorkoutContent: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let draft: ActiveWorkoutDraft
    let subtitle: String
    @Binding var confirmDiscard: Bool
    @Binding var livePulse: Bool
    let onExpand: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        let isInline = (placement == .inline)

        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))

            HStack(spacing: 10) {
                Button(action: onExpand) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                if confirmDiscard && !isInline {
                    HStack(spacing: 8) {
                        Text("Discard?")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button("Keep") {
                            confirmDiscard = false
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.glass)
                        .tint(.primary)

                        Button("Discard") {
                            confirmDiscard = false
                            onDiscard()
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.glassProminent)
                        .tint(.red)
                    }
                } else {
                    Button(action: onExpand) {
                        HStack(spacing: 8) {
                            ZStack {
                                if !reduceMotion {
                                    Circle()
                                        .fill(Color.green.opacity(livePulse ? 0.0 : 0.45))
                                        .frame(width: livePulse ? 14 : 8, height: livePulse ? 14 : 8)
                                }
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 8, height: 8)
                            }
                            .onAppear {
                                guard !reduceMotion, !livePulse else { return }
                                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                                    livePulse = true
                                }
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text("Workout")
                                        .font(.subheadline.weight(.bold))
                                        .lineLimit(1)
                                    Text(DateKey.formatDurationMMSS(elapsed))
                                        .roundedNumeric(size: 13, weight: .bold)
                                        .contentTransition(.numericText())
                                }
                                if !isInline {
                                    Text(subtitle)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.plain)
                }

                if !isInline {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            confirmDiscard.toggle()
                        }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isInline ? 4 : 6)
        }
    }
}
