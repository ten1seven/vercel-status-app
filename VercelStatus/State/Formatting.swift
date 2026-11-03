import Foundation

enum Formatting {
    static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let isoNoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseISO(_ string: String?) -> Date? {
        guard let string else { return nil }
        return iso.date(from: string) ?? isoNoFraction.date(from: string)
    }

    static func relativeString(_ date: Date) -> String {
        if abs(date.timeIntervalSinceNow) < 60 { return "just now" }
        return relative.localizedString(for: date, relativeTo: Date())
    }

    static func duration(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded())
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes < 60 { return rest == 0 ? "\(minutes)m" : "\(minutes)m \(rest)s" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    static func currency(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: value)) ?? String(format: "$%.2f", value)
    }

    static func quantity(_ value: Double, unit: String?) -> String {
        let number: String
        switch value {
        case 1_000_000_000...: number = String(format: "%.2fB", value / 1_000_000_000)
        case 1_000_000...: number = String(format: "%.2fM", value / 1_000_000)
        case 10_000...: number = String(format: "%.1fK", value / 1_000)
        case 100...: number = String(format: "%.0f", value)
        default: number = value == value.rounded() ? String(format: "%.0f", value) : String(format: "%.2f", value)
        }
        guard let unit, !unit.isEmpty else { return number }
        return "\(number) \(shortUnit(unit))"
    }

    /// FOCUS ConsumedUnit values are spelled out ("gigabyte-hour"); abbreviate the common ones.
    static func shortUnit(_ unit: String) -> String {
        switch unit.lowercased() {
        case "gigabyte", "gigabytes", "gb": return "GB"
        case "gigabyte-hour", "gigabyte-hours", "gb-hrs": return "GB-hr"
        case "gigabyte-month": return "GB-mo"
        case "byte", "bytes": return "B"
        case "hour", "hours": return "hr"
        case "minute", "minutes": return "min"
        case "second", "seconds": return "s"
        default: return unit.lowercased()
        }
    }

    /// Vercel billing periods are calendar months aligned to Los Angeles time (see `vercel usage`).
    static func billingPeriod(containing date: Date = Date()) -> (start: Date, end: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let components = calendar.dateComponents([.year, .month], from: date)
        let start = calendar.date(from: components)!
        let end = calendar.date(byAdding: .month, value: 1, to: start)!
        return (start, end)
    }

    enum CountdownStyle { case full, days }

    /// "4 days 3 hr", "5 hr 12 min", "40 min"; `.days` gives "22 days" / "1 day" / "5 hr".
    static func countdown(to date: Date, from now: Date = Date(), style: CountdownStyle = .full) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if style == .days {
            if days > 0 { return "\(days) day\(days == 1 ? "" : "s")" }
            if hours > 0 { return "\(hours) hr" }
            return "\(max(1, minutes)) min"
        }
        if days > 0 { return hours > 0 ? "\(days) day\(days == 1 ? "" : "s") \(hours) hr" : "\(days) day\(days == 1 ? "" : "s")" }
        if hours > 0 { return minutes > 0 ? "\(hours) hr \(minutes) min" : "\(hours) hr" }
        return "\(max(1, minutes)) min"
    }

    /// Compact count: 1,234 → "1.2K", 178,000 → "178K".
    static func count(_ value: Double) -> String {
        value < 1_000 ? String(Int(value.rounded())) : value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)))
    }

    /// Error-rate style percent: two decimals below 1%, one below 10%, whole numbers above.
    static func rate(_ fraction: Double) -> String {
        let value = fraction * 100
        if value == 0 { return "0%" }
        if value < 0.01 { return "<0.01%" }
        if value < 1 { return String(format: "%.2f%%", value) }
        if value < 10 { return String(format: "%.1f%%", value) }
        return "\(Int(value.rounded()))%"
    }

    static func percent(_ fraction: Double) -> String {
        let value = fraction * 100
        if value > 0 && value < 1 { return "<1%" }
        return "\(Int(value.rounded()))%"
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}
