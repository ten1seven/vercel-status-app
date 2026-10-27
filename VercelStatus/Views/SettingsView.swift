import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var tokenField = ""
    @State private var tokenSaved = false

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

            Section("About") {
                Text("Usage comes from Vercel's billing charges API (team scopes only), the same data as `vercel usage`. The menu bar gauge tracks the monthly credit, or the spend limit when no credit applies. Messages combine Vercel platform incidents, usage warnings, account alerts, and failed deployments for the selected project.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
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
