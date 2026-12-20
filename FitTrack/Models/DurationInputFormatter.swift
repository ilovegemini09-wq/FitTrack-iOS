import Foundation

public enum DurationInputFormatter: Sendable {
    public static let maxDigits = 6

    /// Strips non-ASCII digits, removes leading zeros, and caps to the rightmost `maxDigits`.
    public static func sanitizeDigits(_ raw: String) -> String {
        let asciiDigits = raw.filter { $0.isASCII && $0.isNumber }
        let trimmedLeadingZeros = asciiDigits.drop(while: { $0 == "0" })
        if trimmedLeadingZeros.count > maxDigits {
            return String(trimmedLeadingZeros.suffix(maxDigits))
        }
        return String(trimmedLeadingZeros)
    }

    /// Appends a single ASCII digit right-to-left, ignoring leading zeros and capping at `maxDigits`.
    public static func appendDigit(_ digit: Character, to digits: String) -> String {
        guard digit.isASCII && digit.isNumber else { return digits }
        let clean = sanitizeDigits(digits)
        if clean.isEmpty && digit == "0" {
            return ""
        }
        guard clean.count < maxDigits else {
            return clean
        }
        return clean + String(digit)
    }

    /// Appends up to two zeros (":00" quick action) without exceeding `maxDigits`.
    public static func appendDoubleZero(to digits: String) -> String {
        let clean = sanitizeDigits(digits)
        guard !clean.isEmpty else { return "" }
        let available = maxDigits - clean.count
        guard available > 0 else { return clean }
        return clean + String(repeating: "0", count: min(2, available))
    }

    /// Drops the rightmost digit and removes any newly exposed leading zeros.
    public static func backspace(from digits: String) -> String {
        let clean = sanitizeDigits(digits)
        guard !clean.isEmpty else { return "" }
        return sanitizeDigits(String(clean.dropLast()))
    }

    /// Formats 0–4 digits as `MM:SS`, 5 digits as `H:MM:SS`, and 6 digits as `HH:MM:SS`.
    public static func formatDisplay(digits: String) -> String {
        let d = sanitizeDigits(digits)
        if d.count <= 4 {
            let padded = String(repeating: "0", count: max(0, 4 - d.count)) + d
            let mins = padded.prefix(2)
            let secs = padded.suffix(2)
            return "\(mins):\(secs)"
        } else if d.count == 5 {
            let hours = d.prefix(1)
            let mins = d.dropFirst(1).prefix(2)
            let secs = d.suffix(2)
            return "\(hours):\(mins):\(secs)"
        } else {
            let hours = d.prefix(2)
            let mins = d.dropFirst(2).prefix(2)
            let secs = d.suffix(2)
            return "\(hours):\(mins):\(secs)"
        }
    }

    /// Parses right-to-left digit buffer into seconds with overflow protection and domain bounds clamping.
    public static func seconds(fromDigits digits: String) -> Int {
        let d = sanitizeDigits(digits)
        guard !d.isEmpty else { return 0 }

        let secs = Int(d.suffix(2)) ?? 0
        let mins: Int
        let hours: Int

        if d.count <= 4 {
            mins = d.count > 2 ? (Int(d.dropLast(2)) ?? 0) : 0
            hours = 0
        } else {
            mins = Int(d.dropLast(2).suffix(2)) ?? 0
            hours = Int(d.dropLast(4)) ?? 0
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

    /// Converts canonical seconds back into a minimal right-to-left digit buffer.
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
            if m > 0 {
                return sanitizeDigits(String(format: "%d%02d", m, s))
            }
            return sanitizeDigits(String(s))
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
