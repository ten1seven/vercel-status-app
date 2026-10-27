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

    /// Small template image for the menu bar: a rounded track with a filled portion.
    /// Alpha is all that matters in a template image, so the track is drawn translucent.
    static func menuBarImage(fraction: Double) -> NSImage {
        let size = NSSize(width: 30, height: 8)
        let image = NSImage(size: size, flipped: false) { rect in
            let track = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3.5, yRadius: 3.5)
            NSColor.black.withAlphaComponent(0.28).setFill()
            track.fill()

            let clamped = max(0, min(1, fraction))
            let minWidth: CGFloat = clamped > 0 ? 7 : 0
            let width = max(minWidth, rect.width * clamped)
            if width > 0 {
                let fillRect = NSRect(x: rect.minX + 1, y: rect.minY + 1, width: max(0, width - 2), height: rect.height - 2)
                let fill = NSBezierPath(roundedRect: fillRect, xRadius: 3, yRadius: 3)
                NSColor.black.setFill()
                fill.fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Horizontal progress bar with a rounded track, tinted by utilization.
struct UsageBar: View {
    let fraction: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(GaugeStyle.color(for: fraction).gradient)
                    .frame(width: max(fraction > 0 ? height : 0, geometry.size.width * min(1, fraction)))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}

/// Large gauge: title, big percentage, bar, and reset countdown.
struct PrimaryGauge: View {
    let metric: UsageMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(metric.title)
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Formatting.percent(metric.rawFraction))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("\(metric.usedLabel) \(metric.limitLabel ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            UsageBar(fraction: metric.fraction)
            if let reset = metric.resetDate {
                Text("Resets in \(Formatting.countdown(to: reset))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Compact gauge row for a single service.
struct ServiceGauge: View {
    let metric: UsageMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(metric.title)
                    .font(.callout)
                    .lineLimit(1)
                Spacer()
                Text(metric.usedLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if metric.limit != nil {
                    Text(Formatting.percent(metric.rawFraction))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 36, alignment: .trailing)
                } else if let label = metric.limitLabel {
                    Text(label)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 36, alignment: .trailing)
                }
            }
            UsageBar(fraction: metric.limit == nil ? 0 : metric.fraction, height: 5)
        }
    }
}
