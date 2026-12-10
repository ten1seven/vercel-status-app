import SwiftUI

struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openURL) private var openURL
    @State private var contentHeight: CGFloat = 0

    static let width: CGFloat = 380
    static var maxContentHeight: CGFloat = 480

    private var accent: Color {
        CardTheme.accent(for: model.primaryMetric?.rawFraction ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            CardHairline()
            if model.hasToken {
                // A ScrollView inside a MenuBarExtra window gets no height proposal, so measure the
                // content and size the scroll view to it, capped so very long lists still scroll.
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        UsageSection()
                        CardHairline()
                        DeploymentSection()
                        CardHairline()
                        MessagesSection()
                    }
                    .padding(16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .frame(height: min(max(contentHeight, 1), Self.maxContentHeight))
            } else {
                onboarding
            }
            if let version = updater.availableVersion {
                CardHairline()
                updateBanner(version)
            }
            CardHairline()
            footer
        }
        .frame(width: Self.width)
        .background(CardBackground(accent: accent, glowRadius: 420, glowOpacity: 0.2))
        .environment(\.colorScheme, .dark)
        .foregroundStyle(CardTheme.primary)
        .tint(.white)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "triangle.fill")
                .font(.system(size: 17))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(model.hasToken ? model.scopeDisplayName : "Vercel Status")
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    if let plan = model.planName {
                        CardChip(plan)
                    }
                }
                HStack(spacing: 6) {
                    PlatformStatusDot(indicator: model.platformStatus?.status.indicator, size: 7)
                    Text(model.platformStatus?.status.description ?? "Checking platform status…")
                        .font(.system(size: 12))
                        .foregroundStyle(CardTheme.secondary)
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
                    Task { await model.refresh(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(CardTheme.secondary)
                }
                .buttonStyle(.borderless)
                .help(model.lastRefresh.map { "Updated \(Formatting.relativeString($0))" } ?? "Refresh")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var onboarding: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connect your Vercel account")
                    .font(.system(size: 15, weight: .semibold))
                Text("Create an access token at vercel.com/account/tokens and paste it into Settings. The token is stored in your Keychain.")
                    .font(.system(size: 12))
                    .foregroundStyle(CardTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Settings…") { showSettings() }
                        .keyboardShortcut(",")
                    Button("Create Token") { openURL(URL(string: "https://vercel.com/account/tokens")!) }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardPanel(cornerRadius: 16, padding: 16)
            if !model.messages.isEmpty {
                CardHairline()
                MessagesSection()
            }
        }
        .padding(16)
    }

    private func updateBanner(_ version: String) -> some View {
        Button { updater.checkForUpdates() } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(CardTheme.positive)
                Text("Version \(version) is available")
                Spacer()
                Text("Update…").foregroundStyle(CardTheme.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    private var footer: some View {
        HStack(spacing: 14) {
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
                    .font(.system(size: 10))
                    .foregroundStyle(CardTheme.tertiary)
            }
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(CardTheme.secondary)
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}

struct PlatformStatusDot: View {
    let indicator: String?
    var size: CGFloat = 10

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
            .frame(width: size, height: size)
            .help("Vercel platform status")
    }
}
