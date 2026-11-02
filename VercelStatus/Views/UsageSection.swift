import SwiftUI

struct UsageSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                SectionHeader(title: "Usage", trailing: model.usage.map {
                    "\(Formatting.shortDate($0.periodStart)) – \(Formatting.shortDate($0.periodEnd.addingTimeInterval(-1))) · \(Formatting.countdown(to: $0.periodEnd, style: .days)) left"
                })
                if model.usage != nil {
                    Menu {
                        Button("Save Image…") { UsageCardExporter.save(from: model) }
                        Button("Copy Image") { _ = UsageCardExporter.copy(from: model) }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Share a PNG of this billing cycle")
                }
            }

            if let usage = model.usage {
                if let error = model.usageError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Couldn't refresh usage. Showing data from \(Formatting.relativeString(usage.fetchedAt)).")
                            .lineLimit(2)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(error)
                }
                ForEach(model.usageMetrics) { metric in
                    PrimaryGauge(metric: metric)
                }

                HStack {
                    Label("On-demand \(Formatting.currency(model.onDemandCharges))", systemImage: "creditcard")
                    if usage.subscriptionFees > 0 {
                        Text("· plan & seats \(Formatting.currency(usage.subscriptionFees))")
                            .help("Amortized subscription fees so far this cycle. Not counted against the credit.")
                    }
                    if let cycle = model.billingCycle, cycle.source == "calendar month" {
                        Text("· cycle not detected")
                            .help("Set the billing cycle start day in Settings to match Vercel.")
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
