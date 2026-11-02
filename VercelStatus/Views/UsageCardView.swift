import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// A self-contained, always-dark card summarizing the billing cycle, designed to be exported as a PNG.
struct UsageCardView: View {
    let scopeName: String
    let plan: String?
    let usage: UsageSummary
    let credit: UsageMetric?
    let onDemand: Double
    let generatedAt: Date

    static let width: CGFloat = 720

    private var cycleLabel: String {
        "\(Formatting.shortDate(usage.periodStart)) – \(Formatting.shortDate(usage.periodEnd.addingTimeInterval(-1)))"
    }

    private var topServices: [UsageRow] { Array(usage.rows.filter { $0.usageValue > 0.004 }.prefix(6)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 36)
                .padding(.top, 34)
                .padding(.bottom, 26)

            if let credit {
                creditBlock(credit)
                    .padding(.horizontal, 36)
                    .padding(.bottom, 26)
            }

            HStack(spacing: 14) {
                statTile(title: "On-demand charges", value: Formatting.currency(onDemand),
                         detail: onDemand > 0 ? "beyond included credit" : "within included credit")
                statTile(title: "Metered usage", value: Formatting.currency(usage.usageValue),
                         detail: "\(usage.rows.count) services")
                statTile(title: "Days remaining", value: Formatting.countdown(to: usage.periodEnd, from: generatedAt, style: .days)
                            .replacingOccurrences(of: " days", with: "").replacingOccurrences(of: " day", with: ""),
                         detail: "resets \(Formatting.shortDate(usage.periodEnd))")
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 26)

            if !topServices.isEmpty {
                services
                    .padding(.horizontal, 36)
                    .padding(.bottom, 26)
            }

            footer
                .padding(.horizontal, 36)
                .padding(.bottom, 26)
        }
        .frame(width: Self.width)
        .background(
            ZStack {
                LinearGradient(colors: [Color(red: 0.07, green: 0.07, blue: 0.08), Color(red: 0.02, green: 0.02, blue: 0.03)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [accent.opacity(0.22), .clear], center: .topTrailing, startRadius: 0, endRadius: 520)
            }
        )
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    private var accent: Color { GaugeStyle.color(for: credit?.rawFraction ?? 0) }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Triangle()
                .fill(.white)
                .frame(width: 26, height: 23)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(scopeName)
                        .font(.system(size: 24, weight: .semibold))
                    if let plan {
                        Text(plan.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.white.opacity(0.12), in: Capsule())
                    }
                }
                Text("Vercel usage · \(cycleLabel)")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
        }
    }

    private func creditBlock(_ metric: UsageMetric) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(Formatting.percent(metric.rawFraction))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("of included credit used")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text("\(metric.usedLabel) \(metric.limitLabel ?? "")")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.55))
                        .monospacedDigit()
                }
                Spacer()
            }
            CardBar(fraction: metric.fraction, color: accent, height: 14)
        }
        .padding(24)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.08)))
    }

    private func statTile(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.08)))
    }

    /// Same denominator as the dropdown: each service as a share of the included credit, so the bars
    /// read consistently between the app and the image. Without a credit, share of total usage.
    private var serviceDenominator: Double {
        if let limit = credit?.limit, limit > 0 { return limit }
        return max(usage.usageValue, 0.01)
    }

    private var services: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(credit != nil ? "TOP SERVICES · SHARE OF CREDIT" : "TOP SERVICES · SHARE OF USAGE")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.5))
            ForEach(topServices) { row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.serviceName)
                            .font(.system(size: 14, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        if let quantity = row.quantity {
                            Text(Formatting.quantity(quantity, unit: row.unit))
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.5))
                                .monospacedDigit()
                        }
                        Text(Formatting.currency(row.usageValue))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .frame(minWidth: 60, alignment: .trailing)
                    }
                    CardBar(fraction: row.usageValue / serviceDenominator, color: accent.opacity(0.9), height: 6)
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if usage.subscriptionFees > 0 {
                Text("Plan & seats \(Formatting.currency(usage.subscriptionFees)) billed separately")
            }
            Spacer()
            Text("Generated \(generatedAt.formatted(date: .abbreviated, time: .shortened)) · Vercel Status")
        }
        .font(.system(size: 11))
        .foregroundStyle(.white.opacity(0.4))
    }
}

/// Fixed-geometry bar for ImageRenderer (no GeometryReader).
struct CardBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
            context.fill(track, with: .color(.white.opacity(0.1)))
            let clamped = max(0, min(1, fraction))
            let width = clamped > 0 ? max(size.height, size.width * clamped) : 0
            if width > 0 {
                let fill = Path(roundedRect: CGRect(x: 0, y: 0, width: width, height: size.height), cornerRadius: size.height / 2)
                context.fill(fill, with: .color(color))
            }
        }
        .frame(height: height)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Export

@MainActor
enum UsageCardExporter {
    static func makeView(from model: AppModel) -> UsageCardView? {
        guard let usage = model.usage else { return nil }
        return UsageCardView(
            scopeName: model.scopeDisplayName,
            plan: model.planName,
            usage: usage,
            credit: model.usageMetrics.first { $0.id == "credit" },
            onDemand: model.onDemandCharges,
            generatedAt: Date())
    }

    static func render(_ view: UsageCardView, scale: CGFloat = 2) -> NSImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.nsImage
    }

    static func pngData(_ image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    static func suggestedFileName(scopeName: String, date: Date = Date()) -> String {
        let slug = scopeName.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let day = date.formatted(.iso8601.year().month().day())
        return "vercel-usage-\(slug.isEmpty ? "team" : slug)-\(day).png"
    }

    /// Shows a save panel defaulting to Downloads and writes the PNG. Returns the saved URL.
    @discardableResult
    static func save(from model: AppModel) -> URL? {
        guard let view = makeView(from: model), let image = render(view), let data = pngData(image) else { return nil }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = suggestedFileName(scopeName: model.scopeDisplayName)
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.title = "Save Usage Image"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try data.write(to: url)
            return url
        } catch {
            NSSound.beep()
            return nil
        }
    }

    static func copy(from model: AppModel) -> Bool {
        guard let view = makeView(from: model), let image = render(view) else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([image])
    }
}
