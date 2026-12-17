import Foundation

// MARK: - User

struct UserResponse: Decodable {
    let user: VercelUser
}

struct VercelUser: Decodable {
    let id: String
    let username: String
    let name: String?
    let email: String
    let defaultTeamId: String?
    let limited: Bool?
    let softBlock: SoftBlock?

    struct SoftBlock: Decodable {
        let blockedAt: Double
        let reason: String
        let blockedDueToOverageType: String?
    }

    var displayName: String { name?.isEmpty == false ? name! : username }
}

// MARK: - Teams

struct TeamsResponse: Decodable {
    let teams: [Team]
}

struct Team: Decodable, Identifiable, Hashable {
    let id: String
    let slug: String
    let name: String?
    let billing: Billing?

    struct Billing: Decodable, Hashable {
        let plan: String?
        /// Not in the public schema, but present on some responses: the current subscription period.
        let period: Period?

        struct Period: Decodable, Hashable {
            let start: Double?
            let end: Double?
        }
    }

    var displayName: String { name?.isEmpty == false ? name! : slug }
    var plan: String? { billing?.plan }
}

// MARK: - Projects

struct ProjectsResponse: Decodable {
    let projects: [Project]

    private enum CodingKeys: String, CodingKey { case projects }

    init(from decoder: Decoder) throws {
        // v10/projects returns either a bare array or { projects, pagination }.
        if let single = try? decoder.singleValueContainer(),
           let array = try? single.decode([Project].self) {
            projects = array
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        projects = try container.decode([Project].self, forKey: .projects)
    }
}

struct Project: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let framework: String?
    let updatedAt: Double?
    let link: Link?

    struct Link: Decodable, Hashable {
        let type: String?
        let org: String?
        let repo: String?
        let productionBranch: String?
    }

    var repoDescription: String? {
        guard let link, let repo = link.repo else { return nil }
        if let org = link.org { return "\(org)/\(repo)" }
        return repo
    }
}

// MARK: - Deployments

struct DeploymentsResponse: Decodable {
    let deployments: [Deployment]
}

enum DeploymentState: String, Decodable {
    case blocked = "BLOCKED"
    case building = "BUILDING"
    case canceled = "CANCELED"
    case deleted = "DELETED"
    case error = "ERROR"
    case initializing = "INITIALIZING"
    case queued = "QUEUED"
    case ready = "READY"
    case unknown

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = DeploymentState(rawValue: raw) ?? .unknown
    }

    var isInProgress: Bool {
        switch self {
        case .building, .initializing, .queued: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .blocked: return "Blocked"
        case .building: return "Building"
        case .canceled: return "Canceled"
        case .deleted: return "Deleted"
        case .error: return "Error"
        case .initializing: return "Initializing"
        case .queued: return "Queued"
        case .ready: return "Ready"
        case .unknown: return "Unknown"
        }
    }
}

struct Deployment: Decodable, Identifiable, Hashable {
    let uid: String
    let name: String
    let url: String?
    let readyState: DeploymentState
    let readySubstate: String?
    let created: Double
    let ready: Double?
    let buildingAt: Double?
    let target: String?
    let inspectorUrl: String?
    let errorCode: String?
    let errorMessage: String?
    let source: String?
    let meta: [String: String]
    let creator: Creator?

    struct Creator: Decodable, Hashable {
        let uid: String
        let username: String?
        let email: String?
    }

    var id: String { uid }

    private enum CodingKeys: String, CodingKey {
        case uid, name, url, readyState, readySubstate, created, ready, buildingAt, target
        case inspectorUrl, errorCode, errorMessage, source, meta, creator
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uid = try c.decode(String.self, forKey: .uid)
        name = try c.decode(String.self, forKey: .name)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        readyState = try c.decode(DeploymentState.self, forKey: .readyState)
        readySubstate = try c.decodeIfPresent(String.self, forKey: .readySubstate)
        created = try c.decode(Double.self, forKey: .created)
        ready = try c.decodeIfPresent(Double.self, forKey: .ready)
        buildingAt = try c.decodeIfPresent(Double.self, forKey: .buildingAt)
        target = try c.decodeIfPresent(String.self, forKey: .target)
        inspectorUrl = try c.decodeIfPresent(String.self, forKey: .inspectorUrl)
        errorCode = try c.decodeIfPresent(String.self, forKey: .errorCode)
        errorMessage = try c.decodeIfPresent(String.self, forKey: .errorMessage)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        creator = try c.decodeIfPresent(Creator.self, forKey: .creator)
        // meta values are documented as git metadata; tolerate non-string values.
        meta = (try? c.decodeIfPresent([String: String].self, forKey: .meta)) ?? [:]
    }

    var createdDate: Date { Date(timeIntervalSince1970: created / 1000) }
    var readyDate: Date? { ready.map { Date(timeIntervalSince1970: $0 / 1000) } }
    var buildingDate: Date? { buildingAt.map { Date(timeIntervalSince1970: $0 / 1000) } }

    var isProduction: Bool { target == "production" }

    var commitMessage: String? {
        for key in ["githubCommitMessage", "gitlabCommitMessage", "bitbucketCommitMessage"] {
            if let value = meta[key], !value.isEmpty { return value.components(separatedBy: "\n").first }
        }
        return nil
    }

    var branch: String? {
        for key in ["githubCommitRef", "gitlabCommitRef", "bitbucketCommitRef"] {
            if let value = meta[key], !value.isEmpty { return value }
        }
        return nil
    }

    var shortSha: String? {
        for key in ["githubCommitSha", "gitlabCommitSha", "bitbucketCommitSha"] {
            if let value = meta[key], value.count >= 7 { return String(value.prefix(7)) }
        }
        return nil
    }

    var authorLogin: String? {
        for key in ["githubCommitAuthorLogin", "gitlabCommitAuthorLogin", "bitbucketCommitAuthorLogin", "githubCommitAuthorName"] {
            if let value = meta[key], !value.isEmpty { return value }
        }
        return creator?.username
    }

    /// Build duration, or elapsed time so far for in-progress deployments.
    var duration: TimeInterval? {
        let start = buildingDate ?? createdDate
        if let end = readyDate { return end.timeIntervalSince(start) }
        if readyState.isInProgress { return Date().timeIntervalSince(start) }
        return nil
    }

    var deploymentURL: URL? {
        guard let url, !url.isEmpty else { return nil }
        return URL(string: url.hasPrefix("http") ? url : "https://\(url)")
    }

    var inspectorURL: URL? { inspectorUrl.flatMap(URL.init(string:)) }
}

// MARK: - Billing (FOCUS charges)

struct FocusCharge: Decodable {
    let billedCost: Double
    let effectiveCost: Double?
    let chargeCategory: String
    let chargePeriodStart: String
    let chargePeriodEnd: String
    let consumedQuantity: Double?
    let consumedUnit: String?
    let pricingQuantity: Double?
    let pricingUnit: String?
    let serviceName: String
    let serviceCategory: String?
    let skuId: String?
    let tags: [String: String]?

    private enum CodingKeys: String, CodingKey {
        case billedCost = "BilledCost"
        case effectiveCost = "EffectiveCost"
        case chargeCategory = "ChargeCategory"
        case chargePeriodStart = "ChargePeriodStart"
        case chargePeriodEnd = "ChargePeriodEnd"
        case consumedQuantity = "ConsumedQuantity"
        case consumedUnit = "ConsumedUnit"
        case pricingQuantity = "PricingQuantity"
        case pricingUnit = "PricingUnit"
        case serviceName = "ServiceName"
        case serviceCategory = "ServiceCategory"
        case skuId = "SkuId"
        case tags = "Tags"
    }

    /// Value of the usage before credits: effective cost, falling back to billed cost.
    var usageValue: Double { max(effectiveCost ?? 0, billedCost) }

    /// Plan fees and seats are amortized daily as "Usage" rows under this category. They are not
    /// metered usage and the dashboard does not count them against the included credit.
    var isSubscriptionFee: Bool { serviceCategory == "Subscription Licenses" }
}

/// One row of `GET /v1/billing/contract-commitments` (FOCUS v1.3 JSONL).
struct ContractCommitment: Decodable {
    let category: String?
    let cost: Double?
    let type: String?
    let periodStart: String
    let periodEnd: String

    private enum CodingKeys: String, CodingKey {
        case category = "ContractCommitmentCategory"
        case cost = "ContractCommitmentCost"
        case type = "ContractCommitmentType"
        case periodStart = "ContractCommitmentPeriodStart"
        case periodEnd = "ContractCommitmentPeriodEnd"
    }
}

/// The subscription period usage is measured against. Vercel bills on the team's own cycle,
/// not the calendar month, so this is resolved from the API where possible.
struct BillingCycle: Hashable {
    /// Start of the cycle before the one starting at `start`: one calendar month earlier in Los Angeles
    /// time, where Vercel anchors billing days.
    static func previousStart(before start: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar.date(byAdding: .month, value: -1, to: start) ?? start.addingTimeInterval(-30 * 86_400)
    }

    let start: Date
    let end: Date
    /// Where the dates came from, for the UI and for debugging.
    let source: String

    func contains(_ date: Date) -> Bool { date >= start && date < end }

    /// Most recent cycle starting on `day` of the month (1–28), Los Angeles time.
    static func fromDay(_ day: Int, now: Date = Date()) -> BillingCycle {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        var components = calendar.dateComponents([.year, .month], from: now)
        components.day = max(1, min(28, day))
        var start = calendar.date(from: components)!
        if start > now { start = calendar.date(byAdding: .month, value: -1, to: start)! }
        let end = calendar.date(byAdding: .month, value: 1, to: start)!
        return BillingCycle(start: start, end: end, source: "settings")
    }

    static func calendarMonth(now: Date = Date()) -> BillingCycle {
        let period = Formatting.billingPeriod(containing: now)
        return BillingCycle(start: period.start, end: period.end, source: "calendar month")
    }

    /// Infer the cycle from charge rows whose period spans weeks (platform fee, credits).
    static func inferred(from charges: [FocusCharge], now: Date = Date()) -> BillingCycle? {
        var best: BillingCycle?
        for charge in charges where charge.chargeCategory == "Purchase" || charge.chargeCategory == "Credit" {
            guard let start = Formatting.parseISO(charge.chargePeriodStart),
                  let end = Formatting.parseISO(charge.chargePeriodEnd),
                  end.timeIntervalSince(start) > 2 * 86_400,
                  start <= now, end > now else { continue }
            if best == nil || start > best!.start {
                best = BillingCycle(start: start, end: end, source: "billing rows")
            }
        }
        return best
    }
}

struct UsageRow: Identifiable, Hashable {
    let serviceName: String
    let quantity: Double?
    let unit: String?
    /// Value of the usage before credits are applied.
    let usageValue: Double
    /// What is actually invoiced for this service.
    let billed: Double

    var id: String { serviceName + (unit ?? "") }
}

struct UsageSummary: Hashable {
    let periodStart: Date
    let periodEnd: Date
    /// Sum of BilledCost over every charge in the window (includes platform fees and credits).
    let amountDue: Double
    /// Value of all metered usage before credits (EffectiveCost of Usage rows, excluding plan and
    /// seat fees). This is what the dashboard shows as "Included Credit $x / $20".
    let usageValue: Double
    /// Credits applied this period, as a positive number (from Credit rows).
    let creditsApplied: Double
    /// Amortized plan and seat fees in the window (ServiceCategory "Subscription Licenses").
    let subscriptionFees: Double
    let rows: [UsageRow]
    let fetchedAt: Date
    /// Per-service, per-day usage value for the cycle; drives pace and movers.
    var daily = DailyUsage()

    /// Usage beyond the included credit, which Vercel bills on demand.
    func onDemand(credit: Double) -> Double { max(0, usageValue - credit) }

    static func build(from charges: [FocusCharge], periodStart: Date, periodEnd: Date) -> UsageSummary {
        var grouped: [String: (quantity: Double?, unit: String?, usageValue: Double, billed: Double)] = [:]
        var amountDue = 0.0
        var usageValue = 0.0
        var credits = 0.0
        var fees = 0.0
        for charge in charges {
            amountDue += charge.billedCost
            if charge.chargeCategory == "Credit" {
                credits += abs(min(charge.billedCost, charge.effectiveCost ?? 0))
                continue
            }
            guard charge.chargeCategory == "Usage" else { continue }
            if charge.isSubscriptionFee {
                fees += charge.usageValue
                continue
            }
            usageValue += charge.usageValue
            let key = charge.serviceName + "|" + (charge.consumedUnit ?? "")
            var entry = grouped[key] ?? (nil, charge.consumedUnit, 0, 0)
            if let q = charge.consumedQuantity { entry.quantity = (entry.quantity ?? 0) + q }
            entry.usageValue += charge.usageValue
            entry.billed += charge.billedCost
            grouped[key] = entry
        }
        let rows = grouped.map { key, value in
            UsageRow(serviceName: String(key.split(separator: "|", omittingEmptySubsequences: false).first ?? ""),
                     quantity: value.quantity, unit: value.unit, usageValue: value.usageValue, billed: value.billed)
        }.sorted { a, b in
            if a.usageValue != b.usageValue { return a.usageValue > b.usageValue }
            return (a.quantity ?? 0) > (b.quantity ?? 0)
        }
        return UsageSummary(periodStart: periodStart, periodEnd: periodEnd, amountDue: amountDue,
                            usageValue: usageValue, creditsApplied: credits, subscriptionFees: fees,
                            rows: rows, fetchedAt: Date(),
                            daily: DailyUsage.build(from: charges, periodStart: periodStart))
    }
}

// MARK: - Usage velocity

/// Metered usage value per service per cycle day (day 0 is the first day of the cycle). Billing rows
/// cover whole days and post about a day late, so `billedDays` trails the calendar.
struct DailyUsage: Codable, Hashable {
    var byService: [String: [Int: Double]] = [:]

    /// Number of cycle days with any billed usage, counted from the first day.
    var billedDays: Int {
        (byService.values.flatMap(\.keys).max() ?? -1) + 1
    }

    func total(for service: String, before day: Int? = nil) -> Double {
        guard let days = byService[service] else { return 0 }
        return days.reduce(0) { sum, entry in
            if let day, entry.key >= day { return sum }
            return sum + entry.value
        }
    }

    func total(before day: Int? = nil) -> Double {
        byService.keys.reduce(0) { $0 + total(for: $1, before: day) }
    }

    func dayTotal(_ day: Int) -> Double {
        byService.values.reduce(0) { $0 + ($1[day] ?? 0) }
    }

    static func build(from charges: [FocusCharge], periodStart: Date) -> DailyUsage {
        var result = DailyUsage()
        // Thousands of rows share a few dozen start dates, and parsing one is slow; parse each once.
        var parsed: [String: Date?] = [:]
        for charge in charges where charge.chargeCategory == "Usage" && !charge.isSubscriptionFee {
            let start: Date?
            if let known = parsed[charge.chargePeriodStart] {
                start = known
            } else {
                start = Formatting.parseISO(charge.chargePeriodStart)
                parsed[charge.chargePeriodStart] = .some(start)
            }
            guard let start else { continue }
            // Rows and cycles both start at Los Angeles midnight, but a daylight-saving change shifts rows
            // by an hour against the cycle start, so round to the nearest day instead of flooring.
            let day = Int((start.timeIntervalSince(periodStart) / 86_400).rounded())
            guard day >= 0 else { continue }
            result.byService[charge.serviceName, default: [:]][day, default: 0] += charge.usageValue
        }
        return result
    }
}

/// Spending pace against the included credit, projected to the end of the cycle.
struct UsagePace: Hashable {
    let spent: Double
    let credit: Double
    let billedDays: Int
    let cycleDays: Double
    let periodStart: Date
    let periodEnd: Date
    /// Average daily spend over the billed days.
    let averageRate: Double
    /// Average over the last three billed days; nil until there are enough days to differ from the average.
    let recentRate: Double?
    let lastCycleTotal: Double?

    static let recentWindow = 3

    init?(daily: DailyUsage, spent: Double, credit: Double, periodStart: Date, periodEnd: Date, previous: DailyUsage?) {
        let billed = daily.billedDays
        guard credit > 0, billed > 0 else { return nil }
        self.spent = spent
        self.credit = credit
        self.billedDays = billed
        self.cycleDays = max(1, periodEnd.timeIntervalSince(periodStart) / 86_400)
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.averageRate = spent / Double(billed)
        if billed > Self.recentWindow {
            let recent = (billed - Self.recentWindow..<billed).reduce(0) { $0 + daily.dayTotal($1) }
            self.recentRate = recent / Double(Self.recentWindow)
        } else {
            self.recentRate = nil
        }
        self.lastCycleTotal = previous.flatMap { $0.billedDays > 0 ? $0.total() : nil }
    }

    var remainingDays: Double { max(0, cycleDays - Double(billedDays)) }
    /// Where spend would be after the billed days if usage were spread evenly across the credit.
    var expectedFraction: Double { min(1, Double(billedDays) / cycleDays) }
    var projected: Double { spent + averageRate * remainingDays }
    var projectedLow: Double { spent + min(averageRate, recentRate ?? averageRate) * remainingDays }
    var projectedHigh: Double { spent + max(averageRate, recentRate ?? averageRate) * remainingDays }
    var projectedFraction: Double { projected / credit }
    var isEarlyEstimate: Bool { billedDays < 3 }

    /// Day the average rate reaches the credit, if it does before the cycle ends.
    var crossDate: Date? {
        guard projected > credit, averageRate > 0 else { return nil }
        let days = credit / averageRate
        guard days < cycleDays else { return nil }
        return periodStart.addingTimeInterval(max(days, Double(billedDays)) * 86_400)
    }
}

/// A service whose daily spend stands out against the end of last cycle, or runs at a fixed daily cost.
struct UsageMover: Identifiable, Hashable {
    enum Kind: Hashable {
        case new
        case surging(ratio: Double)
        case falling(ratio: Double)
        case steady(perCycle: Double)
    }

    let serviceName: String
    /// Spend so far this cycle.
    let current: Double
    let currentPerDay: Double
    /// Average daily spend over the last week of the previous cycle.
    let baselinePerDay: Double?
    let kinds: [Kind]
    let tip: String?

    var id: String { serviceName }

    var isIncrease: Bool {
        !kinds.contains { if case .falling = $0 { return true } else { return false } }
    }

    /// Days at the end of the previous cycle used as the baseline. Comparing against the same point
    /// last cycle misreads services that started partway through it.
    static let baselineDays = 7

    static func tip(for service: String) -> String? {
        let name = service.lowercased()
        if name.hasPrefix("deployment storage") { return "Grows with every deployment kept. A retention policy lowers it." }
        if name.hasPrefix("observability") { return "Billed per event while Observability is enabled." }
        if name.hasPrefix("build cpu") { return "Every build counts, including preview branches." }
        if name.hasPrefix("fast origin transfer") { return "Traffic between the CDN and functions; cache misses add to it." }
        if name.hasPrefix("isr writes") { return "Revalidations and on-demand cache updates." }
        if name.hasPrefix("fluid active cpu") || name.hasPrefix("fluid provisioned memory") { return "Function compute; check slow or busy routes." }
        return nil
    }

    static func find(current: DailyUsage, previous: DailyUsage?, cycleDays: Double, credit: Double, limit: Int = 4) -> [UsageMover] {
        let billed = current.billedDays
        guard billed > 0 else { return [] }
        // A fixed daily cost is worth calling out once it would take a noticeable bite out of a cycle.
        let steadyFloor = credit > 0 ? credit * 0.1 : 2
        let baselineRange: Range<Int>? = previous.flatMap { previous in
            let days = previous.billedDays
            return days > 0 ? max(0, days - baselineDays)..<days : nil
        }

        var services = Set(current.byService.keys)
        if let previous { services.formUnion(previous.byService.keys) }

        var result: [UsageMover] = []
        for service in services {
            let now = current.total(for: service)
            let perDay = now / Double(billed)
            let baseline: Double? = baselineRange.map { range in
                let days = previous?.byService[service] ?? [:]
                return range.reduce(0) { $0 + (days[$1] ?? 0) } / Double(range.count)
            }
            var kinds: [Kind] = []

            if let baseline {
                if baseline < 0.005 {
                    if now >= 0.10 { kinds.append(.new) }
                } else if now >= 0.10, perDay / baseline >= 1.75 {
                    kinds.append(.surging(ratio: perDay / baseline))
                } else if baseline >= 0.10, perDay / baseline <= 0.5 {
                    kinds.append(.falling(ratio: perDay / baseline))
                }
            }

            if billed >= 3, let days = current.byService[service] {
                let values = (0..<billed).map { days[$0] ?? 0 }
                let mean = values.reduce(0, +) / Double(values.count)
                let spread = (values.max() ?? 0) - (values.min() ?? 0)
                if mean >= 0.05, spread <= mean * 0.15, mean * cycleDays >= steadyFloor {
                    kinds.append(.steady(perCycle: mean * cycleDays))
                }
            }

            guard !kinds.isEmpty else { continue }
            result.append(UsageMover(serviceName: service, current: now, currentPerDay: perDay,
                                     baselinePerDay: baseline, kinds: kinds, tip: tip(for: service)))
        }
        // Increases first by spend, then falls by how much they used to cost.
        return Array(result.sorted { a, b in
            if a.isIncrease != b.isIncrease { return a.isIncrease }
            return a.isIncrease ? a.current > b.current : (a.baselinePerDay ?? 0) > (b.baselinePerDay ?? 0)
        }.prefix(limit))
    }
}

/// A "used vs. limit" gauge shown as a progress bar.
struct UsageMetric: Identifiable, Hashable {
    let id: String
    let title: String
    let used: Double
    let limit: Double?
    let usedLabel: String
    let limitLabel: String?
    let resetDate: Date?

    var fraction: Double {
        guard let limit, limit > 0 else { return 0 }
        return min(1, used / limit)
    }

    /// Fraction uncapped, so 150% can be reported as such.
    var rawFraction: Double {
        guard let limit, limit > 0 else { return 0 }
        return used / limit
    }
}

/// Included monthly allotments for Hobby teams (vercel.com/docs/pricing). Pro teams get a usage credit instead.
enum HobbyAllotments {
    struct Allotment { let keywords: [String]; let quantity: Double; let unit: String }

    static let all: [Allotment] = [
        Allotment(keywords: ["fast data transfer"], quantity: 100, unit: "GB"),
        Allotment(keywords: ["fast origin transfer"], quantity: 10, unit: "GB"),
        Allotment(keywords: ["edge requests", "cdn requests"], quantity: 1_000_000, unit: "requests"),
        Allotment(keywords: ["function invocations"], quantity: 1_000_000, unit: "invocations"),
        Allotment(keywords: ["fluid active cpu", "function active cpu"], quantity: 4, unit: "hours"),
        Allotment(keywords: ["fluid provisioned memory"], quantity: 360, unit: "GB-hrs"),
        Allotment(keywords: ["image optimization transformation"], quantity: 5_000, unit: "images"),
        Allotment(keywords: ["image optimization cache reads"], quantity: 300_000, unit: "reads"),
        Allotment(keywords: ["image optimization cache writes"], quantity: 100_000, unit: "writes"),
        Allotment(keywords: ["global config reads", "edge config reads"], quantity: 100_000, unit: "reads"),
        Allotment(keywords: ["global config writes", "edge config writes"], quantity: 100, unit: "writes"),
        Allotment(keywords: ["web analytics events"], quantity: 50_000, unit: "events"),
        Allotment(keywords: ["speed insights events"], quantity: 10_000, unit: "events"),
        Allotment(keywords: ["blob storage"], quantity: 1, unit: "GB"),
        Allotment(keywords: ["blob simple"], quantity: 10_000, unit: "operations"),
        Allotment(keywords: ["blob advanced"], quantity: 2_000, unit: "operations"),
        Allotment(keywords: ["blob data transfer"], quantity: 10, unit: "GB"),
    ]

    static func allotment(for serviceName: String) -> Allotment? {
        let name = serviceName.lowercased()
        return all.first { allotment in allotment.keywords.contains { name.hasPrefix($0) } }
    }
}

// MARK: - Vercel platform status (Statuspage summary)

struct StatusPageSummary: Decodable {
    let status: OverallStatus
    let incidents: [Incident]
    let scheduledMaintenances: [Incident]
    let components: [Component]

    private enum CodingKeys: String, CodingKey {
        case status, incidents, components
        case scheduledMaintenances = "scheduled_maintenances"
    }

    struct OverallStatus: Decodable {
        let indicator: String   // none | minor | major | critical | maintenance
        let description: String
    }

    struct Component: Decodable, Identifiable {
        let id: String
        let name: String
        let status: String
    }

    struct Incident: Decodable, Identifiable {
        let id: String
        let name: String
        let status: String
        let impact: String?
        let shortlink: String?
        let updatedAt: String?
        let scheduledFor: String?
        let incidentUpdates: [Update]

        private enum CodingKeys: String, CodingKey {
            case id, name, status, impact, shortlink
            case updatedAt = "updated_at"
            case scheduledFor = "scheduled_for"
            case incidentUpdates = "incident_updates"
        }

        struct Update: Decodable {
            let status: String
            let body: String
            let createdAt: String?

            private enum CodingKeys: String, CodingKey {
                case status, body
                case createdAt = "created_at"
            }
        }
    }
}

// MARK: - Messages shown in the menu

enum MessageKind: Hashable {
    case incident, maintenance, account, deployment, traffic, error

    var symbol: String {
        switch self {
        case .incident: return "exclamationmark.triangle.fill"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .account: return "person.crop.circle.badge.exclamationmark"
        case .deployment: return "xmark.octagon.fill"
        case .traffic: return "waveform.path.ecg"
        case .error: return "wifi.exclamationmark"
        }
    }
}

struct StatusMessage: Identifiable, Hashable {
    let id: String
    let kind: MessageKind
    let title: String
    let detail: String?
    let date: Date?
    let url: URL?
}

// MARK: - Observability traffic

/// One row from an Observability query: a time bucket, an HTTP status, and a request count.
struct TrafficPoint: Hashable {
    let timestamp: Date
    let status: String?
    let count: Double
}

struct TrafficBucket: Hashable {
    let start: Date
    var total: Double = 0
    var serverErrors: Double = 0
    var clientErrors: Double = 0
}

/// Hourly request volume and error counts for the selected project over a rolling 24 hours.
struct TrafficSummary: Hashable {
    static let hours = 24

    let buckets: [TrafficBucket]
    let fetchedAt: Date

    var total: Double { buckets.reduce(0) { $0 + $1.total } }
    var serverErrors: Double { buckets.reduce(0) { $0 + $1.serverErrors } }
    var clientErrors: Double { buckets.reduce(0) { $0 + $1.clientErrors } }
    var errorRate: Double { total > 0 ? serverErrors / total : 0 }

    /// 5xx rate over the most recent `hours` buckets (the current hour is partial).
    func recent(hours: Int) -> (requests: Double, errors: Double, rate: Double) {
        let slice = buckets.suffix(hours)
        let requests = slice.reduce(0) { $0 + $1.total }
        let errors = slice.reduce(0) { $0 + $1.serverErrors }
        return (requests, errors, requests > 0 ? errors / requests : 0)
    }

    /// Start of the window: the top of the hour 23 hours ago, so the last bucket is the current hour.
    static func windowStart(endingAt now: Date) -> Date {
        let hour = floor(now.timeIntervalSince1970 / 3600) * 3600
        return Date(timeIntervalSince1970: hour - Double(hours - 1) * 3600)
    }

    static func build(points: [TrafficPoint], windowStart: Date, fetchedAt: Date = Date()) -> TrafficSummary {
        var buckets = (0..<hours).map { TrafficBucket(start: windowStart.addingTimeInterval(Double($0) * 3600)) }
        for point in points {
            let index = Int(floor(point.timestamp.timeIntervalSince(windowStart) / 3600))
            guard buckets.indices.contains(index) else { continue }
            buckets[index].total += point.count
            if let code = point.status.flatMap({ Int($0) }) {
                if code >= 500 { buckets[index].serverErrors += point.count }
                else if code >= 400 { buckets[index].clientErrors += point.count }
            }
        }
        return TrafficSummary(buckets: buckets, fetchedAt: fetchedAt)
    }
}
