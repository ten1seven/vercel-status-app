import SwiftUI

struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openURL) private var openURL
    @State private var contentHeight: CGFloat = 0

    static let maxContentHeight: CGFloat = 820

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if model.hasToken {
                // A ScrollView inside a MenuBarExtra window gets no height proposal, so measure the
                // content and size the scroll view to it, capped so very long lists still scroll.
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        UsageSection()
                        Divider()
                        DeploymentSection()
                        Divider()
                        MessagesSection()
                    }
                    .padding(14)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .frame(height: min(max(contentHeight, 1), Self.maxContentHeight))
            } else {
                onboarding
            }
            Divider()
            footer
        }
        .frame(width: 380)
    }

    private var header: some View {
        HStack(spacing: 10) {
            PlatformStatusDot(indicator: model.platformStatus?.status.indicator)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.hasToken ? model.scopeDisplayName : "Vercel Status")
                    .font(.headline)
                HStack(spacing: 6) {
                    if let plan = model.planName {
                        Text(plan)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                    Text(model.platformStatus?.status.description ?? "Checking platform status…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let error = model.lastError ?? model.usageError, !model.isRefreshing {
                Image(systemName: "wifi.exclamationmark")
                    .foregroundStyle(.orange)
                    .help("Last refresh failed: \(error)")
            }
            if model.isRefreshing {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help(model.lastRefresh.map { "Updated \(Formatting.relativeString($0))" } ?? "Refresh")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var onboarding: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect your Vercel account")
                .font(.headline)
            Text("Create an access token at vercel.com/account/tokens and paste it into Settings. The token is stored in your Keychain.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Settings…") { showSettings() }
                    .keyboardShortcut(",")
                Button("Create Token") { openURL(URL(string: "https://vercel.com/account/tokens")!) }
            }
            if !model.messages.isEmpty {
                Divider()
                MessagesSection()
            }
        }
        .padding(12)
    }

    private var footer: some View {
        HStack {
            Button { showSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
            }
            .keyboardShortcut(",")
            .help("Settings")
            .accessibilityLabel("Settings")
            Button("Dashboard") {
                let slug = model.selectedTeam?.slug ?? model.user?.username
                let url = slug.map { "https://vercel.com/\($0)" } ?? "https://vercel.com/dashboard"
                openURL(URL(string: url)!)
            }
            Spacer()
            if let last = model.lastRefresh {
                Text(Formatting.relativeString(last))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}

struct PlatformStatusDot: View {
    let indicator: String?

    var color: Color {
        switch indicator {
        case "none": return .green
        case "minor": return .yellow
        case "major": return .orange
        case "critical": return .red
        case "maintenance": return .blue
        default: return .gray
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 10, height: 10)
            .help("Vercel platform status")
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
