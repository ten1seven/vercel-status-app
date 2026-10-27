import SwiftUI

struct MessagesSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Messages", trailing: model.messages.isEmpty ? nil : "\(model.messages.count)")

            if model.messages.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("No incidents, alerts, or failed deployments.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(model.messages) { message in
                    MessageRow(message: message)
                }
            }

            if let status = model.platformStatus {
                let degraded = status.components.filter { $0.status != "operational" }
                if !degraded.isEmpty {
                    Text("Degraded: " + degraded.map(\.name).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct MessageRow: View {
    @Environment(\.openURL) private var openURL
    let message: StatusMessage

    var tint: Color {
        switch message.kind {
        case .incident: return .orange
        case .maintenance: return .blue
        case .account: return .purple
        case .deployment: return .red
        case .error: return .secondary
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: message.kind.symbol)
                .foregroundStyle(tint)
                .frame(width: 16)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(message.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(2)
                    Spacer()
                    if let date = message.date {
                        Text(Formatting.relativeString(date))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                if let detail = message.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let url = message.url { openURL(url) }
        }
        .help(message.url?.absoluteString ?? "")
    }
}
