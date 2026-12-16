import Foundation

public enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case kg
    case lbs

    public var id: String { rawValue }
}

public enum DistanceUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case km
    case miles

    public var id: String { rawValue }
}

public enum LengthUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case cm
    case `in`

    public var id: String { rawValue }
}

public struct UnitPreferences: Codable, Equatable, Hashable, Sendable {
    public var weight: WeightUnit
    public var distance: DistanceUnit
    public var length: LengthUnit

    public static let `default` = UnitPreferences(weight: .kg, distance: .km, length: .cm)

    public init(weight: WeightUnit = .kg, distance: DistanceUnit = .km, length: LengthUnit = .cm) {
        self.weight = weight
        self.distance = distance
        self.length = length
    }

    public var summaryLabel: String {
        "\(weight.rawValue) • \(distance.rawValue) • \(length.rawValue)"
    }
}

public enum UnitConverter {
    public static let kgToLbsFactor: Double = 2.2046226218
    public static let kmToMilesFactor: Double = 0.6213711922
    public static let cmToInFactor: Double = 0.3937007874

    public static func round1(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        let nonNegative = max(0, value)
        if nonNegative >= 1e14 { return nonNegative.rounded() }
        return (nonNegative * 10.0).rounded() / 10.0
    }

    public static func round1Signed(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        if abs(value) >= 1e14 { return value.rounded() }
        return (value * 10.0).rounded() / 10.0
    }

    // MARK: - Weight

    public static func displayWeight(_ kg: Double, unit: WeightUnit) -> Double {
        switch unit {
        case .kg: return round1(kg)
        case .lbs: return round1(kg * kgToLbsFactor)
        }
    }

    public static func canonicalWeight(_ displayValue: Double, unit: WeightUnit) -> Double {
        switch unit {
        case .kg: return round1(displayValue)
        case .lbs: return round1(displayValue / kgToLbsFactor)
        }
    }

    public static func displayVolume(_ volumeKg: Double, unit: WeightUnit) -> Double {
        switch unit {
        case .kg: return max(0, volumeKg).rounded()
        case .lbs: return max(0, volumeKg * kgToLbsFactor).rounded()
        }
    }

    public static func canonicalVolume(_ displayVolume: Double, unit: WeightUnit) -> Double {
        switch unit {
        case .kg: return max(0, displayVolume).rounded()
        case .lbs: return max(0, displayVolume / kgToLbsFactor).rounded()
        }
    }

    // MARK: - Distance

    public static func displayDistance(_ km: Double, unit: DistanceUnit) -> Double {
        switch unit {
        case .km: return round1(km)
        case .miles: return round1(km * kmToMilesFactor)
        }
    }

    public static func canonicalDistance(_ displayValue: Double, unit: DistanceUnit) -> Double {
        switch unit {
        case .km: return round1(displayValue)
        case .miles: return round1(displayValue / kmToMilesFactor)
        }
    }

    public static func speedUnitLabel(for unit: DistanceUnit) -> String {
        switch unit {
        case .km: return "km/h"
        case .miles: return "mph"
        }
    }

    public static func displaySpeed(distanceKm: Double, durationSec: Int, unit: DistanceUnit) -> Double? {
        guard distanceKm.isFinite, distanceKm > 0, durationSec > 0 else { return nil }
        let hours = Double(durationSec) / 3600.0
        let kmh = distanceKm / hours
        let value = unit == .km ? kmh : (kmh * kmToMilesFactor)
        return round1(value)
    }

    public static func canonicalDistanceKm(fromDisplaySpeed speed: Double, durationSec: Int, unit: DistanceUnit) -> Double {
        guard speed.isFinite, speed > 0, durationSec > 0 else { return 0 }
        let kmh = unit == .km ? speed : (speed / kmToMilesFactor)
        let hours = Double(durationSec) / 3600.0
        return ((kmh * hours) * 100.0).rounded() / 100.0
    }

    public static func formatIncline(_ percent: Double) -> String {
        let clamped = max(0, min(40, percent.isFinite ? percent : 0))
        return "\(formatNumber(clamped))%"
    }

    // MARK: - Length

    public static func displayLength(_ cm: Double, unit: LengthUnit) -> Double {
        switch unit {
        case .cm: return round1(cm)
        case .in: return round1(cm * cmToInFactor)
        }
    }

    public static func canonicalLength(_ displayValue: Double, unit: LengthUnit) -> Double {
        switch unit {
        case .cm: return round1(displayValue)
        case .in: return round1(displayValue / cmToInFactor)
        }
    }

    // MARK: - Formatting

    public static func formatNumber(_ value: Double, maxDecimals: Int = 1) -> String {
        guard value.isFinite else { return "0" }
        let rounded = round1(value)
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            if abs(rounded) < 1e15 {
                return String(rounded.clampedInt(min: -1_000_000_000_000, max: 1_000_000_000_000))
            }
            return String(format: "%.0f", rounded)
        }
        return String(format: "%.\(maxDecimals)f", rounded)
    }

    public static func formatInteger(_ value: Double, locale: Locale = AppLocalization.currentLocale) -> String {
        guard value.isFinite else { return "0" }
        let clamped = value.clamped(to: -1e15...1e15).rounded()
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = locale
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: clamped))
            ?? String(clamped.clampedInt(min: -1_000_000_000_000, max: 1_000_000_000_000))
    }

    public static func formatWeightValue(_ kg: Double, unit: WeightUnit) -> String {
        formatNumber(displayWeight(kg, unit: unit))
    }

    public static func formatWeightWithUnit(_ kg: Double, unit: WeightUnit) -> String {
        "\(formatWeightValue(kg, unit: unit)) \(unit.rawValue)"
    }

    public static func formatDistanceWithUnit(_ km: Double, unit: DistanceUnit) -> String {
        "\(formatNumber(displayDistance(km, unit: unit))) \(unit.rawValue)"
    }

    public static func formatLengthWithUnit(_ cm: Double, unit: LengthUnit) -> String {
        "\(formatNumber(displayLength(cm, unit: unit))) \(unit.rawValue)"
    }

    // MARK: - Height

    public static func heightToFeetInches(_ cm: Double) -> (feet: Int, inches: Int) {
        guard cm.isFinite, cm > 0 else { return (0, 0) }
        let totalInches = (cm / 2.54).clampedInt(min: 0, max: 120)
        return (totalInches / 12, totalInches % 12)
    }

    public static func feetInchesToCm(feet: Int, inches: Int) -> Double {
        let totalInches = max(0, min(10, feet)) * 12 + max(0, min(11, inches))
        return round1(Double(totalInches) * 2.54)
    }

    public static func formatHeight(_ cm: Double, unit: LengthUnit) -> String {
        guard cm.isFinite, cm > 0 else { return "—" }
        switch unit {
        case .cm:
            return "\(cm.clampedInt(min: 0, max: 300)) cm"
        case .in:
            let parts = heightToFeetInches(cm)
            return "\(parts.feet)'\(parts.inches)\""
        }
    }
}
