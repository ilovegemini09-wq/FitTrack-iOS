import CoreGraphics
import Foundation

// MARK: - Bento Block Kind & Size

public enum HomeBlockKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case activityRing
    case volume
    case targetWeight
    case steps
    case distance
    case caloriesBurned
    case workoutStreak
    case exercise1RM
    case muscleGroupSplit
    case sessionDuration

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .activityRing: return L10n.string("Activity Ring")
        case .volume: return L10n.string("Volume")
        case .targetWeight: return L10n.string("Target Weight")
        case .steps: return L10n.string("Steps")
        case .distance: return L10n.string("Distance")
        case .caloriesBurned: return L10n.string("Calories Burned")
        case .workoutStreak: return L10n.string("Workout Streak")
        case .exercise1RM: return L10n.string("Exercise 1RM")
        case .muscleGroupSplit: return L10n.string("Muscle Split")
        case .sessionDuration: return L10n.string("Session Duration")
        }
    }

    public var subtitle: String {
        switch self {
        case .activityRing: return L10n.string("Weekly workout & volume goals")
        case .volume: return L10n.string("Weekly training tonnage")
        case .targetWeight: return L10n.string("Bodyweight progress toward goal")
        case .steps: return L10n.string("Daily steps from Apple Health")
        case .distance: return L10n.string("Walking & running distance")
        case .caloriesBurned: return L10n.string("3-tier active calorie burn")
        case .workoutStreak: return L10n.string("Active weeks & daily streak")
        case .exercise1RM: return L10n.string("Estimated 1RM strength tracker")
        case .muscleGroupSplit: return L10n.string("Weekly muscle group balance")
        case .sessionDuration: return L10n.string("Average & total training time")
        }
    }

    public var iconName: String {
        switch self {
        case .activityRing: return "circle.circle.fill"
        case .volume: return "scalemass.fill"
        case .targetWeight: return "target"
        case .steps: return "figure.walk"
        case .distance: return "map.fill"
        case .caloriesBurned: return "flame.fill"
        case .workoutStreak: return "bolt.fill"
        case .exercise1RM: return "dumbbell.fill"
        case .muscleGroupSplit: return "chart.pie.fill"
        case .sessionDuration: return "timer"
        }
    }

    public var accentHex: UInt32 {
        switch self {
        case .activityRing: return 0xFF5E2B
        case .volume: return 0x00B4A6
        case .targetWeight: return 0x0066CC
        case .steps: return 0x38BDF8
        case .distance: return 0x00B4A6
        case .caloriesBurned: return 0xFF5E2B
        case .workoutStreak: return 0xF59E0B
        case .exercise1RM: return 0x0066CC
        case .muscleGroupSplit: return 0x0284C7
        case .sessionDuration: return 0x0D9488
        }
    }

    public var defaultSize: HomeBlockSize {
        switch self {
        case .activityRing: return .large
        case .volume, .targetWeight: return .square
        case .steps, .distance, .caloriesBurned, .workoutStreak, .exercise1RM, .sessionDuration: return .square
        case .muscleGroupSplit: return .wide
        }
    }

    public var isDefaultStarter: Bool {
        switch self {
        case .activityRing, .volume, .targetWeight: return true
        default: return false
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = HomeBlockKind(rawValue: raw) ?? .volume
    }
}

public enum HomeBlockSize: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case square
    case wide
    case large

    public var id: String { rawValue }

    public var shortCode: String {
        switch self {
        case .square: return "S"
        case .wide: return "W"
        case .large: return "L"
        }
    }

    public var displayName: String {
        switch self {
        case .square: return L10n.string("Square (1×1)")
        case .wide: return L10n.string("Wide (2×1)")
        case .large: return L10n.string("Large (2×2)")
        }
    }

    public var colSpan: Int {
        switch self {
        case .square: return 1
        case .wide, .large: return 2
        }
    }

    public var rowSpan: Int {
        switch self {
        case .square, .wide: return 1
        case .large: return 2
        }
    }

    public var nextCycledSize: HomeBlockSize {
        switch self {
        case .square: return .wide
        case .wide: return .large
        case .large: return .square
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = HomeBlockSize(rawValue: raw) ?? .square
    }
}

public struct HomeBentoItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var kind: HomeBlockKind
    public var size: HomeBlockSize
    public var exerciseId: String?

    public init(
        id: UUID = UUID(),
        kind: HomeBlockKind,
        size: HomeBlockSize? = nil,
        exerciseId: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.size = size ?? kind.defaultSize
        self.exerciseId = exerciseId
    }

    public static var defaultLayout: [HomeBentoItem] {
        [
            HomeBentoItem(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(),
                kind: .activityRing,
                size: .large
            ),
            HomeBentoItem(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000002") ?? UUID(),
                kind: .volume,
                size: .square
            ),
            HomeBentoItem(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000003") ?? UUID(),
                kind: .targetWeight,
                size: .square
            ),
        ]
    }
}

// MARK: - 2-Column Auto-Reflow Layout Engine

public struct BentoPlacedRect: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let item: HomeBentoItem
    public let frame: CGRect
    public let gridRow: Int
    public let gridCol: Int

    public init(id: UUID, item: HomeBentoItem, frame: CGRect, gridRow: Int, gridCol: Int) {
        self.id = id
        self.item = item
        self.frame = frame
        self.gridRow = gridRow
        self.gridCol = gridCol
    }
}

public struct BentoGridLayoutResult: Equatable, Sendable {
    public let placements: [BentoPlacedRect]
    public let totalHeight: CGFloat
    public let cellWidth: CGFloat
    public let unitRowHeight: CGFloat

    public init(
        placements: [BentoPlacedRect],
        totalHeight: CGFloat,
        cellWidth: CGFloat,
        unitRowHeight: CGFloat
    ) {
        self.placements = placements
        self.totalHeight = totalHeight
        self.cellWidth = cellWidth
        self.unitRowHeight = unitRowHeight
    }
}

public enum BentoGridLayoutEngine: Sendable {
    public static let spacing: CGFloat = 12

    /// Order-preserving 2-column auto-reflow packing:
    /// - Consecutive 1x1 squares pair side-by-side cleanly.
    /// - Full-width blocks (2x1 Wide, 2x2 Large) advance to a fresh full row so
    ///   reordering remains deterministic and matches the user's drop position.
    public static func computeLayout(
        items: [HomeBentoItem],
        containerWidth: CGFloat,
        spacing: CGFloat = BentoGridLayoutEngine.spacing,
        unitRowHeight: CGFloat? = nil
    ) -> BentoGridLayoutResult {
        let safeWidth = max(240, containerWidth.isFinite ? containerWidth : 361)
        let cellWidth = max(110, (safeWidth - spacing) / 2.0)
        let rowHeight = unitRowHeight ?? max(156, min(192, cellWidth * 0.96))

        var placements: [BentoPlacedRect] = []
        placements.reserveCapacity(items.count)

        var currentRow = 0
        var currentCol = 0

        for item in items {
            let colSpan = item.size.colSpan
            let rowSpan = item.size.rowSpan

            if colSpan == 2 {
                if currentCol != 0 {
                    currentRow += 1
                    currentCol = 0
                }
                let x: CGFloat = 0
                let y = CGFloat(currentRow) * (rowHeight + spacing)
                let width = cellWidth * 2.0 + spacing
                let height = CGFloat(rowSpan) * rowHeight + CGFloat(max(0, rowSpan - 1)) * spacing

                placements.append(
                    BentoPlacedRect(
                        id: item.id,
                        item: item,
                        frame: CGRect(x: x, y: y, width: width, height: height),
                        gridRow: currentRow,
                        gridCol: 0
                    )
                )
                currentRow += rowSpan
                currentCol = 0
            } else {
                let x = CGFloat(currentCol) * (cellWidth + spacing)
                let y = CGFloat(currentRow) * (rowHeight + spacing)

                placements.append(
                    BentoPlacedRect(
                        id: item.id,
                        item: item,
                        frame: CGRect(x: x, y: y, width: cellWidth, height: rowHeight),
                        gridRow: currentRow,
                        gridCol: currentCol
                    )
                )
                if currentCol == 0 {
                    currentCol = 1
                } else {
                    currentRow += 1
                    currentCol = 0
                }
            }
        }

        let maxY = placements.map(\.frame.maxY).max() ?? 0
        return BentoGridLayoutResult(
            placements: placements,
            totalHeight: maxY,
            cellWidth: cellWidth,
            unitRowHeight: rowHeight
        )
    }

    public static func targetIndex(
        forDragCenter center: CGPoint,
        draggingID: UUID,
        placements: [BentoPlacedRect],
        containerWidth: CGFloat? = nil
    ) -> Int? {
        guard let currentIndex = placements.firstIndex(where: { $0.id == draggingID }) else {
            return nil
        }

        let currentPlacement = placements[currentIndex]
        if currentPlacement.frame.contains(center) {
            return nil
        }

        let inferredWidth = containerWidth ?? max(240, placements.map(\.frame.maxX).max() ?? 361)
        let items = placements.map(\.item)
        let rowHeight: CGFloat? = placements.first(where: { $0.item.size.rowSpan == 1 })?.frame.height

        for (index, placement) in placements.enumerated() where placement.id != draggingID {
            let insetX = min(14, placement.frame.width * 0.12)
            let insetY = min(14, placement.frame.height * 0.12)
            let hitRect = placement.frame.insetBy(dx: insetX, dy: insetY)
            guard hitRect.contains(center) else { continue }

            // Simulate post-swap layout to ensure the dragged card won't immediately ping-pong back
            var simulatedItems = items
            let moved = simulatedItems.remove(at: currentIndex)
            let clampedTarget = max(0, min(simulatedItems.count, index))
            simulatedItems.insert(moved, at: clampedTarget)

            let simulatedLayout = computeLayout(
                items: simulatedItems,
                containerWidth: inferredWidth,
                spacing: spacing,
                unitRowHeight: rowHeight
            )
            if let simulatedPlacement = simulatedLayout.placements.first(where: { $0.id == draggingID }) {
                if simulatedPlacement.frame.contains(center) {
                    return index
                }
                let oldDx = center.x - currentPlacement.frame.midX
                let oldDy = center.y - currentPlacement.frame.midY
                let newDx = center.x - simulatedPlacement.frame.midX
                let newDy = center.y - simulatedPlacement.frame.midY
                if (newDx * newDx + newDy * newDy) < (oldDx * oldDx + oldDy * oldDy) {
                    return index
                }
            }
        }

        return nil
    }

    public static func liveResizeFrame(
        startFrame: CGRect,
        translation: CGSize,
        cellWidth: CGFloat,
        unitRowHeight: CGFloat,
        containerWidth: CGFloat,
        spacing: CGFloat = BentoGridLayoutEngine.spacing
    ) -> CGRect {
        let minWidth = cellWidth * 0.85
        let minHeight = unitRowHeight * 0.85
        let maxWidth = max(cellWidth * 2.0 + spacing, containerWidth)
        let maxHeight = unitRowHeight * 2.0 + spacing

        let rawWidth = startFrame.width + translation.width
        let rawHeight = startFrame.height + translation.height

        let clampedWidth = min(maxWidth, max(minWidth, rawWidth))
        let clampedHeight = min(maxHeight, max(minHeight, rawHeight))

        let originX: CGFloat
        if startFrame.minX + clampedWidth > containerWidth {
            originX = max(0, containerWidth - clampedWidth)
        } else {
            originX = startFrame.minX
        }

        return CGRect(
            x: originX,
            y: startFrame.minY,
            width: clampedWidth,
            height: clampedHeight
        )
    }

    public static func snappedSize(
        forPreviewSize size: CGSize,
        cellWidth: CGFloat,
        unitRowHeight: CGFloat
    ) -> HomeBlockSize {
        let wideThreshold = cellWidth * 1.35
        let tallThreshold = unitRowHeight * 1.35

        if size.height >= tallThreshold {
            return .large
        }
        if size.width >= wideThreshold {
            return .wide
        }
        return .square
    }
}
