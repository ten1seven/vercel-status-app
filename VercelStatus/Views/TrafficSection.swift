import SwiftUI

/// Rolling 24h requests and 5xx errors for the selected project, from Vercel Observability.
/// Hidden entirely when Observability isn't available for the scope.
struct TrafficSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let traffic = model.traffic {
            content(traffic)
        } else if model.trafficError != nil || (!model.trafficUnavailable && model.isRefreshing && model.selectedProject != nil) {
            VStack(alignment: .leading, spacing: 12) {
                header
                Text(model.trafficError.map { "Traffic unavailable: \($0)" } ?? "Loading traffic…")
                    .font(.system(size: 12))
                    .foregroundStyle(CardTheme.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var header: some View {
        HStack {
            CardLabel("Traffic · last 24 hours")
            Spacer()
            if let project = model.selectedProject {
                Button {
                    let owner = model.selectedTeam?.slug ?? model.user?.username ?? ""
                    openURL(URL(string: "https://vercel.com/\(owner)/\(project.name)/observability")!)
                } label: {
                    Text(project.name)
                        .font(.system(size: 11))
                        .foregroundStyle(CardTheme.tertiary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help("Open Observability")
            }
        }
    }

    private func errorColor(_ traffic: TrafficSummary) -> Color {
        switch traffic.errorRate {
        case 0: return CardTheme.primary
        case ..<0.01: return .orange.opacity(0.9)
        default: return .red
        }
    }

    private func content(_ traffic: TrafficSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let error = model.trafficError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Couldn't refresh traffic. Showing data from \(Formatting.relativeString(traffic.fetchedAt)).")
                        .lineLimit(2)
                }
                .font(.system(size: 11))
                .foregroundStyle(CardTheme.secondary)
                .help(error)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 0) {
                    stat("Requests", Formatting.count(traffic.total), color: CardTheme.primary)
                    stat("5xx errors", Formatting.count(traffic.serverErrors), color: errorColor(traffic))
                    stat("Error rate", Formatting.rate(traffic.errorRate), color: errorColor(traffic))
                }
                TrafficChart(buckets: traffic.buckets)
                    .frame(height: 64)
                HStack {
                    Text("24h ago")
                    Spacer()
                    Text("4xx \(Formatting.count(traffic.clientErrors))")
                        .help("Client errors such as 404s. Not counted in the error rate.")
                    Spacer()
                    Text("now")
                }
                .font(.system(size: 10))
                .foregroundStyle(CardTheme.tertiary)
            }
            .cardPanel(cornerRadius: 16, padding: 14)
        }
    }

    private func stat(_ title: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CardLabel(title, size: 9)
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Two-track hourly chart: request volume on top, 5xx errors on their own scale beneath, so a
/// handful of errors stays visible next to thousands of requests.
struct TrafficChart: View {
    let buckets: [TrafficBucket]

    var body: some View {
        Canvas { context, size in
            guard !buckets.isEmpty else { return }
            let gap: CGFloat = 2
            let barWidth = max(1, (size.width - gap * CGFloat(buckets.count - 1)) / CGFloat(buckets.count))
            let errorTrack: CGFloat = 14
            let spacing: CGFloat = 4
            let volumeTrack = size.height - errorTrack - spacing
            let maxTotal = max(buckets.map(\.total).max() ?? 0, 1)
            let maxErrors = buckets.map(\.serverErrors).max() ?? 0

            for (index, bucket) in buckets.enumerated() {
                let x = CGFloat(index) * (barWidth + gap)
                let isCurrent = index == buckets.count - 1   // partial hour

                let height = bucket.total > 0 ? max(2, volumeTrack * CGFloat(bucket.total / maxTotal)) : 0
                if height > 0 {
                    let rect = CGRect(x: x, y: volumeTrack - height, width: barWidth, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: min(2, barWidth / 2)),
                                 with: .color(.white.opacity(isCurrent ? 0.2 : 0.38)))
                }

                let errorY = volumeTrack + spacing
                let track = CGRect(x: x, y: errorY + errorTrack - 2, width: barWidth, height: 2)
                context.fill(Path(roundedRect: track, cornerRadius: 1), with: .color(.white.opacity(0.08)))
                if bucket.serverErrors > 0, maxErrors > 0 {
                    let errorHeight = max(3, errorTrack * CGFloat(bucket.serverErrors / maxErrors))
                    let rect = CGRect(x: x, y: errorY + errorTrack - errorHeight, width: barWidth, height: errorHeight)
                    context.fill(Path(roundedRect: rect, cornerRadius: min(2, barWidth / 2)), with: .color(.red.opacity(0.85)))
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Hourly requests and 5xx errors for the last 24 hours")
    }
}
