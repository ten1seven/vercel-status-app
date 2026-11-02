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

        render(MenuView().environment(model), name: "menu", width: 380, directory: directory)
        render(MenuBarLabel(model: model).padding(4), name: "menubar-label", width: nil, directory: directory)
        render(SettingsView().environment(model), name: "settings", width: 460, directory: directory)

        if let card = UsageCardExporter.makeView(from: model), let image = UsageCardExporter.render(card),
           let png = UsageCardExporter.pngData(image) {
            try? png.write(to: directory.appendingPathComponent("usage-card.png"))
            print("usage-card: \(Int(image.size.width))x\(Int(image.size.height)) pt")
        }

        let empty = AppModel(startPolling: false, defaults: scratch)
        render(MenuView().environment(empty), name: "menu-no-token", width: 380, directory: directory)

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
