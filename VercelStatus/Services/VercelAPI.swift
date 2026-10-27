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
        // Charge exports can run to tens of megabytes late in a cycle; allow more time than other calls.
        let data = try await getData("/v1/billing/charges",
                                     query: ["teamId": teamId, "from": iso.string(from: from), "to": iso.string(from: to)],
                                     timeout: 90)
        return decodeJSONL(FocusCharge.self, data)
    }

    /// Contract commitments (FOCUS JSONL). Documented as Enterprise-only, but may describe the Pro cycle too.
    func contractCommitments(teamId: String) async throws -> [ContractCommitment] {
        let data = try await getData("/v1/billing/contract-commitments", query: ["teamId": teamId])
        return decodeJSONL(ContractCommitment.self, data)
    }

    private func decodeJSONL<T: Decodable>(_ type: T.Type, _ data: Data) -> [T] {
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { line in
            line.isEmpty ? nil : try? decoder.decode(T.self, from: Data(line))
        }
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

    func getData(_ path: String, query: [String: String?], timeout: TimeInterval = 20) async throws -> Data {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        let items = query.compactMap { key, value -> URLQueryItem? in
            guard let value, !value.isEmpty else { return nil }
            return URLQueryItem(name: key, value: value)
        }
        if !items.isEmpty { components.queryItems = items.sorted { $0.name < $1.name } }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = timeout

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
