import Foundation

public struct SetDisplayItem: Identifiable, Equatable, Sendable {
    public let workoutSet: WorkoutSet
    public let index: Int
    public let setType: SetType
    public let workingNumber: Int
    public let prevSetType: SetType?

    public var id: String { workoutSet.id }

    public var canDropSet: Bool {
        index > 0 && prevSetType != .warmup
    }
}

public struct SetDisplayGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let parentType: SetType
    public var items: [SetDisplayItem]
    public var hasDrops: Bool
}

public enum SetGrouping {
    /// Groups workout sets into visual containers matching SimpleFitTrack:
    /// - Working set numbers increment on `.normal`, `.failure`, and `.superset` (skipping `.warmup` and `.drop`).
    /// - Consecutive `.drop` sets attach to the preceding `.normal`, `.failure`, or `.superset` group.
    public static func buildGroups(from sets: [WorkoutSet]) -> [SetDisplayGroup] {
        var workingCounter = 0
        var groups: [SetDisplayGroup] = []

        for (idx, s) in sets.enumerated() {
            let setType = s.setType ?? .normal
            let prevSetType: SetType? = idx > 0 ? (sets[idx - 1].setType ?? .normal) : nil

            if setType == .normal || setType == .failure || setType == .superset {
                workingCounter += 1
            }

            let item = SetDisplayItem(
                workoutSet: s,
                index: idx,
                setType: setType,
                workingNumber: max(1, workingCounter),
                prevSetType: prevSetType
            )

            if setType == .drop,
               let lastIdx = groups.indices.last,
               groups[lastIdx].parentType == .normal
                || groups[lastIdx].parentType == .failure
                || groups[lastIdx].parentType == .superset {
                groups[lastIdx].items.append(item)
                groups[lastIdx].hasDrops = true
            } else {
                groups.append(
                    SetDisplayGroup(
                        id: s.id,
                        parentType: setType,
                        items: [item],
                        hasDrops: setType == .drop
                    )
                )
            }
        }

        return groups
    }

    /// Returns `false` when the immediately following set is an uncompleted Drop Set (`.drop`),
    /// matching "Drop Set · No rest", and `true` otherwise (including on the final Drop Set).
    public static func shouldAutoStartRest(in sets: [WorkoutSet], completedIndex: Int) -> Bool {
        guard completedIndex >= 0, completedIndex < sets.count else { return true }
        let nextIndex = completedIndex + 1
        guard nextIndex < sets.count else { return true }
        let nextSet = sets[nextIndex]
        if (nextSet.setType ?? .normal) == .drop && !nextSet.completed {
            return false
        }
        return true
    }
}
