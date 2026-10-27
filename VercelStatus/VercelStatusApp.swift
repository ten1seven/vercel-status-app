import SwiftUI

@main
struct VercelStatusApp: App {
    @State private var model = AppModel()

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
        HStack(spacing: 5) {
            Image(systemName: model.menuBarSymbol)
            if let metric = model.primaryMetric {
                Image(nsImage: GaugeStyle.menuBarImage(fraction: metric.fraction))
                if model.showPercentInMenuBar {
                    Text(Formatting.percent(metric.rawFraction))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
            }
        }
    }
}
