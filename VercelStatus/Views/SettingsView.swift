import SwiftUI
import AppKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @Environment(\.openURL) private var openURL
    @State private var tokenField = ""
    @State private var tokenSaved = false
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Account") {
                SecureField("Vercel access token", text: $tokenField, prompt: Text("Paste a token from vercel.com/account/tokens"))
                    .onSubmit(saveToken)
                HStack {
                    Button(model.hasToken ? "Update Token" : "Save Token", action: saveToken)
                        .disabled(tokenField.trimmingCharacters(in: .whitespaces).isEmpty)
                    if model.hasToken {
                        Button("Remove Token", role: .destructive) {
                            tokenField = ""
                            model.saveToken("")
                        }
                    }
                    Button("Create Token…") { openURL(URL(string: "https://vercel.com/account/tokens")!) }
                    Spacer()
                    if tokenSaved {
                        Label("Saved to Keychain", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    } else if model.hasToken, let user = model.user {
                        Text("Signed in as \(user.username)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let error = model.lastError, model.hasToken {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section("Scope") {
                Picker("Account or team", selection: Binding(
                    get: { model.scopeId },
                    set: { model.selectScope($0) }
                )) {
                    Text(model.user.map { "Personal (\($0.username))" } ?? "Personal").tag(AppModel.personalScope)
                    ForEach(model.teams) { team in
                        Text(team.plan.map { "\(team.displayName) · \($0.capitalized)" } ?? team.displayName).tag(team.id)
                    }
                }
                .disabled(!model.hasToken)

                Picker("Project", selection: Binding(
                    get: { model.selectedProjectId },
                    set: { model.selectProject($0) }
                )) {
                    if model.projects.isEmpty {
                        Text(model.isRefreshing ? "Loading…" : "No projects").tag("")
                    }
                    ForEach(model.projects) { project in
                        Text(project.name).tag(project.id)
                    }
                }
                .disabled(!model.hasToken || model.projects.isEmpty)
            }

            Section("Usage limits") {
                TextField("Monthly credit (USD)", value: $model.creditBudget, format: .currency(code: "USD"))
                Text("Pro teams include $20 of usage credit each month. Set to 0 to hide the credit gauge.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Spend limit (USD)", value: $model.spendLimit, format: .currency(code: "USD"))
                Text("Match your Spend Management threshold in Vercel (default $200). Set to 0 to hide.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Billing cycle starts on", selection: $model.billingCycleDay) {
                    Text("Detect automatically").tag(0)
                    ForEach(1...28, id: \.self) { day in
                        Text("Day \(day)").tag(day)
                    }
                }
                .onChange(of: model.billingCycleDay) { _, _ in Task { await model.refresh() } }
                if let cycle = model.billingCycle {
                    Text("Current cycle: \(Formatting.shortDate(cycle.start)) – \(Formatting.shortDate(cycle.end.addingTimeInterval(-1))) (from \(cycle.source)). The Usage page in Vercel shows days remaining in your cycle.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Show usage percentage next to the menu bar gauge", isOn: $model.showPercentInMenuBar)
            }

            Section("Behavior") {
                Picker("Refresh every", selection: $model.refreshInterval) {
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                    Text("2 minutes").tag(120)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                }
                .onChange(of: model.refreshInterval) { _, _ in model.startPolling() }
                Text("Polls every 10 seconds while a build is in progress.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Notify when a production deployment finishes", isOn: $model.notifyOnDeploymentChange)
                Toggle("Launch at login", isOn: $model.launchAtLogin)
                if let error = model.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Updates") {
                if updater.isAvailable {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { updater.automaticallyChecks },
                        set: { updater.automaticallyChecks = $0 }))
                }
                HStack {
                    Text("Version \(Updater.currentVersion)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                }
                if !updater.isAvailable {
                    Text("Updates are off in development builds.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("About") {
                Text("Usage comes from Vercel's billing charges API (team scopes only), the same data as `vercel usage`. The menu bar gauge tracks the monthly credit, or the spend limit when no credit applies. Messages combine Vercel platform incidents, usage warnings, account alerts, and failed deployments for the selected project.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .modifier(ScrollContentHeightReader(height: $contentHeight))
        // A grouped Form is a scroll view underneath; it only scrolls when its frame is shorter than its
        // content. Fit the content when there's room, but never exceed the space above the Dock.
        .frame(width: 460, height: min(contentHeight > 0 ? contentHeight : Self.fallbackHeight, Self.maxHeight))
    }

    /// Assumed content height until the form reports its own (always on macOS 14); capped by `maxHeight`.
    private static let fallbackHeight: CGFloat = 1200

    /// The screen area clear of the menu bar and Dock, less room for the title bar and some breathing room.
    private static var maxHeight: CGFloat {
        (NSScreen.main?.visibleFrame.height ?? 800) - 48
    }

    private func saveToken() {
        let token = tokenField.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        model.saveToken(token)
        tokenField = ""
        tokenSaved = true
        Task {
            try? await Task.sleep(for: .seconds(3))
            tokenSaved = false
        }
    }
}

/// Reports the height of a scroll view's content (macOS 15+); leaves the binding untouched on macOS 14.
private struct ScrollContentHeightReader: ViewModifier {
    @Binding var height: CGFloat

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
            } action: { _, newHeight in
                height = newHeight
            }
        } else {
            content
        }
    }
}
