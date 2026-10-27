import SwiftUI

struct UsageSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Usage", trailing: model.usage.map {
                "\(Formatting.shortDate($0.periodStart)) – \(Formatting.shortDate($0.periodEnd.addingTimeInterval(-1)))"
            })

            if let usage = model.usage {
                ForEach(model.usageMetrics) { metric in
                    PrimaryGauge(metric: metric)
                }

                HStack {
                    Label("Amount due \(Formatting.currency(usage.amountDue))", systemImage: "creditcard")
                    if usage.creditsApplied > 0 {
                        Text("· \(Formatting.currency(usage.creditsApplied)) credit applied")
                    }
                    Spacer()
                    if let team = model.selectedTeam {
                        Button("Details") { openURL(URL(string: "https://vercel.com/\(team.slug)/~/usage")!) }
                            .buttonStyle(.link)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                let services = model.serviceMetrics
                if services.isEmpty {
                    Text(model.usageNote ?? "No metered usage yet this period.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.isHobbyPlan ? "Included allotments" : "By service")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        ForEach(services.prefix(8)) { metric in
                            ServiceGauge(metric: metric)
                        }
                    }
                }
            } else {
                Text(model.usageNote ?? (model.isRefreshing ? "Loading usage…" : "Usage unavailable."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
