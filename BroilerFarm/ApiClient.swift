import Foundation

struct ApiError: LocalizedError {
    let status: Int
    let body: String
    /// What the user sees: a plain sentence. The HTTP code stays in brackets for support.
    var errorDescription: String? {
        if status == 401 { return PX.t("p20_load_session") + " (HTTP \(status))" }
        if status == 403 { return PG.t("pg_forbidden") + " (HTTP 403)" }
        if status == 0 || status >= 500 { return PX.t("p20_load_server") + " (HTTP \(status))" }
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = (obj["message"] as? String) ?? (obj["error"] as? String), !message.isEmpty {
            return message
        }
        return text.isEmpty ? "HTTP \(status)" : String(text.prefix(300))
    }
}

/// Talks to the same REST API as the website and the Android app.
final class ApiClient {
    private let auth: AuthService
    private(set) var workspaceId: String?

    init(auth: AuthService) {
        self.auth = auth
        Offline.attach(self)
    }

    func useWorkspace(_ id: String?) {
        workspaceId = id
    }

    func get<T: Decodable>(_ path: String, includeWorkspace: Bool = true) async throws -> T {
        let scope = includeWorkspace ? workspaceId : nil
        do {
            let data = try await rawSend("GET", path, body: nil, includeWorkspace: includeWorkspace)
            let value = try JSONDecoder().decode(T.self, from: data)
            OfflineCache.shared.save(data, workspace: scope, path: path)
            Offline.markOnline(true)
            if OfflineQueue.shared.count > 0 { Task { await self.flushQueue() } }
            return value
        } catch {
            // No connection: the copy saved at the last successful read (with the waiting writes added to it).
            guard Offline.isTransport(error), let saved = OfflineCache.shared.load(workspace: scope, path: path),
                  let value = try? JSONDecoder().decode(T.self, from: saved) else { throw error }
            Offline.markOnline(false)
            return value
        }
    }

    /// Public endpoint without a Firebase token (Android: lookupFarm during registration).
    func getPublic<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: Config.apiBase + path) else { throw ApiError(status: 0, body: "Bad URL") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ApiError(status: 0, body: "No response") }
        guard (200..<300).contains(http.statusCode) else {
            throw ApiError(status: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Sends a request and returns the raw response body. A write that cannot reach the server and is safe to repeat
    /// waits in the offline queue and is sent when the connection is back.
    @discardableResult
    func send(_ method: String, _ path: String, body: Data? = nil, includeWorkspace: Bool = true) async throws -> Data {
        if method == "GET" {
            return try await rawSend(method, path, body: body, includeWorkspace: includeWorkspace)
        }
        do {
            let data = try await rawSend(method, path, body: body, includeWorkspace: includeWorkspace)
            Offline.markOnline(true)
            if OfflineQueue.shared.count > 0 { Task { await self.flushQueue() } }
            return data
        } catch {
            guard let rule = OfflineRules.rule(method, path), Offline.isTransport(error, certainlyNotSent: rule.strict) else { throw error }
            Offline.enqueue(method: method, path: path, body: body, includeWorkspace: includeWorkspace,
                            workspaceId: workspaceId, rule: rule)
            return Data("{}".utf8)
        }
    }

    /// One request to the server, nothing queued and nothing saved.
    func rawSend(_ method: String, _ path: String, body: Data? = nil, includeWorkspace: Bool = true,
                 workspaceOverride: String? = nil) async throws -> Data {
        let token = try await auth.validToken()
        guard let url = URL(string: Config.apiBase + path) else { throw ApiError(status: 0, body: "Bad URL") }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if includeWorkspace, let workspace = workspaceOverride ?? workspaceId {
            request.setValue(workspace, forHTTPHeaderField: "X-Workspace-Id")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ApiError(status: 0, body: "No response") }
        guard (200..<300).contains(http.statusCode) else {
            throw ApiError(status: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    /// JSON helper for PUT / POST bodies.
    @discardableResult
    func sendJSON(_ method: String, _ path: String, _ object: [String: Any], includeWorkspace: Bool = true) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: object)
        return try await send(method, path, body: body, includeWorkspace: includeWorkspace)
    }
}
