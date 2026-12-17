import Foundation
import SwiftUI
import UserNotifications
import ServiceManagement

@MainActor
@Observable
final class AppModel {
    // MARK: Persisted settings (UserDefaults / Keychain)

    /// Injectable so debug modes (snapshots) never write sample selections into the user's real settings.
    private let defaults: UserDefaults

    var hasToken: Bool = false

    private(set) var scopeId: String {
        didSet { defaults.set(scopeId, forKey: "scopeId") }
    }
    private(set) var selectedProjectId: String {
        didSet { defaults.set(selectedProjectId, forKey: "selectedProjectId") }
    }
    var refreshInterval: Int {
        didSet { defaults.set(refreshInterval, forKey: "refreshInterval") }
    }
    var showPercentInMenuBar: Bool {
        didSet { defaults.set(showPercentInMenuBar, forKey: "showPercentInMenuBar") }
    }
    /// Monthly usage credit in USD. Pro teams include $20; set to 0 to hide the gauge.
    var creditBudget: Double {
        didSet { defaults.set(creditBudget, forKey: "creditBudget") }
    }
    /// Spend-management threshold in USD. 0 hides the gauge.
    var spendLimit: Double {
        didSet { defaults.set(spendLimit, forKey: "spendLimit") }
    }
    /// Day of month the billing cycle starts (1–28). 0 means detect it from the API.
    var billingCycleDay: Int {
        didSet { defaults.set(billingCycleDay, forKey: "billingCycleDay"); billingCycle = nil; usageKey = nil }
    }
    var notifyOnDeploymentChange: Bool {
        didSet {
            defaults.set(notifyOnDeploymentChange, forKey: "notifyOnDeploymentChange")
            if notifyOnDeploymentChange { requestNotificationPermission() }
        }
    }
    var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }

    /// Empty string means the personal (user) scope.
    static let personalScope = ""
    static let defaultCredit = 20.0
    static let defaultSpendLimit = 200.0

    // MARK: Live data

    var user: VercelUser?
    var teams: [Team] = []
    var projects: [Project] = []
    var latestProduction: Deployment?
    var recentDeployments: [Deployment] = []
    var usage: UsageSummary?
    var usageNote: String?
    /// Set when the most recent usage refresh failed; `usage` then holds the last good data.
    var usageError: String?
    /// Resolved subscription period; re-resolved once it ends or the scope changes.
    var billingCycle: BillingCycle?
    /// Daily usage for the previous billing cycle, for pace and mover comparisons. Cached per team and
    /// cycle, because the charges export for a full cycle can run to tens of megabytes.
    var previousCycleDaily: DailyUsage?
    var platformStatus: StatusPageSummary?
    /// Rolling 24h request volume and errors for the selected project (Observability).
    var traffic: TrafficSummary?
    /// Set when the latest traffic refresh failed; `traffic` then holds the last good data.
    var trafficError: String?
    /// True when the Observability API refuses this scope (not enabled, plan, or role). Hides the section.
    var trafficUnavailable = false
    var messages: [StatusMessage] = []

    var isRefreshing = false
    var lastRefresh: Date?
    var lastError: String?
    var launchAtLoginError: String?

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var lastNotifiedKey: String?
    @ObservationIgnored private var previousCycleKey: String?
    @ObservationIgnored private var previousCycleAttemptAt: Date?
    @ObservationIgnored private var trafficKey: String?
    @ObservationIgnored private var trafficCheckedAt: Date?
    /// Scope and cycle setting the last completed usage check was for, and when it ran.
    @ObservationIgnored private var usageKey: String?
    @ObservationIgnored private var usageCheckedAt: Date?
    /// Scope the account, teams and projects were last loaded for, and when.
    @ObservationIgnored private var accountKey: String?
    @ObservationIgnored private var accountCheckedAt: Date?

    /// Traffic changes slowly relative to the 60s poll, and each refresh is a query; fetch at most this often.
    static let trafficInterval: TimeInterval = 300
    static let trafficUnavailableRetry: TimeInterval = 3600
    /// Charges post about a day late and the export can be large, so there is no point fetching every poll.
    static let usageInterval: TimeInterval = 900
    /// The account, teams and project list rarely change.
    static let accountInterval: TimeInterval = 900

    // MARK: Init

    init(startPolling: Bool = true, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasToken = startPolling ? Keychain.readToken() != nil : false
        scopeId = defaults.string(forKey: "scopeId") ?? AppModel.personalScope
        selectedProjectId = defaults.string(forKey: "selectedProjectId") ?? ""
        let interval = defaults.integer(forKey: "refreshInterval")
        refreshInterval = interval == 0 ? 60 : interval
        showPercentInMenuBar = defaults.object(forKey: "showPercentInMenuBar") as? Bool ?? true
        creditBudget = defaults.object(forKey: "creditBudget") as? Double ?? AppModel.defaultCredit
        spendLimit = defaults.object(forKey: "spendLimit") as? Double ?? AppModel.defaultSpendLimit
        billingCycleDay = defaults.integer(forKey: "billingCycleDay")
        notifyOnDeploymentChange = defaults.object(forKey: "notifyOnDeploymentChange") as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        guard startPolling else { return }
        if notifyOnDeploymentChange { requestNotificationPermission() }
        self.startPolling()
    }

    /// Populates the model with representative data for UI snapshots. No network access.
    func loadSampleData() {
        hasToken = true
        user = try! JSONDecoder().decode(UserResponse.self, from: Data(#"""
        {"user":{"id":"u1","username":"jeremy","name":"Jeremy Fields","email":"jeremy@example.com","defaultTeamId":"team_1"}}
        """#.utf8)).user
        teams = [Team(id: "team_1", slug: "acme", name: "Acme", billing: .init(plan: "pro", period: nil))]
        scopeId = "team_1"
        projects = [Project(id: "prj_1", name: "marketing-site", framework: "nextjs", updatedAt: 1,
                            link: .init(type: "github", org: "acme", repo: "marketing-site", productionBranch: "main"))]
        selectedProjectId = "prj_1"
        let now = Date().timeIntervalSince1970 * 1000
        let deployments = try! JSONDecoder().decode(DeploymentsResponse.self, from: Data("""
        {"deployments":[
        {"uid":"dpl_1","name":"marketing-site","url":"marketing-site-abc.vercel.app","created":\(now - 3_600_000),"createdAt":\(now - 3_600_000),"buildingAt":\(now - 3_595_000),"ready":\(now - 3_520_000),"readyState":"READY","target":"production","inspectorUrl":"https://vercel.com/acme/marketing-site/dpl_1","creator":{"uid":"u1","username":"jeremy"},"meta":{"githubCommitMessage":"Tighten hero copy and fix nav spacing on mobile","githubCommitRef":"main","githubCommitSha":"9f3c2a1b7d4e","githubCommitAuthorLogin":"jeremyfields"}},
        {"uid":"dpl_2","name":"marketing-site","url":null,"created":\(now - 300_000),"createdAt":\(now - 300_000),"buildingAt":\(now - 290_000),"readyState":"BUILDING","target":null,"inspectorUrl":"https://vercel.com/acme/marketing-site/dpl_2","creator":{"uid":"u1","username":"jeremy"},"meta":{"githubCommitMessage":"Experiment with new pricing table","githubCommitRef":"feature/pricing","githubCommitSha":"1a2b3c4d5e6f"}},
        {"uid":"dpl_3","name":"marketing-site","url":"x.vercel.app","created":\(now - 86_400_000),"createdAt":\(now - 86_400_000),"readyState":"ERROR","errorMessage":"Command \\"npm run build\\" exited with 1","target":null,"inspectorUrl":"https://vercel.com/acme/marketing-site/dpl_3","creator":{"uid":"u1"},"meta":{"githubCommitRef":"fix/typo","githubCommitMessage":"Fix typo"}}
        ]}
        """.utf8)).deployments
        latestProduction = deployments.first
        recentDeployments = deployments
        let cycle = BillingCycle.fromDay(19)
        billingCycle = cycle
        usage = UsageSummary(
            periodStart: cycle.start, periodEnd: cycle.end,
            amountDue: 0, usageValue: 7.71, creditsApplied: 0, subscriptionFees: 5.83,
            rows: [
                UsageRow(serviceName: "Build CPU Minutes", quantity: 884, unit: "minutes", usageValue: 6.19, billed: 0),
                UsageRow(serviceName: "ISR Writes", quantity: 152_000, unit: "writes", usageValue: 0.61, billed: 0),
                UsageRow(serviceName: "Deployment Storage", quantity: 4.4, unit: "GB", usageValue: 0.44, billed: 0),
                UsageRow(serviceName: "Fluid Active CPU", quantity: 1.1, unit: "hours", usageValue: 0.16, billed: 0),
                UsageRow(serviceName: "Fluid Provisioned Memory", quantity: 12, unit: "GB-hrs", usageValue: 0.12, billed: 0),
                UsageRow(serviceName: "Fast Origin Transfer", quantity: 1.2, unit: "GB", usageValue: 0.06, billed: 0),
                UsageRow(serviceName: "Function Invocations", quantity: 31_000, unit: "invocations", usageValue: 0.02, billed: 0),
            ],
            fetchedAt: Date())
        // Daily series: spread each sample service over the billed days (billing lags a day), shaped so
        // the snapshot shows a surging, a new, a falling and a steady service.
        let billedDays = max(1, Int(Date().timeIntervalSince(cycle.start) / 86_400))
        var daily = DailyUsage()
        for row in usage!.rows {
            for day in 0..<billedDays {
                let weight = row.serviceName == "Build CPU Minutes" ? Double(billedDays - day) : 1
                let weights = row.serviceName == "Build CPU Minutes" ? Double(billedDays * (billedDays + 1) / 2) : Double(billedDays)
                daily.byService[row.serviceName, default: [:]][day] = row.usageValue * weight / weights
            }
        }
        usage!.daily = daily
        var previous = DailyUsage()
        for day in 0..<31 {
            previous.byService["Build CPU Minutes", default: [:]][day] = 0.6
            previous.byService["Deployment Storage", default: [:]][day] = 0.1
            previous.byService["Fluid Active CPU", default: [:]][day] = 0.25
            previous.byService["Fluid Provisioned Memory", default: [:]][day] = 0.05
        }
        previousCycleDaily = previous
        platformStatus = try! JSONDecoder().decode(StatusPageSummary.self, from: Data(#"""
        {"status":{"indicator":"minor","description":"Partial System Outage"},"incidents":[{"id":"i1","name":"Elevated build queue times in iad1","status":"monitoring","impact":"minor","shortlink":"https://stspg.io/x","updated_at":"2026-10-27T12:00:00.000Z","incident_updates":[{"status":"monitoring","body":"A fix has been implemented and we are monitoring the results.","created_at":"2026-10-27T12:00:00.000Z"}]}],"scheduled_maintenances":[],"components":[{"id":"c1","name":"Builds","status":"degraded_performance"}]}
        """#.utf8))
        let trafficStart = TrafficSummary.windowStart(endingAt: Date())
        var samplePoints: [TrafficPoint] = []
        for hour in 0..<TrafficSummary.hours {
            let stamp = trafficStart.addingTimeInterval(Double(hour) * 3600)
            let daily = 0.55 + 0.45 * sin(Double(hour) / 24 * 2 * .pi - 1.2)
            samplePoints.append(TrafficPoint(timestamp: stamp, status: "200", count: (7_400 * daily).rounded()))
            samplePoints.append(TrafficPoint(timestamp: stamp, status: "404", count: (420 * daily).rounded()))
            let errors: Double = [5: 3, 11: 41, 12: 18, 19: 2, 22: 6][hour] ?? 0
            samplePoints.append(TrafficPoint(timestamp: stamp, status: "500", count: errors))
        }
        traffic = TrafficSummary.build(points: samplePoints, windowStart: trafficStart)
        lastRefresh = Date().addingTimeInterval(-120)
        usageError = "The request timed out."
        rebuildMessages()
    }

    // MARK: Derived

    var selectedTeam: Team? { teams.first { $0.id == scopeId } }
    var selectedProject: Project? { projects.first { $0.id == selectedProjectId } }

    var scopeDisplayName: String {
        if let team = selectedTeam { return team.displayName }
        if scopeId.isEmpty { return user?.displayName ?? "Personal" }
        return "Team"
    }

    var planName: String? {
        selectedTeam?.plan.map { $0.capitalized }
    }

    var isHobbyPlan: Bool { selectedTeam?.plan?.lowercased() == "hobby" }

    var billingPeriodEnd: Date { usage?.periodEnd ?? billingCycle?.end ?? Formatting.billingPeriod().end }

    var onDemandCharges: Double { usage?.onDemand(credit: isHobbyPlan ? 0 : creditBudget) ?? 0 }

    /// Account-level gauges: credit and spend limit.
    var usageMetrics: [UsageMetric] {
        guard let usage else { return [] }
        var metrics: [UsageMetric] = []
        if creditBudget > 0 && !isHobbyPlan {
            metrics.append(UsageMetric(
                id: "credit", title: "Included Credit",
                used: usage.usageValue, limit: creditBudget,
                usedLabel: Formatting.currency(usage.usageValue),
                limitLabel: "/ \(Formatting.currency(creditBudget))",
                resetDate: usage.periodEnd))
        }
        if spendLimit > 0 {
            metrics.append(UsageMetric(
                id: "spend", title: "On-Demand Spend Limit",
                used: onDemandCharges, limit: spendLimit,
                usedLabel: Formatting.currency(onDemandCharges),
                limitLabel: "/ \(Formatting.currency(spendLimit))",
                resetDate: usage.periodEnd))
        }
        return metrics
    }

    /// Spending pace against the included credit. Nil for Hobby teams or before any usage is billed.
    var pace: UsagePace? {
        guard let usage, creditBudget > 0, !isHobbyPlan else { return nil }
        return UsagePace(daily: usage.daily, spent: usage.usageValue, credit: creditBudget,
                         periodStart: usage.periodStart, periodEnd: usage.periodEnd, previous: previousCycleDaily)
    }

    var movers: [UsageMover] {
        guard let usage else { return [] }
        let cycleDays = max(1, usage.periodEnd.timeIntervalSince(usage.periodStart) / 86_400)
        return UsageMover.find(current: usage.daily, previous: previousCycleDaily, cycleDays: cycleDays,
                               credit: isHobbyPlan ? 0 : creditBudget)
    }

    /// Per-service gauges: Hobby included allotments, or share of the credit for paid plans.
    var serviceMetrics: [UsageMetric] {
        guard let usage else { return [] }
        return usage.rows.map { row in
            if isHobbyPlan, let quantity = row.quantity, let allotment = HobbyAllotments.allotment(for: row.serviceName) {
                return UsageMetric(
                    id: "svc-" + row.id, title: row.serviceName,
                    used: quantity, limit: allotment.quantity,
                    usedLabel: Formatting.quantity(quantity, unit: row.unit ?? allotment.unit),
                    limitLabel: "of \(Formatting.quantity(allotment.quantity, unit: allotment.unit))",
                    resetDate: usage.periodEnd)
            }
            let limit = creditBudget > 0 && !isHobbyPlan ? creditBudget : nil
            return UsageMetric(
                id: "svc-" + row.id, title: row.serviceName,
                used: row.usageValue, limit: limit,
                usedLabel: Formatting.currency(row.usageValue),
                limitLabel: row.quantity.map { Formatting.quantity($0, unit: row.unit) },
                resetDate: usage.periodEnd)
        }
    }

    /// What the menu bar gauge tracks.
    var primaryMetric: UsageMetric? {
        if let first = usageMetrics.first { return first }
        return serviceMetrics.filter { $0.limit != nil }.max { $0.rawFraction < $1.rawFraction }
    }

    var menuBarSymbol: String {
        guard hasToken else { return "triangle" }
        if let indicator = platformStatus?.status.indicator, indicator == "major" || indicator == "critical" {
            return "exclamationmark.triangle.fill"
        }
        if let metric = primaryMetric, metric.rawFraction >= 1 { return "exclamationmark.triangle.fill" }
        return "triangle.fill"
    }

    var hasActiveBuild: Bool {
        latestProduction?.readyState.isInProgress == true || recentDeployments.contains { $0.readyState.isInProgress }
    }

    // MARK: Token

    func saveToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            Keychain.deleteToken()
            hasToken = false
            user = nil; teams = []; projects = []
            latestProduction = nil; recentDeployments = []; usage = nil
            lastError = nil
        } else {
            Keychain.saveToken(trimmed)
            hasToken = true
        }
        Task { await refresh(force: true) }
    }

    func currentToken() -> String? { Keychain.readToken() }

    // MARK: Selection

    /// Called from the UI. Empty string selects the personal scope.
    func selectScope(_ id: String) {
        guard id != scopeId else { return }
        scopeId = id
        projects = []
        selectedProjectId = ""
        latestProduction = nil
        recentDeployments = []
        usage = nil
        usageError = nil
        billingCycle = nil
        previousCycleDaily = nil
        previousCycleKey = nil
        previousCycleAttemptAt = nil
        lastNotifiedKey = nil
        usageKey = nil
        accountKey = nil
        clearTraffic()
        Task { await refresh() }
    }

    func selectProject(_ id: String) {
        guard id != selectedProjectId else { return }
        selectedProjectId = id
        latestProduction = nil
        recentDeployments = []
        lastNotifiedKey = nil
        clearTraffic()
        Task {
            await refreshDeployments()
            await refreshTraffic(force: true)
        }
    }

    private func clearTraffic() {
        traffic = nil
        trafficError = nil
        trafficUnavailable = false
        trafficKey = nil
        trafficCheckedAt = nil
    }

    // MARK: Refresh

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            await self?.refresh()
            while !Task.isCancelled {
                guard let self else { return }
                let seconds = self.hasActiveBuild ? min(10, self.refreshInterval) : self.refreshInterval
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
                if self.hasActiveBuild {
                    await self.refreshDeployments()
                } else {
                    await self.refresh()
                }
            }
        }
    }

    /// `force` bypasses the account, usage and traffic throttles (the manual refresh button, a new token).
    func refresh(force: Bool = false) async {
        refreshGeneration += 1
        let generation = refreshGeneration
        isRefreshing = true
        defer { if generation == refreshGeneration { isRefreshing = false } }

        var errors: [String] = []

        // Platform status never needs a token.
        async let statusResult: Result<StatusPageSummary, Error> = {
            do { return .success(try await StatusPageAPI().summary()) } catch { return .failure(error) }
        }()

        if let token = Keychain.readToken() {
            hasToken = true
            let api = VercelAPI(token: token)

            let accountIsFresh = accountKey == scopeId
                && accountCheckedAt.map { Date().timeIntervalSince($0) < Self.accountInterval } == true
            if force || !accountIsFresh {
                let failures = await refreshAccount(api: api)
                errors += failures
            }

            await refreshDeployments(api: api)
            await refreshUsage(api: api, force: force)
            await refreshTraffic(api: api, force: force)
        } else {
            hasToken = false
        }

        switch await statusResult {
        case .success(let summary): platformStatus = summary
        case .failure(let error): errors.append("Status page: \(error.localizedDescription)")
        }

        guard generation == refreshGeneration else { return }
        lastError = errors.isEmpty ? nil : errors.joined(separator: "\n")
        lastRefresh = Date()
        rebuildMessages()
    }

    /// Loads the user, teams and project list, returning any errors. Failures are retried on the next poll.
    private func refreshAccount(api: VercelAPI) async -> [String] {
        var errors: [String] = []
        let checkedAt = Date()

        do {
            let fetchedUser = try await api.currentUser()
            user = fetchedUser
            if defaults.string(forKey: "scopeId") == nil, let defaultTeam = fetchedUser.defaultTeamId {
                scopeId = defaultTeam   // first run: default to the account's default team
            }
        } catch {
            errors.append("Account: \(error.localizedDescription)")
        }

        do {
            teams = try await api.teams()
            // A stored team id that no longer matches (team left, or settings written by another
            // copy) would strand the UI on an empty scope; fall back to the account default.
            if !scopeId.isEmpty, !teams.contains(where: { $0.id == scopeId }) {
                scopeId = user?.defaultTeamId ?? AppModel.personalScope
                projects = []
                selectedProjectId = ""
                latestProduction = nil
                recentDeployments = []
                usage = nil
                usageError = nil
                billingCycle = nil
                lastNotifiedKey = nil
            }
        } catch { errors.append("Teams: \(error.localizedDescription)") }

        do {
            let requestedScope = scopeId
            let fetched = try await api.projects(teamId: requestedScope.isEmpty ? nil : requestedScope)
            guard requestedScope == scopeId else { return errors }   // the scope change loads its own
            projects = fetched.sorted { ($0.updatedAt ?? 0) > ($1.updatedAt ?? 0) }
            if !projects.contains(where: { $0.id == selectedProjectId }), let first = projects.first {
                selectedProjectId = first.id   // default to the most recently updated project
                latestProduction = nil
                recentDeployments = []
                lastNotifiedKey = nil
            }
        } catch {
            errors.append("Projects: \(error.localizedDescription)")
        }

        if errors.isEmpty {
            accountKey = scopeId
            accountCheckedAt = checkedAt
        }
        return errors
    }

    func refreshDeployments() async {
        guard let token = Keychain.readToken() else { return }
        await refreshDeployments(api: VercelAPI(token: token))
        rebuildMessages()
    }

    private func refreshDeployments(api: VercelAPI) async {
        guard !selectedProjectId.isEmpty else { return }
        let teamId = scopeId.isEmpty ? nil : scopeId
        let projectId = selectedProjectId
        do {
            async let production = api.deployments(projectId: projectId, teamId: teamId, target: "production", limit: 1)
            async let recent = api.deployments(projectId: projectId, teamId: teamId, limit: 8)
            let (prod, all) = try await (production, recent)
            guard projectId == selectedProjectId else { return }
            latestProduction = prod.first
            recentDeployments = all
            lastRefresh = Date()
            notifyIfNeeded()
        } catch {
            lastError = "Deployments: \(error.localizedDescription)"
        }
    }

    func refreshTraffic(force: Bool) async {
        guard let token = Keychain.readToken() else { return }
        await refreshTraffic(api: VercelAPI(token: token), force: force)
        rebuildMessages()
    }

    private func refreshTraffic(api: VercelAPI, force: Bool) async {
        guard !selectedProjectId.isEmpty, let ownerId = scopeId.isEmpty ? user?.id : scopeId else { return }
        let key = "\(ownerId)|\(selectedProjectId)"
        if key != trafficKey { clearTraffic() }
        if !force, key == trafficKey, let checked = trafficCheckedAt {
            let wait = trafficUnavailable ? Self.trafficUnavailableRetry : Self.trafficInterval
            if Date().timeIntervalSince(checked) < wait { return }
        }

        let projectId = selectedProjectId
        let now = Date()
        let start = TrafficSummary.windowStart(endingAt: now)
        do {
            let points = try await api.requestCountsByStatus(ownerId: ownerId, teamId: scopeId.isEmpty ? nil : scopeId,
                                                             projectId: projectId, start: start, end: now)
            guard projectId == selectedProjectId else { return }
            traffic = TrafficSummary.build(points: points, windowStart: start, fetchedAt: now)
            trafficError = nil
            trafficUnavailable = false
        } catch let error as VercelAPIError where [402, 403, 404].contains(error.statusCode) {
            guard projectId == selectedProjectId else { return }
            traffic = nil
            trafficError = nil
            trafficUnavailable = true
        } catch {
            guard projectId == selectedProjectId else { return }
            trafficError = error.localizedDescription   // keep the last good data
        }
        trafficKey = key
        trafficCheckedAt = now
    }

    private var currentUsageKey: String { "\(scopeId)|\(billingCycleDay)" }

    private func refreshUsage(api: VercelAPI, force: Bool) async {
        guard !scopeId.isEmpty else {
            usage = nil
            usageError = nil
            usageNote = "Usage is reported per team. Pick a team scope in Settings."
            return
        }
        let key = currentUsageKey
        let now = Date()
        if !force, key == usageKey, let checked = usageCheckedAt,
           now.timeIntervalSince(checked) < Self.usageInterval,
           billingCycle.map({ $0.contains(now) }) ?? true { return }

        let teamId = scopeId
        do {
            let cycle = try await resolveBillingCycle(api: api)
            guard key == currentUsageKey else { return }   // scope or cycle setting changed meanwhile
            billingCycle = cycle
            let charges = try await api.charges(teamId: teamId, from: cycle.start, to: Date())
            // Summing thousands of rows would hold up the UI.
            let summary = await Task.detached(priority: .utility) {
                UsageSummary.build(from: charges, periodStart: cycle.start, periodEnd: cycle.end)
            }.value
            guard key == currentUsageKey else { return }
            usage = summary
            usageError = nil
            usageKey = key
            usageCheckedAt = now
            await refreshPreviousCycle(api: api, cycle: cycle)
            guard key == currentUsageKey else { return }
            usageNote = charges.isEmpty ? "No usage recorded yet this billing cycle." : nil
        } catch {
            guard key == currentUsageKey else { return }
            // Keep whatever we already have; a failed refresh should not blank the UI.
            // Other failures are retried on the next poll; a refusal won't change that quickly.
            let message: String
            if let apiError = error as? VercelAPIError, apiError.statusCode == 403 {
                usageKey = key
                usageCheckedAt = now
                message = "Billing data isn't available for this token or team role."
            } else {
                message = error.localizedDescription
            }
            usageError = message
            if usage == nil { usageNote = "Usage: \(message)" }
        }
    }

    /// Loads last cycle's daily usage once per team and cycle: from the on-disk cache when possible,
    /// otherwise from the charges API. Failures retry at most every 30 minutes and never block usage.
    private func refreshPreviousCycle(api: VercelAPI, cycle: BillingCycle) async {
        let teamId = scopeId
        let key = "previousCycle.\(teamId).\(Int(cycle.start.timeIntervalSince1970))"
        if previousCycleKey == key, previousCycleDaily != nil { return }
        if previousCycleKey != key {
            previousCycleKey = key
            previousCycleAttemptAt = nil
            previousCycleDaily = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(DailyUsage.self, from: $0) }
            if previousCycleDaily != nil { return }
        }
        if let attempt = previousCycleAttemptAt, Date().timeIntervalSince(attempt) < 1800 { return }
        previousCycleAttemptAt = Date()

        let start = BillingCycle.previousStart(before: cycle.start)
        do {
            let charges = try await api.charges(teamId: teamId, from: start, to: cycle.start)
            guard teamId == scopeId else { return }
            let daily = await Task.detached(priority: .utility) {
                DailyUsage.build(from: charges, periodStart: start)
            }.value
            guard teamId == scopeId else { return }
            previousCycleDaily = daily
            if let data = try? JSONEncoder().encode(daily) { defaults.set(data, forKey: key) }
        } catch {
            // Pace and movers fall back to this cycle alone.
        }
    }

    /// Vercel bills on the team's subscription cycle, not the calendar month. Try, in order: a manual
    /// day from Settings, the cached cycle, contract commitments, the team's billing period, the period
    /// of fee/credit rows in recent charges, and finally the calendar month.
    private func resolveBillingCycle(api: VercelAPI) async throws -> BillingCycle {
        let now = Date()
        if billingCycleDay > 0 { return BillingCycle.fromDay(billingCycleDay, now: now) }
        if let cached = billingCycle, cached.contains(now), cached.source != "calendar month" { return cached }

        if let commitments = try? await api.contractCommitments(teamId: scopeId) {
            let current = commitments.compactMap { commitment -> BillingCycle? in
                guard let start = Formatting.parseISO(commitment.periodStart),
                      let end = Formatting.parseISO(commitment.periodEnd),
                      start <= now, end > now else { return nil }
                return BillingCycle(start: start, end: end, source: "contract")
            }
            if let cycle = current.max(by: { $0.start < $1.start }) { return cycle }
        }

        if let period = selectedTeam?.billing?.period, let start = period.start, let end = period.end {
            let cycle = BillingCycle(start: Date(timeIntervalSince1970: start / 1000),
                                     end: Date(timeIntervalSince1970: end / 1000), source: "team")
            if cycle.contains(now) { return cycle }
        }

        // Look back far enough to catch the platform-fee row that opened the current cycle.
        let recent = try await api.charges(teamId: scopeId, from: now.addingTimeInterval(-45 * 86_400), to: now)
        if let cycle = BillingCycle.inferred(from: recent, now: now) { return cycle }

        return BillingCycle.calendarMonth(now: now)
    }

    // MARK: Messages

    private func rebuildMessages() {
        var result: [StatusMessage] = []

        if let status = platformStatus {
            for incident in status.incidents where incident.status != "resolved" && incident.status != "postmortem" {
                let latest = incident.incidentUpdates.first
                result.append(StatusMessage(
                    id: "incident-\(incident.id)",
                    kind: .incident,
                    title: incident.name,
                    detail: latest.map { "\($0.status.capitalized): \($0.body)" },
                    date: Formatting.parseISO(latest?.createdAt ?? incident.updatedAt),
                    url: incident.shortlink.flatMap(URL.init(string:))))
            }
            for maintenance in status.scheduledMaintenances where maintenance.status != "completed" {
                let latest = maintenance.incidentUpdates.first
                let when = Formatting.parseISO(maintenance.scheduledFor)
                result.append(StatusMessage(
                    id: "maint-\(maintenance.id)",
                    kind: .maintenance,
                    title: maintenance.name,
                    detail: latest?.body ?? (when.map { "Scheduled for \($0.formatted(date: .abbreviated, time: .shortened))" }),
                    date: when ?? Formatting.parseISO(maintenance.updatedAt),
                    url: maintenance.shortlink.flatMap(URL.init(string:))))
            }
        }

        // Flag only when even the slower of the two rates runs past the credit, so a single costly
        // day doesn't raise an alarm; the pace line under the bar shows the closer calls.
        if let pace, !pace.isEarlyEstimate, pace.projectedLow > pace.credit, pace.spent < pace.credit {
            let cross = pace.crossDate.map { " around \(Formatting.shortDate($0))" } ?? ""
            result.append(StatusMessage(
                id: "pace-over",
                kind: .account,
                title: "Projected to go over the included credit",
                detail: "Projected \(Formatting.currency(pace.projectedLow))–\(Formatting.currency(pace.projectedHigh)) by \(Formatting.shortDate(pace.periodEnd)); \(Formatting.currency(pace.credit)) would run out\(cross).",
                date: nil,
                url: selectedTeam.map { URL(string: "https://vercel.com/\($0.slug)/~/usage")! }))
        }

        for metric in usageMetrics where metric.rawFraction >= 0.75 {
            let over = metric.rawFraction >= 1
            result.append(StatusMessage(
                id: "usage-\(metric.id)",
                kind: .account,
                title: over ? "\(metric.title) exceeded" : "\(metric.title) at \(Formatting.percent(metric.rawFraction))",
                detail: "\(metric.usedLabel) \(metric.limitLabel ?? "") · resets in \(Formatting.countdown(to: metric.resetDate ?? billingPeriodEnd))",
                date: nil,
                url: selectedTeam.map { URL(string: "https://vercel.com/\($0.slug)/~/usage")! }))
        }

        if let block = user?.softBlock {
            result.append(StatusMessage(
                id: "softblock",
                kind: .account,
                title: "Account restricted",
                detail: "Reason: \(block.reason.replacingOccurrences(of: "_", with: " ").lowercased())",
                date: Date(timeIntervalSince1970: block.blockedAt / 1000),
                url: URL(string: "https://vercel.com/account")))
        }
        if user?.limited == true {
            result.append(StatusMessage(
                id: "limited-token",
                kind: .account,
                title: "Token has limited scope",
                detail: "Some account details can't be read with this token.",
                date: nil, url: nil))
        }

        if let traffic, let project = selectedProject {
            let recent = traffic.recent(hours: 2)
            if recent.errors >= 10 && recent.rate >= 0.02 {
                result.append(StatusMessage(
                    id: "traffic-5xx-\(project.id)",
                    kind: .traffic,
                    title: "Elevated 5xx errors on \(project.name)",
                    detail: "\(Formatting.rate(recent.rate)) of requests in the last 2 hours (\(Formatting.count(recent.errors)) errors)",
                    date: traffic.fetchedAt,
                    url: URL(string: "https://vercel.com/\(selectedTeam?.slug ?? user?.username ?? "")/\(project.name)/observability")))
            }
        }

        for deployment in recentDeployments where deployment.readyState == .error {
            result.append(StatusMessage(
                id: "deploy-\(deployment.uid)",
                kind: .deployment,
                title: "Deployment failed" + (deployment.branch.map { " on \($0)" } ?? ""),
                detail: deployment.errorMessage ?? deployment.errorCode ?? deployment.commitMessage,
                date: deployment.createdDate,
                url: deployment.inspectorURL))
        }

        if let lastError {
            result.append(StatusMessage(id: "api-error", kind: .error, title: "Couldn't reach Vercel", detail: lastError, date: lastRefresh, url: nil))
        }

        messages = result
        // Only the live, polling model publishes; snapshots render sample data.
        if pollTask != nil { NotchbarBridge.publish(self) }
    }

    // MARK: Notifications

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notifyIfNeeded() {
        guard notifyOnDeploymentChange, let deployment = latestProduction else { return }
        let key = "\(deployment.uid)-\(deployment.readyState.rawValue)"
        defer { lastNotifiedKey = key }
        // Only fire on a transition we have actually observed, and only for terminal states.
        guard let previous = lastNotifiedKey, previous != key else { return }
        guard deployment.readyState == .ready || deployment.readyState == .error else { return }

        let content = UNMutableNotificationContent()
        let project = selectedProject?.name ?? deployment.name
        content.title = deployment.readyState == .ready ? "\(project) deployed" : "\(project) deployment failed"
        var body = deployment.commitMessage ?? deployment.url ?? ""
        if let duration = deployment.duration, deployment.readyState == .ready { body += " (\(Formatting.duration(duration)))" }
        if deployment.readyState == .error, let message = deployment.errorMessage { body = message }
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: key, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: Launch at login

    private func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if launchAtLogin {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled { try service.unregister() }
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
    }
}
