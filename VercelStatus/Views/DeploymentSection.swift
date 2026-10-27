import SwiftUI

struct DeploymentSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Deployment", trailing: model.selectedProject?.repoDescription)

            if model.projects.isEmpty {
                Text(model.isRefreshing ? "Loading projects…" : "No projects found in this scope.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let project = model.selectedProject {
                HStack {
                    Text(project.name)
                        .font(.title3.weight(.semibold))
                    if let framework = project.framework {
                        Text(framework)
                            .font(.caption2)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                    Spacer()
                }

                if let deployment = model.latestProduction {
                    DeploymentRow(deployment: deployment, prominent: true)
                } else {
                    Text(model.isRefreshing ? "Loading deployments…" : "No production deployment yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                let others = model.recentDeployments.filter { $0.uid != model.latestProduction?.uid }.prefix(4)
                if !others.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recent")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        ForEach(Array(others)) { deployment in
                            DeploymentRow(deployment: deployment, prominent: false)
                        }
                    }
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
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(deployment.readyState.title)
                        .font(prominent ? .body.weight(.semibold) : .callout.weight(.medium))
                    if let target = deployment.target {
                        Text(target)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let branch = deployment.branch {
                        Text(branch)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(Formatting.relativeString(deployment.createdDate))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if let message = deployment.commitMessage {
                    Text(message)
                        .font(prominent ? .callout : .caption)
                        .lineLimit(prominent ? 2 : 1)
                        .foregroundStyle(prominent ? .primary : .secondary)
                }
                if deployment.readyState == .error, let error = deployment.errorMessage, prominent {
                    Text(error)
                        .font(.caption)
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
                            Button("Visit") { openURL(url) }
                        }
                        if let inspector = deployment.inspectorURL {
                            Button("Inspect") { openURL(inspector) }
                        }
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .buttonStyle(.link)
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
