import Foundation

struct VercelAPIError: LocalizedError, Hashable {
    let statusCode: Int
    let code: String?
    let message: String

    var errorDescription: String? {
        switch statusCode {
        case 401: return "Unauthorized. Check your Vercel token."
        case 403: return message.isEmpty ? "Forbidden (HTTP 403)." : message
        default: return message.isEmpty ? "HTTP \(statusCode)" : message
        }
    }
}

/// Thin client for the Vercel REST API (https://vercel.com/docs/rest-api).
struct VercelAPI {
    let token: String
    var baseURL = URL(string: "https://api.vercel.com")!
    var session: URLSession = .shared

    private struct ErrorEnvelope: Decodable {
        struct Inner: Decodable { let code: String?; let message: String? }
        let error: Inner?
    }

    // MARK: Endpoints

    func currentUser() async throws -> VercelUser {
        try await get(UserResponse.self, "/v2/user").user
    }

    func teams() async throws -> [Team] {
        try await get(TeamsResponse.self, "/v2/teams", query: ["limit": "100"]).teams
    }

    func projects(teamId: String?) async throws -> [Project] {
        try await get(ProjectsResponse.self, "/v10/projects",
                      query: ["limit": "100", "teamId": teamId]).projects
    }

    func deployments(projectId: String, teamId: String?, target: String? = nil, limit: Int = 10) async throws -> [Deployment] {
        try await get(DeploymentsResponse.self, "/v7/deployments",
                      query: ["projectId": projectId, "teamId": teamId, "target": target, "limit": String(limit)]).deployments
    }

    /// FOCUS-format billing charges (JSONL). Team-scoped; needs a role that can see billing.
    func charges(teamId: String, from: Date, to: Date) async throws -> [FocusCharge] {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let data = try await getData("/v1/billing/charges",
                                     query: ["teamId": teamId, "from": iso.string(from: from), "to": iso.string(from: to)])
        let decoder = JSONDecoder()
        var charges: [FocusCharge] = []
        for line in data.split(separator: UInt8(ascii: "\n")) where !line.isEmpty {
            if let charge = try? decoder.decode(FocusCharge.self, from: Data(line)) {
                charges.append(charge)
            }
        }
        return charges
    }

    // MARK: Transport

    private func get<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String?] = [:]) async throws -> T {
        let data = try await getData(path, query: query)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw VercelAPIError(statusCode: 200, code: "decode", message: "Could not decode \(path): \(error.localizedDescription)")
        }
    }

    private func getData(_ path: String, query: [String: String?]) async throws -> Data {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        let items = query.compactMap { key, value -> URLQueryItem? in
            guard let value, !value.isEmpty else { return nil }
            return URLQueryItem(name: key, value: value)
        }
        if !items.isEmpty { components.queryItems = items.sorted { $0.name < $1.name } }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw VercelAPIError(statusCode: 0, code: nil, message: "No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
            throw VercelAPIError(statusCode: http.statusCode,
                                 code: envelope?.error?.code,
                                 message: envelope?.error?.message ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode))
        }
        return data
    }
}
