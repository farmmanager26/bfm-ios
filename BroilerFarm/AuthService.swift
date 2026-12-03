import Foundation

struct AuthSession: Codable {
    var idToken: String
    var refreshToken: String
    var expiresAt: Date
    var uid: String
    var email: String
}

enum AuthFailure: Error {
    case wrongCredentials
    case network(String)
}

/// Firebase email + password sign-in over the public REST API (no SDK needed).
@MainActor
final class AuthService: ObservableObject {
    @Published private(set) var session: AuthSession?

    private let account = "firebase-session"

    init() {
        if let data = KeychainStore.load(account: account),
           let stored = try? JSONDecoder().decode(AuthSession.self, from: data) {
            session = stored
        }
    }

    var isSignedIn: Bool { session != nil }

    func signIn(email: String, password: String) async throws {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
        let body: [String: Any] = [
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password,
            "returnSecureToken": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AuthFailure.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else { throw AuthFailure.network("No response") }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        guard http.statusCode == 200 else {
            let message = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            if message.contains("INVALID") || message.contains("EMAIL_NOT_FOUND") || message.contains("PASSWORD") {
                throw AuthFailure.wrongCredentials
            }
            throw AuthFailure.network(message.isEmpty ? "HTTP \(http.statusCode)" : message)
        }

        guard let idToken = json["idToken"] as? String,
              let refreshToken = json["refreshToken"] as? String,
              let uid = json["localId"] as? String else {
            throw AuthFailure.network("Unexpected response")
        }

        let seconds = Double((json["expiresIn"] as? String) ?? "3600") ?? 3600
        store(AuthSession(
            idToken: idToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(seconds),
            uid: uid,
            email: (json["email"] as? String) ?? email
        ))
    }

    func signOut() {
        KeychainStore.delete(account: account)
        session = nil
    }

    /// Returns a valid ID token, refreshing it when it is about to expire.
    func validToken() async throws -> String {
        guard let current = session else { throw AuthFailure.wrongCredentials }
        if current.expiresAt > Date().addingTimeInterval(120) { return current.idToken }

        let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
        let escaped = current.refreshToken.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? current.refreshToken
        request.httpBody = "grant_type=refresh_token&refresh_token=\(escaped)".data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let idToken = json["id_token"] as? String else {
            signOut()
            throw AuthFailure.wrongCredentials
        }

        let seconds = Double((json["expires_in"] as? String) ?? "3600") ?? 3600
        var updated = current
        updated.idToken = idToken
        updated.refreshToken = (json["refresh_token"] as? String) ?? current.refreshToken
        updated.expiresAt = Date().addingTimeInterval(seconds)
        store(updated)
        return idToken
    }

    /// The Firebase key may be restricted to the website or to an iOS bundle id,
    /// so the request says it comes from both.
    private func applyKeyHeaders(_ request: inout URLRequest) {
        request.setValue("https://broiler-farm-manager.dk/", forHTTPHeaderField: "Referer")
        if let bundle = Bundle.main.bundleIdentifier {
            request.setValue(bundle, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
    }

    private func store(_ value: AuthSession) {
        session = value
        if let data = try? JSONEncoder().encode(value) {
            KeychainStore.save(data, account: account)
        }
    }
}
