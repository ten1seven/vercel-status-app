import AppKit

/// Publishes the menu bar gauge's readout to Notchbar, a separate app that shows menu bar items hidden
/// behind the notch. Notchbar reads one small JSON file per app from a folder it creates itself.
@MainActor
enum NotchbarBridge {
    private static let fileName = "vercel-status.json"

    private static var lastWritten: Data?
    private static var lastWriteDate = Date.distantPast

    private struct Payload: Encodable {
        var bundleId: String?
        var title = "Vercel Status"
        var text: String
        var detail: String?
        /// Opened when the Notchbar row is clicked; handled by `MenuBarLabel`.
        var action = "vercelstatus://open"
        var ttl: TimeInterval
        /// An SF Symbol Notchbar draws in place of the app icon.
        var symbol: String?
        /// 0...1, drawn as a bar on the Notchbar card.
        var progress: Double?
        /// The bar's colour, as a system colour name.
        var tint: String?
        /// Asks for the spot beside the notch while Notchbar's panel is closed, and says what it
        /// should read there. Absent when nothing is under way.
        var live: Live?

        struct Live: Encodable {
            /// A short text, or empty for the glyph alone.
            var text: String?
            /// Unix seconds; Notchbar shows the time elapsed since, counting it itself.
            var startedAt: Double?
        }
        /// Something worth interrupting for. Notchbar opens by itself to show each `id` once.
        var alert: Alert?

        struct Alert: Encodable {
            var id: String
            var text: String
            var detail: String?
            var actions: [Button] = [.init(title: "Got it")]

            struct Button: Encodable {
                var title: String
                /// Absent on a button that only closes the moment.
                var url: String?
            }
        }
        /// What's going on, for Ohm, Notchbar's desktop pet. Not shown in the notch.
        var activity: [Activity]?

        struct Activity: Encodable {
            /// Stays the same from `working` to how it ended, and is the alert's when there's one about it.
            var id: String
            /// working, succeeded or failed.
            var state: String
            var kind = "deploy"
            var title: String?
            var url: String?
        }
    }

    private static var lastAlert: Payload.Alert?
    private static var lastLevel: (key: String, fraction: Double)?

    /// Raises an alert the first time a gauge is seen at or past 90% or 100%, having been seen below
    /// it. Nothing is raised on the first reading, or when the gauge switches to another limit.
    private static func noteLevel(_ fraction: Double, of key: String, detail: String?) {
        defer { lastLevel = (key, fraction) }
        guard let last = lastLevel, last.key == key,
              let crossed = [1.0, 0.9].first(where: { last.fraction < $0 && fraction >= $0 }) else { return }
        lastAlert = .init(id: "\(key)-\(Int(crossed * 100))-\(Int(Date().timeIntervalSince1970))",
                          text: crossed >= 1 ? "\(key) limit reached" : "\(key) at 90%", detail: detail)
    }
    private static var lastProduction: (id: String, failed: Bool)?

    /// The gauges' own thresholds, as a colour name Notchbar understands.
    private static func tint(for fraction: Double) -> String {
        fraction < 0.6 ? "green" : fraction < 0.9 ? "orange" : "red"
    }

    /// Whether Notchbar is still installed. Its folder outlives it, so the folder alone would keep
    /// this app writing files for nobody after Notchbar has been removed.
    private static var notchbarInstalled: Bool {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.jeremyfields.Notchbar") else { return false }
        return !app.path.contains("/.Trash/")
    }

    /// Notchbar's folder, or nil when Notchbar isn't installed. We never create it: without Notchbar this
    /// app should leave nothing behind. Checked on every publish, so installing Notchbar later just works.
    private static var folder: URL? {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notchbar/items", isDirectory: true)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue && notchbarInstalled ? url : nil
    }

    /// Called after every poll. Writes when the data changed, and often enough otherwise to stay inside the ttl.
    static func publish(_ model: AppModel) {
        guard let folder else { return }
        let metric = model.primaryMetric
        let status = model.platformStatus?.status
        // The menu bar shows the gauge's percentage; before any usage is known, fall back to the platform status.
        guard let text = metric.map({ Formatting.percent($0.rawFraction) }) ?? status?.description else { return }

        var detail: [String] = []
        if metric != nil, let status, status.indicator != "none" { detail.append(status.description) }
        if let metric {
            detail.append([metric.title, metric.usedLabel, metric.limitLabel].compactMap { $0 }.joined(separator: " "))
        }
        if let deployment = model.recentDeployments.first(where: { $0.readyState.isInProgress }) ?? model.latestProduction {
            detail.append("\(model.selectedProject?.name ?? deployment.name) \(deployment.readyState.title) \(Formatting.relativeString(deployment.createdDate))")
        }
        if let reset = metric?.resetDate {
            detail.append("resets in \(Formatting.countdown(to: reset, style: .days))")
        }

        // Notchbar ignores the file this long after its last write, so a crash doesn't leave old data on
        // show. Three polls' worth, since the poll interval is a setting.
        let ttl = max(300, TimeInterval(model.refreshInterval) * 3)
        var payload = Payload(bundleId: Bundle.main.bundleIdentifier, text: text,
                              detail: detail.isEmpty ? nil : detail.joined(separator: " · "), ttl: ttl)
        payload.symbol = model.menuBarSymbol
        if let fraction = metric?.rawFraction {
            payload.progress = min(max(fraction, 0), 1)
            payload.tint = tint(for: fraction)
        }
        if let metric {
            noteLevel(metric.rawFraction, of: metric.title,
                      detail: [metric.usedLabel, metric.limitLabel].compactMap { $0 }.joined(separator: " "))
        }
        // A production deployment that has just failed.
        if let production = model.latestProduction {
            let failed = production.readyState == .error
            if failed, let last = lastProduction, last.id != production.id || !last.failed {
                lastAlert = .init(id: "deploy-\(production.id)", text: "Production deploy failed",
                                  detail: model.selectedProject?.name ?? production.name,
                                  actions: [.init(title: "Open", url: "vercelstatus://open")])
            }
            lastProduction = (production.id, failed)
        }
        // A deployment under way: the time since it was created, beside the notch.
        if let building = model.recentDeployments.first(where: { $0.readyState.isInProgress }) {
            payload.live = .init(startedAt: building.createdDate.timeIntervalSince1970.rounded())
        }
        payload.alert = lastAlert
        payload.activity = activity(for: model)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        guard data != lastWritten || lastWriteDate < Date().addingTimeInterval(-ttl / 3) else { return }
        do {
            try data.write(to: folder.appendingPathComponent(fileName), options: .atomic)
            lastWritten = data
            lastWriteDate = Date()
        } catch {
            NSLog("Vercel Status: couldn't publish to Notchbar: \(error.localizedDescription)")
        }
    }

    /// Deployments seen under way, so old ones that ended before then aren't announced.
    private static var startedDeployments: Set<String> = []
    /// One this new is announced even if it ended between two polls.
    private static let recent: TimeInterval = 10 * 60

    /// Deployments under way and how they ended, previews included. Notchbar acts out each ending once per id.
    private static func activity(for model: AppModel) -> [Payload.Activity]? {
        var list: [Payload.Activity] = []
        for deployment in model.recentDeployments {
            let state: String
            switch deployment.readyState {
            case .building, .initializing, .queued:
                startedDeployments.insert(deployment.id)
                state = "working"
            case .ready: state = "succeeded"
            case .error: state = "failed"
            case .blocked, .canceled, .deleted, .unknown: continue
            }
            guard startedDeployments.contains(deployment.id) || Date().timeIntervalSince(deployment.createdDate) < recent else { continue }
            list.append(.init(id: "deploy-\(deployment.id)", state: state,
                              title: "\(deployment.name) · \(deployment.target == "production" ? "Production" : "Preview")",
                              url: deployment.inspectorUrl))
        }
        startedDeployments.formIntersection(model.recentDeployments.map(\.id))
        return list.isEmpty ? nil : Array(list.prefix(50))
    }

    /// On quit, so Notchbar falls back to reading the menu bar item straight away.
    static func remove() {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName))
    }
}
