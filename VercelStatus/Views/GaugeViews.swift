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
            CardBar(fraction: metric.fraction, color: accent, height: 10)
                .animation(.easeOut(duration: 0.3), value: metric.fraction)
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
