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

        if showGlyph {
            // Vercel-style equilateral-ish triangle, 14pt wide, vertically centered.
            let triangle = CGMutablePath()
            triangle.move(to: CGPoint(x: 7, y: 14))
            triangle.addLine(to: CGPoint(x: 14, y: 2))
            triangle.addLine(to: CGPoint(x: 0, y: 2))
            triangle.closeSubpath()
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.addPath(triangle)
            context.fillPath()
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
