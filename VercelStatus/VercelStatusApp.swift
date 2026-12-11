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

        // The scene modifiers that make this a dropdown stand-in need macOS 15, as does Notchbar itself.
        if #available(macOS 15, *) {
            Window("Vercel Status", id: MenuPopup.windowID) {
                MenuPopup()
                    .environment(model)
                    .environment(updater)
            }
            .windowStyle(.plain)
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            // Top centre of the display, just under the menu bar: where the dropdown would hang beside a notch.
            .defaultWindowPlacement { content, context in
                let size = content.sizeThatFits(.unspecified)
                let visible = context.defaultDisplay.visibleRect
                return WindowPlacement(CGPoint(x: visible.midX - size.width / 2, y: visible.minY + 6))
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .environment(updater)
        }
    }
}

struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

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
        // vercelstatus://open, which Notchbar opens when its row is clicked. See MenuPopup.
        .onOpenURL { _ in
            guard #available(macOS 15, *) else { return }
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: MenuPopup.windowID)
        }
    }
}
