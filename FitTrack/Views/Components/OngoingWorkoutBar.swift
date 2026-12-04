import SwiftUI

public struct OngoingWorkoutBar: View {
    public let draft: ActiveWorkoutDraft
    public let exercises: [ExerciseDefinition]
    public let onExpand: () -> Void
    public let onDiscard: () -> Void

    @State private var confirmDiscard = false

    public init(
        draft: ActiveWorkoutDraft,
        exercises: [ExerciseDefinition],
        onExpand: @escaping () -> Void,
        onDiscard: @escaping () -> Void
    ) {
        self.draft = draft
        self.exercises = exercises
        self.onExpand = onExpand
        self.onDiscard = onDiscard
    }

    private var subtitle: String {
        let count = draft.exercises.count
        if count == 0 { return "No exercise" }
        if count == 1 {
            let firstID = draft.exercises[0].exerciseId
            return exercises.first(where: { $0.id == firstID })?.name ?? "1 exercise"
        }
        return "\(count) exercises"
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(draft.startedAt)))

            HStack(spacing: 10) {
                Button(action: onExpand) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                if confirmDiscard {
                    HStack(spacing: 8) {
                        Text("Discard workout?")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button("Keep") {
                            confirmDiscard = false
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(Capsule())

                        Button("Discard") {
                            confirmDiscard = false
                            onDiscard()
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.red)
                        .clipShape(Capsule())
                    }
                } else {
                    Button(action: onExpand) {
                        VStack(spacing: 1) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 8, height: 8)
                                Text("Workout")
                                    .font(.subheadline.weight(.bold))
                                Text(DateKey.formatDurationMMSS(elapsed))
                                    .roundedNumeric(size: 14, weight: .bold)
                            }
                            Text(subtitle)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    confirmDiscard.toggle()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
        }
    }
}
