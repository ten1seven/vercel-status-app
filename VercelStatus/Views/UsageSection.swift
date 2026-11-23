import SwiftUI

struct UsageSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    private var hero: UsageMetric? {
        model.usageMetrics.first { $0.id == "credit" } ?? model.usageMetrics.first
    }

    private var spend: UsageMetric? {
        let metric = model.usageMetrics.first { $0.id == "spend" }
        return metric?.id == hero?.id ? nil : metric
    }

    private var showsTraffic: Bool {
        model.traffic != nil || model.trafficError != nil
            || (!model.trafficUnavailable && model.isRefreshing && model.selectedProject != nil)
    }

    private var accent: Color { CardTheme.accent(for: hero?.rawFraction ?? 0) }

    private func caption(for metric: UsageMetric) -> String {
        metric.id == "credit" ? "of included credit used" : "of spend limit used"
    }

    private var servicesTitle: String {
        if model.isHobbyPlan { return "Included allotments" }
        return hero?.id == "credit" ? "Top services · share of credit" : "Top services"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                CardLabel(model.usage.map {
                    "Usage · \(Formatting.shortDate($0.periodStart)) – \(Formatting.shortDate($0.periodEnd.addingTimeInterval(-1)))"
                } ?? "Usage")
                Spacer()
                if model.usage != nil {
                    Menu {
                        Button("Save Image…") { UsageCardExporter.save(from: model) }
                        Button("Copy Image") { _ = UsageCardExporter.copy(from: model) }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(CardTheme.secondary)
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
                    .font(.system(size: 11))
                    .foregroundStyle(CardTheme.secondary)
                    .help(error)
                }

                if let hero {
                    HeroGauge(metric: hero, caption: caption(for: hero), accent: accent,
                              pace: hero.id == "credit" ? model.pace : nil)
                }

                HStack(spacing: 10) {
                    if let spend {
                        StatTile(title: "On-demand", value: spend.usedLabel,
                                 detail: "of \(Formatting.currency(spend.limit ?? 0)) limit",
                                 bar: (spend.fraction, CardTheme.accent(for: spend.rawFraction)))
                    } else {
                        StatTile(title: "On-demand", value: Formatting.currency(model.onDemandCharges),
                                 detail: model.onDemandCharges > 0 ? "beyond credit" : "within credit")
                    }
                    StatTile(title: "Metered", value: Formatting.currency(usage.usageValue),
                             detail: "\(usage.rows.count) service\(usage.rows.count == 1 ? "" : "s")")
                    StatTile(title: "Days left", value: daysLeft(until: usage.periodEnd),
                             detail: "resets \(Formatting.shortDate(usage.periodEnd))")
                }
                .fixedSize(horizontal: false, vertical: true)

                if usage.daily.billedDays > 0 {
                    let budget = model.pace.map { $0.credit / $0.cycleDays }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            CardLabel("Daily spend")
                            Spacer()
                            if let budget {
                                HStack(spacing: 4) {
                                    Canvas { context, size in
                                        var line = Path()
                                        line.move(to: CGPoint(x: 0, y: size.height / 2))
                                        line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                                        context.stroke(line, with: .color(.white.opacity(0.55)),
                                                       style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                    }
                                    .frame(width: 14, height: 6)
                                    Text("\(Formatting.currency(budget))/day stays within credit")
                                }
                                .font(.system(size: 10))
                                .foregroundStyle(CardTheme.tertiary)
                            }
                        }
                        DailySpendChart(daily: usage.daily, periodStart: usage.periodStart, periodEnd: usage.periodEnd,
                                        budgetPerDay: budget, accent: accent)
                            .cardPanel(cornerRadius: 14, padding: 12)
                    }
                    .help("Metered spend per billed day. Billing posts about a day late, so today's bar appears tomorrow.")
                }

                let movers = model.movers
                if !movers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        CardLabel("Movers · daily rate vs end of last cycle")
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(movers.enumerated()), id: \.element.id) { index, mover in
                                if index > 0 { CardHairline().padding(.vertical, 9) }
                                MoverRow(mover: mover)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardPanel(cornerRadius: 14, padding: 12)
                    }
                }

                // Traffic sits with usage: it explains the request-driven lines in Top services below.
                if showsTraffic {
                    TrafficSection()
                }

                let services = model.serviceMetrics
                if services.isEmpty {
                    Text(model.usageNote ?? "No metered usage yet this period.")
                        .font(.system(size: 11))
                        .foregroundStyle(CardTheme.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        CardLabel(servicesTitle)
                        ForEach(services.prefix(8)) { metric in
                            ServiceRow(metric: metric, color: model.isHobbyPlan ? nil : accent.opacity(0.9))
                        }
                    }
                }

                HStack(spacing: 4) {
                    if usage.subscriptionFees > 0 {
                        Text("Plan & seats \(Formatting.currency(usage.subscriptionFees)) billed separately")
                            .help("Amortized subscription fees so far this cycle. Not counted against the credit.")
                    }
                    if let cycle = model.billingCycle, cycle.source == "calendar month" {
                        Text("· cycle not detected")
                            .help("Set the billing cycle start day in Settings to match Vercel.")
                    }
                    Spacer()
                    if let team = model.selectedTeam {
                        Button("Details") { openURL(URL(string: "https://vercel.com/\(team.slug)/~/usage")!) }
                            .buttonStyle(.plain)
                            .foregroundStyle(CardTheme.secondary)
                            .underline()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(CardTheme.tertiary)
            } else {
                Text(model.usageNote ?? (model.isRefreshing ? "Loading usage…" : "Usage unavailable."))
                    .font(.system(size: 13))
                    .foregroundStyle(CardTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func daysLeft(until date: Date) -> String {
        Formatting.countdown(to: date, style: .days)
            .replacingOccurrences(of: " days", with: "")
            .replacingOccurrences(of: " day", with: "")
    }
}
