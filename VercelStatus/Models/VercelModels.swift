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
    let serviceName: String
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
        case serviceName = "ServiceName"
        case skuId = "SkuId"
        case tags = "Tags"
    }
}

struct UsageRow: Identifiable, Hashable {
    let serviceName: String
    let quantity: Double?
    let unit: String?
    let cost: Double

    var id: String { serviceName + (unit ?? "") }
}

struct UsageSummary: Hashable {
    let periodStart: Date
    let periodEnd: Date
    let totalBilled: Double
    let usageCost: Double
    let rows: [UsageRow]
    let fetchedAt: Date

    static func build(from charges: [FocusCharge], periodStart: Date, periodEnd: Date) -> UsageSummary {
        var grouped: [String: (quantity: Double?, unit: String?, cost: Double)] = [:]
        var totalBilled = 0.0
        var usageCost = 0.0
        for charge in charges {
            totalBilled += charge.billedCost
            guard charge.chargeCategory == "Usage" else { continue }
            usageCost += charge.billedCost
            let key = charge.serviceName + "|" + (charge.consumedUnit ?? "")
            var entry = grouped[key] ?? (nil, charge.consumedUnit, 0)
            if let q = charge.consumedQuantity { entry.quantity = (entry.quantity ?? 0) + q }
            entry.cost += charge.billedCost
            grouped[key] = entry
        }
        let rows = grouped.map { key, value in
            UsageRow(serviceName: String(key.split(separator: "|", omittingEmptySubsequences: false).first ?? ""),
                     quantity: value.quantity, unit: value.unit, cost: value.cost)
        }.sorted { a, b in
            if a.cost != b.cost { return a.cost > b.cost }
            return (a.quantity ?? 0) > (b.quantity ?? 0)
        }
        return UsageSummary(periodStart: periodStart, periodEnd: periodEnd, totalBilled: totalBilled,
                            usageCost: usageCost, rows: rows, fetchedAt: Date())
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
    case incident, maintenance, account, deployment, error

    var symbol: String {
        switch self {
        case .incident: return "exclamationmark.triangle.fill"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .account: return "person.crop.circle.badge.exclamationmark"
        case .deployment: return "xmark.octagon.fill"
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
