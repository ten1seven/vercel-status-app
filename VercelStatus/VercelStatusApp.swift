import SwiftUI

@main
struct VercelStatusApp: App {
    @State private var model: AppModel
    @State private var updater: Updater

    init() {
        Diagnostics.runIfRequested()
        Snapshot.runIfRequested()
        _model = State(initialValue: AppModel())
        _updater = State(initialValue: Updater())
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NotchbarBridge.remove() }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environment(model)
                .environment(updater)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .environment(updater)
        }
    }
}

struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        // The menu bar label only reliably renders a single Image plus Text, so the glyph and gauge
        // are composited into one template image.
        HStack(spacing: 5) {
            if let metric = model.primaryMetric, model.menuBarSymbol == "triangle.fill" {
                Image(nsImage: GaugeStyle.menuBarImage(fraction: metric.fraction))
                if model.showPercentInMenuBar {
                    Text(Formatting.percent(metric.rawFraction))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
            } else {
                Image(systemName: model.menuBarSymbol)
                if let metric = model.primaryMetric, model.showPercentInMenuBar {
                    Text(Formatting.percent(metric.rawFraction))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
            }
        }
    }
}
