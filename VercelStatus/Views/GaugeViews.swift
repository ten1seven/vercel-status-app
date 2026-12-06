import SwiftUI
import AppKit

enum GaugeStyle {
    /// Green below 60%, orange to 90%, red above.
    static func color(for fraction: Double) -> Color {
        switch fraction {
        case ..<0.6: return .green
        case ..<0.9: return .orange
        default: return .red
        }
    }

    static func triangleSymbol(pointSize: CGFloat) -> NSImage? {
        NSImage(systemSymbolName: "triangle.fill", accessibilityDescription: "Vercel")?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular))
    }

    /// Template image for the menu bar: the Vercel triangle followed by a rounded track with a filled portion.
    /// Drawn with CoreGraphics into a 2x bitmap; alpha is all that matters in a template image, so the
    /// track is translucent and the fill is opaque.
    static func menuBarImage(fraction: Double, showGlyph: Bool = true) -> NSImage {
        let scale: CGFloat = 2
        let glyphWidth: CGFloat = showGlyph ? 19 : 0
        let bar = CGRect(x: glyphWidth, y: 4, width: 30, height: 8)
        let size = CGSize(width: glyphWidth + bar.width, height: 16)

        guard let context = CGContext(
            data: nil,
            width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return NSImage(systemSymbolName: "triangle.fill", accessibilityDescription: nil)! }
        context.scaleBy(x: scale, y: scale)
        context.setAllowsAntialiasing(true)

        if showGlyph, let symbol = GaugeStyle.triangleSymbol(pointSize: 13) {
            // SF Symbol triangle.fill (rounded corners, matching the system warning glyph), fit into a
            // 15×14pt box and vertically centered. Only alpha matters in a template image.
            let box = CGRect(x: 0, y: 1, width: 15, height: 14)
            let scaleFactor = min(box.width / symbol.size.width, box.height / symbol.size.height)
            let size = CGSize(width: symbol.size.width * scaleFactor, height: symbol.size.height * scaleFactor)
            let rect = CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            symbol.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
        }

        context.setFillColor(CGColor(gray: 0, alpha: 0.3))
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 4, cornerHeight: 4, transform: nil))
        context.fillPath()

        let clamped = max(0, min(1, fraction))
        if clamped > 0 {
            let inset = bar.insetBy(dx: 1.5, dy: 1.5)
            let width = max(inset.height, inset.width * clamped)
            let fill = CGRect(x: inset.minX, y: inset.minY, width: width, height: inset.height)
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.addPath(CGPath(roundedRect: fill, cornerWidth: inset.height / 2, cornerHeight: inset.height / 2, transform: nil))
            context.fillPath()
        }

        guard let cgImage = context.makeImage() else { return NSImage(size: size) }
        let image = NSImage(cgImage: cgImage, size: size)
        image.isTemplate = true
        return image
    }
}

/// Hero panel: big percentage, what it is a percentage of, and the bar. Mirrors the exported card.
struct HeroGauge: View {
    let metric: UsageMetric
    let caption: String
    let accent: Color
    var pace: UsagePace? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Formatting.percent(metric.rawFraction))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CardTheme.primary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(caption)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(CardTheme.emphasis)
                    Text("\(metric.usedLabel) \(metric.limitLabel ?? "")")
                        .font(.system(size: 11))
                        .foregroundStyle(CardTheme.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            CardBar(fraction: metric.fraction, color: accent, height: 10, marker: pace?.expectedFraction)
                .animation(.easeOut(duration: 0.3), value: metric.fraction)
                .help(pace.map { "The tick marks even spending: \(Formatting.currency($0.credit * $0.expectedFraction)) after \($0.billedDays) billed day\($0.billedDays == 1 ? "" : "s")." } ?? "")
            if let pace {
                PaceLine(pace: pace)
            }
        }
        .cardPanel(cornerRadius: 16, padding: 16)
    }
}

/// Compact stat tile: caption, value, detail line, and an optional thin bar.
struct StatTile: View {
    let title: String
    let value: String
    let detail: String
    var bar: (fraction: Double, color: Color)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CardLabel(title, size: 9)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(CardTheme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            if let bar {
                CardBar(fraction: bar.fraction, color: bar.color, height: 3)
                    .padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardPanel(cornerRadius: 12, padding: 11)
    }
}

/// Service row: name, quantity, cost, and a thin bar. Pass a color to share the account accent;
/// nil tints each row by its own utilization (Hobby allotments).
struct ServiceRow: View {
    let metric: UsageMetric
    var color: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(metric.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Spacer()
                if let label = metric.limitLabel {
                    Text(label)
                        .font(.system(size: 11))
                        .foregroundStyle(CardTheme.label)
                        .monospacedDigit()
                }
                Text(metric.usedLabel)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
            }
            CardBar(fraction: metric.limit == nil ? 0 : metric.fraction,
                    color: color ?? GaugeStyle.color(for: metric.rawFraction),
                    height: 5)
                .animation(.easeOut(duration: 0.3), value: metric.fraction)
        }
    }
}

/// Projection under the credit bar. The headline states the outcome in plain words; colour is kept to
/// the icon, in tints light enough to read on the dark surface.
struct PaceLine: View {
    let pace: UsagePace

    enum Outcome {
        case usedUp, willExceed, mayExceed, close, within

        var symbol: String {
            switch self {
            case .usedUp, .willExceed: return "exclamationmark.triangle.fill"
            case .mayExceed: return "exclamationmark.circle.fill"
            case .close: return "gauge.with.dots.needle.67percent"
            case .within: return "checkmark.circle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .usedUp, .willExceed: return CardTheme.danger
            case .mayExceed, .close: return CardTheme.warning
            case .within: return CardTheme.positive
            }
        }
    }

    static func outcome(for pace: UsagePace) -> Outcome {
        if pace.spent >= pace.credit { return .usedUp }
        if pace.projectedLow > pace.credit { return .willExceed }
        if pace.projectedHigh > pace.credit { return .mayExceed }
        if pace.projectedHigh > pace.credit * 0.9 { return .close }
        return .within
    }

    private var outcome: Outcome { Self.outcome(for: pace) }
    private var credit: String { Formatting.currency(pace.credit) }

    private var range: String {
        let low = Formatting.currency(pace.projectedLow), high = Formatting.currency(pace.projectedHigh)
        return low == high ? low : "\(low)–\(high)"
    }

    private var headline: String {
        switch outcome {
        case .usedUp: return "Included credit used up"
        case .willExceed: return "Projected to go over the \(credit) credit"
        case .mayExceed: return "Could go over the \(credit) credit"
        case .close: return "Projected to land just under the \(credit) credit"
        case .within: return "Projected to stay within the \(credit) credit"
        }
    }

    private var detail: String {
        let end = Formatting.shortDate(pace.periodEnd)
        var parts = ["Projected \(range) by \(end) at \(Formatting.currency(pace.averageRate))/day"]
        if outcome == .usedUp {
            parts = ["Projected \(Formatting.currency(pace.projected)) by \(end); the rest is billed on demand"]
        } else if let cross = pace.crossDate {
            parts.append("credit runs out ~\(Formatting.shortDate(cross))")
        }
        if let total = pace.lastCycleTotal { parts.append("last cycle \(Formatting.currency(total))") }
        if pace.isEarlyEstimate { parts.append("early estimate") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: outcome.symbol)
                .font(.system(size: 12))
                .foregroundStyle(outcome.tint)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CardTheme.primary)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(CardTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .help("Projected from billed days only. Billing posts about a day late, so today isn't counted yet. The range runs from the last three days' rate to the cycle average.")
    }
}

/// One service whose spend stands out.
struct MoverRow: View {
    let mover: UsageMover

    private var symbol: (name: String, color: Color) {
        for kind in mover.kinds {
            switch kind {
            case .new: return ("sparkles", .purple)
            case .surging: return ("arrow.up.right", .orange)
            case .falling: return ("arrow.down.right", .green)
            case .steady: break
            }
        }
        return ("equal", CardTheme.secondary)
    }

    /// Each label names both daily rates it compares, so a percentage never stands alone.
    private var tags: String {
        let now = "\(Formatting.currency(mover.currentPerDay))/day"
        let then = mover.baselinePerDay.map { "\(Formatting.currency($0))/day" } ?? ""
        let rateShown = mover.kinds.contains { if case .steady = $0 { return false } else { return true } }
        return mover.kinds.map { kind in
            switch kind {
            case .new: return "\(now) now · none at the end of last cycle"
            case .surging(let ratio): return String(format: "%@ now · %.1f× the %@ at the end of last cycle", now, ratio, then)
            case .falling(let ratio): return "\(now) now · down \(Int(((1 - ratio) * 100).rounded()))% from \(then) at the end of last cycle"
            case .steady(let perCycle):
                return rateShown ? "steady, ≈ \(Formatting.currency(perCycle))/cycle" : "steady \(now) ≈ \(Formatting.currency(perCycle))/cycle"
            }
        }.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(symbol.color)
                .frame(width: 14)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(mover.serviceName)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Text(Formatting.currency(mover.current))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                Text(tags)
                    .font(.system(size: 11))
                    .foregroundStyle(CardTheme.secondary)
                if let tip = mover.tip {
                    Text(tip)
                        .font(.system(size: 10))
                        .foregroundStyle(CardTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .help("Average daily spend over this cycle's billed days, compared with the average over the last \(UsageMover.baselineDays) days of last cycle.")
    }
}

/// Daily metered spend for the cycle: one bar per billed day, empty slots for the days still to come,
/// and a dashed line at the even-spend budget (credit ÷ cycle days). Days at or under it are green, days over it amber.
struct DailySpendChart: View {
    let daily: DailyUsage
    let periodStart: Date
    let periodEnd: Date
    /// Spend per day that would exactly use the credit; nil hides the budget line (Hobby, no credit).
    let budgetPerDay: Double?
    let accent: Color

    private var cycleDays: Int { max(1, Int((periodEnd.timeIntervalSince(periodStart) / 86_400).rounded())) }
    private var values: [Double] { (0..<daily.billedDays).map { daily.dayTotal($0) } }

    var body: some View {
        let values = values
        let peak = values.enumerated().max { $0.element < $1.element }
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                let slots = cycleDays
                let gap: CGFloat = slots > 24 ? 2 : 3
                let barWidth = max(1, (size.width - gap * CGFloat(slots - 1)) / CGFloat(slots))
                let top = max(values.max() ?? 0, (budgetPerDay ?? 0) * 1.25, 0.01)

                for slot in 0..<slots {
                    let x = CGFloat(slot) * (barWidth + gap)
                    let radius = min(2, barWidth / 2)
                    if slot < values.count {
                        let value = values[slot]
                        let height = value > 0 ? max(2, size.height * CGFloat(value / top)) : 0
                        // With a budget, colour says which side of the line the day landed on; without one
                        // (Hobby), bars follow the card accent.
                        let color: Color = budgetPerDay.map { value > $0 ? CardTheme.warning : CardTheme.positive }
                            ?? accent.opacity(0.85)
                        let rect = CGRect(x: x, y: size.height - height, width: barWidth, height: height)
                        context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(color))
                    } else {
                        let rect = CGRect(x: x, y: size.height - 2, width: barWidth, height: 2)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(.white.opacity(0.1)))
                    }
                }

                if let budget = budgetPerDay, budget > 0 {
                    let y = size.height - size.height * CGFloat(budget / top)
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(line, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(height: 56)
            .accessibilityElement()
            .accessibilityLabel("Daily spend this cycle")

            HStack {
                Text(Formatting.shortDate(periodStart))
                Spacer()
                if let peak, peak.element > 0 {
                    Text("peak \(Formatting.currency(peak.element)) on \(Formatting.shortDate(periodStart.addingTimeInterval(Double(peak.offset) * 86_400)))")
                }
                Spacer()
                Text(Formatting.shortDate(periodEnd))
            }
            .font(.system(size: 10))
            .foregroundStyle(CardTheme.tertiary)
        }
    }
}
