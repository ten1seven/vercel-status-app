import SwiftUI

struct DeploymentSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardLabel("Deployment")
                Spacer()
                if let repo = model.selectedProject?.repoDescription {
                    Text(repo)
                        .font(.system(size: 11))
                        .foregroundStyle(CardTheme.tertiary)
                        .lineLimit(1)
                }
            }

            if model.projects.isEmpty {
                Text(model.isRefreshing ? "Loading projects…" : "No projects found in this scope.")
                    .font(.system(size: 13))
                    .foregroundStyle(CardTheme.secondary)
            } else if let project = model.selectedProject {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(project.name)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                        if let framework = project.framework {
                            CardChip(framework)
                        }
                        Spacer()
                    }

                    if let deployment = model.latestProduction {
                        DeploymentRow(deployment: deployment, prominent: true)
                    } else {
                        Text(model.isRefreshing ? "Loading deployments…" : "No production deployment yet.")
                            .font(.system(size: 13))
                            .foregroundStyle(CardTheme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardPanel(cornerRadius: 16, padding: 14)

                let others = model.recentDeployments.filter { $0.uid != model.latestProduction?.uid }.prefix(4)
                if !others.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        CardLabel("Recent")
                        ForEach(Array(others)) { deployment in
                            DeploymentRow(deployment: deployment, prominent: false)
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
    }
}

struct DeploymentRow: View {
    @Environment(\.openURL) private var openURL
    let deployment: Deployment
    let prominent: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            StateDot(state: deployment.readyState)
                .padding(.top, prominent ? 5 : 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(deployment.readyState.title)
                        .font(.system(size: prominent ? 14 : 13, weight: prominent ? .semibold : .medium))
                    if let target = deployment.target {
                        Text(target)
                            .font(.system(size: 10))
                            .foregroundStyle(CardTheme.label)
                    }
                    if let branch = deployment.branch {
                        Text(branch)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(CardTheme.label)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(Formatting.relativeString(deployment.createdDate))
                        .font(.system(size: 10))
                        .foregroundStyle(CardTheme.tertiary)
                }
                if let message = deployment.commitMessage {
                    Text(message)
                        .font(.system(size: prominent ? 13 : 11))
                        .lineLimit(prominent ? 2 : 1)
                        .foregroundStyle(prominent ? CardTheme.emphasis : CardTheme.secondary)
                }
                if deployment.readyState == .error, let error = deployment.errorMessage, prominent {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .lineLimit(3)
                }
                HStack(spacing: 8) {
                    if let author = deployment.authorLogin {
                        Label(author, systemImage: "person")
                    }
                    if let duration = deployment.duration {
                        Label(Formatting.duration(duration), systemImage: deployment.readyState.isInProgress ? "timer" : "clock")
                            .monospacedDigit()
                    }
                    if let sha = deployment.shortSha {
                        Text(sha).monospaced()
                    }
                    Spacer()
                    if prominent {
                        if let url = deployment.deploymentURL {
                            Button("Visit") { openURL(url) }.underline()
                        }
                        if let inspector = deployment.inspectorURL {
                            Button("Inspect") { openURL(inspector) }.underline()
                        }
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(CardTheme.label)
                .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !prominent, let inspector = deployment.inspectorURL { openURL(inspector) }
        }
    }
}

struct StateDot: View {
    let state: DeploymentState

    var color: Color {
        switch state {
        case .ready: return .green
        case .building, .initializing, .queued: return .orange
        case .error: return .red
        case .canceled, .deleted, .unknown: return .gray
        case .blocked: return .purple
        }
    }

    var body: some View {
        ZStack {
            if state.isInProgress {
                Circle().stroke(color, lineWidth: 2).frame(width: 9, height: 9)
            } else {
                Circle().fill(color).frame(width: 9, height: 9)
            }
        }
        .frame(width: 10, height: 10)
    }
}
