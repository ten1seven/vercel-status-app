import Foundation

/// Debug aid: `VercelStatus --dump-usage <dir>` writes the raw billing responses for the selected
/// team to files and exits. Uses the token already stored in the Keychain; the token itself is not written.
enum Diagnostics {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--dump-usage"), index + 1 < args.count else { return }
        let directory = URL(fileURLWithPath: args[index + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        guard let token = Keychain.readToken() else {
            print("No token in Keychain."); exit(1)
        }
        let teamId = UserDefaults.standard.string(forKey: "scopeId") ?? ""
        print("scope: \(teamId.isEmpty ? "(personal)" : teamId)")
        let api = VercelAPI(token: token)
        let now = Date()
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let semaphore = DispatchSemaphore(value: 0)
        Task {
            func dump(_ name: String, _ path: String, _ query: [String: String?]) async {
                do {
                    let data = try await api.getData(path, query: query)
                    try data.write(to: directory.appendingPathComponent(name))
                    print("\(name): \(data.count) bytes")
                } catch {
                    print("\(name): ERROR \(error)")
                }
            }
            await dump("teams.json", "/v2/teams", ["limit": "100"])
            await dump("user.json", "/v2/user", [:])
            if !teamId.isEmpty {
                await dump("commitments.jsonl", "/v1/billing/contract-commitments", ["teamId": teamId])
                await dump("charges-45d.jsonl", "/v1/billing/charges",
                           ["teamId": teamId, "from": iso.string(from: now.addingTimeInterval(-45 * 86_400)), "to": iso.string(from: now)])
            }
            semaphore.signal()
        }
        semaphore.wait()
        exit(0)
    }
}
