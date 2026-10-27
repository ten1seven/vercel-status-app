import Foundation
import SwiftUI
import UserNotifications
import ServiceManagement

@MainActor
@Observable
final class AppModel {
    // MARK: Persisted settings (UserDefaults / Keychain)

    private let defaults = UserDefaults.standard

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
    var showStatusText: Bool {
        didSet { defaults.set(showStatusText, forKey: "showStatusText") }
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

    // MARK: Live data

    var user: VercelUser?
    var teams: [Team] = []
    var projects: [Project] = []
    var latestProduction: Deployment?
    var recentDeployments: [Deployment] = []
    var usage: UsageSummary?
    var usageNote: String?
    var platformStatus: StatusPageSummary?
    var messages: [StatusMessage] = []

    var isRefreshing = false
    var lastRefresh: Date?
    var lastError: String?
    var launchAtLoginError: String?

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var lastNotifiedKey: String?

    // MARK: Init

    init() {
        hasToken = Keychain.readToken() != nil
        scopeId = defaults.string(forKey: "scopeId") ?? AppModel.personalScope
        selectedProjectId = defaults.string(forKey: "selectedProjectId") ?? ""
        let interval = defaults.integer(forKey: "refreshInterval")
        refreshInterval = interval == 0 ? 60 : interval
        showStatusText = defaults.object(forKey: "showStatusText") as? Bool ?? true
        notifyOnDeploymentChange = defaults.object(forKey: "notifyOnDeploymentChange") as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        if notifyOnDeploymentChange { requestNotificationPermission() }
        startPolling()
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
        if let plan = selectedTeam?.plan { return plan.capitalized }
        return nil
    }

    var menuBarSymbol: String {
        guard hasToken else { return "triangle" }
        if let status = platformStatus?.status.indicator, status == "major" || status == "critical" {
            return "exclamationmark.triangle.fill"
        }
        switch latestProduction?.readyState {
        case .error?: return "exclamationmark.triangle.fill"
        case .building?, .initializing?, .queued?: return "triangle"
        default: return "triangle.fill"
        }
    }

    var menuBarText: String? {
        guard hasToken, let deployment = latestProduction else { return nil }
        switch deployment.readyState {
        case .ready: return nil
        case .building, .initializing, .queued:
            if let duration = deployment.duration { return "\(deployment.readyState.title) \(Formatting.duration(duration))" }
            return deployment.readyState.title
        default: return deployment.readyState.title
        }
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
        Task { await refresh() }
    }

    func currentToken() -> String? { Keychain.readToken() }

    // MARK: Refresh

    /// Called from the UI. Empty string selects the personal scope.
    func selectScope(_ id: String) {
        guard id != scopeId else { return }
        scopeId = id
        projects = []
        selectedProjectId = ""
        latestProduction = nil
        recentDeployments = []
        usage = nil
        lastNotifiedKey = nil
        Task { await refresh() }
    }

    func selectProject(_ id: String) {
        guard id != selectedProjectId else { return }
        selectedProjectId = id
        latestProduction = nil
        recentDeployments = []
        lastNotifiedKey = nil
        Task { await refreshDeployments() }
    }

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

    func refresh() async {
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

            do {
                let fetchedUser = try await api.currentUser()
                user = fetchedUser
                if defaults.string(forKey: "scopeId") == nil, let defaultTeam = fetchedUser.defaultTeamId {
                    scopeId = defaultTeam   // first run: default to the account's default team
                }
            } catch {
                errors.append("Account: \(error.localizedDescription)")
            }

            do { teams = try await api.teams() } catch { errors.append("Teams: \(error.localizedDescription)") }

            do {
                let fetched = try await api.projects(teamId: scopeId.isEmpty ? nil : scopeId)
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

            await refreshDeployments(api: api)
            await refreshUsage(api: api)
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

    private func refreshUsage(api: VercelAPI) async {
        guard !scopeId.isEmpty else {
            usage = nil
            usageNote = "Usage is reported per team. Pick a team scope in Settings."
            return
        }
        let range = Formatting.monthRange()
        let end = min(range.end, Date().addingTimeInterval(86_400))
        do {
            let charges = try await api.charges(teamId: scopeId, from: range.start, to: end)
            usage = UsageSummary.build(from: charges, periodStart: range.start, periodEnd: range.end)
            usageNote = charges.isEmpty ? "No usage charges recorded yet this month." : nil
        } catch let error as VercelAPIError where error.statusCode == 403 {
            usage = nil
            usageNote = "Billing data isn't available for this token or team role."
        } catch {
            usage = nil
            usageNote = "Usage: \(error.localizedDescription)"
        }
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
