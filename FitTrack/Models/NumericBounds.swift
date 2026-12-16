import Foundation

public enum DomainBounds: Sendable {
    public static let maxWeightKg: Double = 2_000
    public static let maxReps: Int = 10_000
    public static let maxDistanceKm: Double = 1_000
    public static let maxDurationSec: Int = 86_400
    public static let maxManualCaloriesKcal: Double = 50_000
    public static let minHeightCm: Double = 50
    public static let maxHeightCm: Double = 280
    public static let minBodyweightKg: Double = 20
    public static let maxBodyweightKg: Double = 500
    public static let maxInclinePercent: Double = 50
    public static let maxSteps: Int = 500_000
}

public extension Double {
    func clamped(to range: ClosedRange<Double>, fallback: Double = 0) -> Double {
        guard isFinite else { return fallback }
        return Swift.min(range.upperBound, Swift.max(range.lowerBound, self))
    }

    func clampedInt(min minValue: Int = 0, max maxValue: Int = 1_000_000, fallback: Int = 0) -> Int {
        guard isFinite else { return fallback }
        let lo = Double(minValue)
        let hi = Double(maxValue)
        let rounded = self.rounded()
        if rounded <= lo { return minValue }
        if rounded >= hi { return maxValue }
        return Int(rounded)
    }

    func clampedInt64(
        min minValue: Int64 = 0,
        max maxValue: Int64 = 4_000_000_000_000,
        fallback: Int64 = 0
    ) -> Int64 {
        guard isFinite else { return fallback }
        let lo = Double(minValue)
        let hi = Double(maxValue)
        let rounded = self.rounded()
        if rounded <= lo { return minValue }
        if rounded >= hi { return maxValue }
        return Int64(rounded)
    }
}

public extension Int {
    func saturatingAdd(_ other: Int, max maxValue: Int = Int.max) -> Int {
        let (sum, overflow) = addingReportingOverflow(other)
        if overflow {
            return other >= 0 ? maxValue : Int.min
        }
        return Swift.min(maxValue, sum)
    }
}
