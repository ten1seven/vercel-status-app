import SwiftUI

@main
struct VercelStatusApp: App {
    @State private var model = AppModel()

    init() {
        Diagnostics.runIfRequested()
        Snapshot.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environment(model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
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
