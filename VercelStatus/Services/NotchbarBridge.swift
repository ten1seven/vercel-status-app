import Foundation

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
        var ttl: TimeInterval
    }

    /// Notchbar's folder, or nil when Notchbar isn't installed. We never create it: without Notchbar this
    /// app should leave nothing behind. Checked on every publish, so installing Notchbar later just works.
    private static var folder: URL? {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notchbar/items", isDirectory: true)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue ? url : nil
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
        let payload = Payload(bundleId: Bundle.main.bundleIdentifier, text: text,
                              detail: detail.isEmpty ? nil : detail.joined(separator: " · "), ttl: ttl)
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

    /// On quit, so Notchbar falls back to reading the menu bar item straight away.
    static func remove() {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName))
    }
}
