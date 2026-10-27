import SwiftUI

struct UsageSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Usage", trailing: model.usage.map {
                "\(Formatting.shortDate($0.periodStart)) – \(Formatting.shortDate($0.periodEnd.addingTimeInterval(-1)))"
            })

            if let usage = model.usage {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Formatting.currency(usage.totalBilled))
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                        Text("billed this period")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Formatting.currency(usage.usageCost))
                            .font(.callout.weight(.medium))
                            .monospacedDigit()
                        Text("metered usage")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                if usage.rows.isEmpty {
                    Text(model.usageNote ?? "No metered usage yet this period.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 3) {
                        ForEach(usage.rows.prefix(8)) { row in
                            HStack {
                                Text(row.serviceName)
                                    .font(.callout)
                                    .lineLimit(1)
                                Spacer()
                                if let quantity = row.quantity {
                                    Text(Formatting.quantity(quantity, unit: row.unit))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                Text(Formatting.currency(row.cost))
                                    .font(.callout)
                                    .monospacedDigit()
                                    .frame(minWidth: 56, alignment: .trailing)
                            }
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
