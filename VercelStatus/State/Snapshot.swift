import AppKit
import SwiftUI

/// Debug aid: `VercelStatus --snapshot <dir>` renders the menu, menu bar label, and settings with sample
/// data into PNG files and exits. Lets the UI be checked without screen-recording permission.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--snapshot"), index + 1 < args.count else { return }
        let directory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // Sample selections must not leak into the real app settings: use a scratch defaults suite.
        let suite = "com.jeremyfields.VercelStatus.snapshot"
        let scratch = UserDefaults(suiteName: suite)!
        scratch.removePersistentDomain(forName: suite)
        defer { scratch.removePersistentDomain(forName: suite) }

        let model = AppModel(startPolling: false, defaults: scratch)
        model.loadSampleData()

        render(MenuView().environment(model).environment(Updater(enabled: false)), name: "menu", width: 380, directory: directory)
        render(MenuBarLabel(model: model).padding(4), name: "menubar-label", width: nil, directory: directory)
        render(SettingsView().environment(model).environment(Updater(enabled: false)), name: "settings", width: 460, directory: directory)

        if let card = UsageCardExporter.makeView(from: model), let image = UsageCardExporter.render(card),
           let png = UsageCardExporter.pngData(image) {
            try? png.write(to: directory.appendingPathComponent("usage-card.png"))
            print("usage-card: \(Int(image.size.width))x\(Int(image.size.height)) pt")
        }

        render(PaceStatesPreview().padding(16), name: "pace-states", width: 380, directory: directory)

        // The whole menu without the sample's refresh errors, for the website.
        model.usageError = nil
        model.lastError = nil
        MenuView.maxContentHeight = 4000
        render(MenuView().environment(model).environment(Updater(enabled: false)), name: "menu-full", width: 380, directory: directory)
        MenuView.maxContentHeight = 480

        let empty = AppModel(startPolling: false, defaults: scratch)
        render(MenuView().environment(empty).environment(Updater(enabled: false)), name: "menu-no-token", width: 380, directory: directory)

        scratch.removePersistentDomain(forName: suite)
        exit(0)
    }

    private static func render<V: View>(_ view: V, name: String, width: CGFloat?, directory: URL) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.sizingOptions = [.intrinsicContentSize]
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: width ?? 10, height: 10),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()

        // Let state-driven layout (measured scroll content) settle.
        for _ in 0..<3 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
            var size = host.fittingSize
            if let width { size.width = width }
            window.setContentSize(size)
            host.frame = NSRect(origin: .zero, size: size)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))

        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: directory.appendingPathComponent("\(name).png"))
        }
        print("\(name): \(Int(host.bounds.width))x\(Int(host.bounds.height))")
        window.orderOut(nil)
    }
}

/// Every pace outcome on one sheet, for checking wording and contrast.
private struct PaceStatesPreview: View {
    private func pace(spent: Double, days: [Double]) -> UsagePace {
        var daily = DailyUsage()
        for (index, value) in days.enumerated() { daily.byService["Sample", default: [:]][index] = value }
        let start = Date().addingTimeInterval(-Double(days.count + 1) * 86_400)
        return UsagePace(daily: daily, spent: spent, credit: 20, periodStart: start,
                         periodEnd: start.addingTimeInterval(30 * 86_400), previous: nil)!
    }

    var body: some View {
        let cases: [(String, UsagePace)] = [
            ("within", pace(spent: 2.0, days: [0.5, 0.5, 0.5, 0.5])),
            ("close", pace(spent: 2.5, days: [0.65, 0.6, 0.6, 0.65])),
            ("may exceed", pace(spent: 2.77, days: [0.97, 0.66, 0.52, 0.61])),
            ("will exceed", pace(spent: 4.0, days: [1, 1, 1, 1])),
            ("used up", pace(spent: 21, days: Array(repeating: 21.0 / 20, count: 20))),
        ]
        VStack(alignment: .leading, spacing: 14) {
            ForEach(cases, id: \.0) { item in
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(item.0)
                    PaceLine(pace: item.1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardPanel(cornerRadius: 16, padding: 16)
        .background(CardBackground(accent: .green))
        .environment(\.colorScheme, .dark)
        .foregroundStyle(CardTheme.primary)
    }
}
