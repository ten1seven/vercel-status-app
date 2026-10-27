import Foundation

/// Vercel's public status page (Statuspage.io JSON API). No auth required.
struct StatusPageAPI {
    var summaryURL = URL(string: "https://www.vercel-status.com/api/v2/summary.json")!
    var session: URLSession = .shared

    func summary() async throws -> StatusPageSummary {
        var request = URLRequest(url: summaryURL)
        request.timeoutInterval = 15
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(StatusPageSummary.self, from: data)
    }
}
