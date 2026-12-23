import Foundation

public enum DurationInputFormatter: Sendable {
    public static let maxDigits = 6

    /// Strips non-ASCII digits and caps to the leftmost `maxDigits`, preserving leading zeros.
    public static func sanitizeDigits(_ raw: String) -> String {
        let asciiDigits = raw.filter { $0.isASCII && $0.isNumber }
        if asciiDigits.count > maxDigits {
            return String(asciiDigits.prefix(maxDigits))
        }
        return String(asciiDigits)
    }

    /// Appends a single ASCII digit minutes-first, preserving leading zeros and capping at `maxDigits`.
    public static func appendDigit(_ digit: Character, to digits: String) -> String {
        guard digit.isASCII && digit.isNumber else { return digits }
        let clean = sanitizeDigits(digits)
        guard clean.count < maxDigits else {
            return clean
        }
        return clean + String(digit)
    }

    /// Appends ":00" (or pads minutes to two digits then appends "00") without exceeding `maxDigits`.
    public static func appendDoubleZero(to digits: String) -> String {
        let clean = sanitizeDigits(digits)
        guard !clean.isEmpty else { return "" }
        if clean.count == 1 {
            return "0\(clean)00"
        }
        if clean.count == 2 {
            return "\(clean)00"
        }
        let available = maxDigits - clean.count
        guard available > 0 else { return clean }
        return clean + String(repeating: "0", count: min(2, available))
    }

    /// Drops the rightmost digit while preserving any leading zeros.
    public static func backspace(from digits: String) -> String {
        let clean = sanitizeDigits(digits)
        guard !clean.isEmpty else { return "" }
        return String(clean.dropLast())
    }

    /// Formats minutes-first:
    /// - 0 digits: `00:00`
    /// - 1 digit (`1`): `01:00`
    /// - 2 digits (`12`): `12:00`
    /// - 3 digits (`123`): `12:30`
    /// - 4 digits (`1235`): `12:35`
    /// - 5 digits (`11500`): `1:15:00`
    /// - 6 digits (`101530`): `10:15:30`
    public static func formatDisplay(digits: String) -> String {
        let d = sanitizeDigits(digits)
        switch d.count {
        case 0:
            return "00:00"
        case 1:
            return "0\(d):00"
        case 2:
            return "\(d):00"
        case 3:
            let mins = d.prefix(2)
            let tensSec = d.suffix(1)
            return "\(mins):\(tensSec)0"
        case 4:
            let mins = d.prefix(2)
            let secs = d.suffix(2)
            return "\(mins):\(secs)"
        case 5:
            let hours = d.prefix(1)
            let mins = d.dropFirst(1).prefix(2)
            let secs = d.suffix(2)
            return "\(hours):\(mins):\(secs)"
        default:
            let hours = d.prefix(2)
            let mins = d.dropFirst(2).prefix(2)
            let secs = d.suffix(2)
            return "\(hours):\(mins):\(secs)"
        }
    }

    /// Parses minutes-first digit buffer into seconds with overflow protection and domain bounds clamping.
    public static func seconds(fromDigits digits: String) -> Int {
        let d = sanitizeDigits(digits)
        guard !d.isEmpty else { return 0 }

        let hours: Int
        let mins: Int
        let secs: Int

        switch d.count {
        case 1, 2:
            hours = 0
            mins = Int(d) ?? 0
            secs = 0
        case 3:
            hours = 0
            mins = Int(d.prefix(2)) ?? 0
            secs = (Int(d.suffix(1)) ?? 0) * 10
        case 4:
            hours = 0
            mins = Int(d.prefix(2)) ?? 0
            secs = Int(d.suffix(2)) ?? 0
        case 5:
            hours = Int(d.prefix(1)) ?? 0
            mins = Int(d.dropFirst(1).prefix(2)) ?? 0
            secs = Int(d.suffix(2)) ?? 0
        default:
            hours = Int(d.prefix(2)) ?? 0
            mins = Int(d.dropFirst(2).prefix(2)) ?? 0
            secs = Int(d.suffix(2)) ?? 0
        }

        let (hourSec, hourOverflow) = hours.multipliedReportingOverflow(by: 3600)
        if hourOverflow { return DomainBounds.maxDurationSec }
        let (minSec, minOverflow) = mins.multipliedReportingOverflow(by: 60)
        if minOverflow { return DomainBounds.maxDurationSec }
        let (hmSec, hmOverflow) = hourSec.addingReportingOverflow(minSec)
        if hmOverflow { return DomainBounds.maxDurationSec }
        let (total, totalOverflow) = hmSec.addingReportingOverflow(secs)
        if totalOverflow { return DomainBounds.maxDurationSec }

        return max(0, min(DomainBounds.maxDurationSec, total))
    }

    /// Converts canonical seconds back into a minutes-first digit buffer.
    public static func digits(fromSeconds totalSeconds: Int) -> String {
        let clamped = max(0, min(DomainBounds.maxDurationSec, totalSeconds))
        guard clamped > 0 else { return "" }

        if clamped >= 3600 {
            let h = clamped / 3600
            let m = (clamped % 3600) / 60
            let s = clamped % 60
            return sanitizeDigits(String(format: "%d%02d%02d", h, m, s))
        } else {
            let m = clamped / 60
            let s = clamped % 60
            if s == 0 {
                return String(m)
            }
            return String(format: "%02d%02d", m, s)
        }
    }

    /// Adjusts duration seconds by a signed delta, clamped to `0...DomainBounds.maxDurationSec`.
    public static func adjustSeconds(_ currentSeconds: Int, deltaSeconds: Int) -> Int {
        let clampedCurrent = max(0, min(DomainBounds.maxDurationSec, currentSeconds))
        let (adjusted, overflow) = clampedCurrent.addingReportingOverflow(deltaSeconds)
        if overflow {
            return deltaSeconds > 0 ? DomainBounds.maxDurationSec : 0
        }
        return max(0, min(DomainBounds.maxDurationSec, adjusted))
    }

    /// Formats canonical seconds as `MM:SS` under 1 hour and `H:MM:SS` at or above 1 hour.
    public static func formatAdaptive(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        if clamped >= 3600 {
            let h = clamped / 3600
            let m = (clamped % 3600) / 60
            let s = clamped % 60
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return DateKey.formatDurationMMSS(clamped)
    }
}
