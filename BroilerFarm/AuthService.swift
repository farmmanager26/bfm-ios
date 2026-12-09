import Foundation

struct AuthSession: Codable {
    var idToken: String
    var refreshToken: String
    var expiresAt: Date
    var uid: String
    var email: String
    /// Firebase displayName (the user name given at registration)
    var displayName: String? = nil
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
            email: (json["email"] as? String) ?? email,
            displayName: (json["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        ))
    }

    func signOut() {
        KeychainStore.delete(account: account)
        session = nil
    }

    /// Returns a valid ID token, refreshing it when it is about to expire
    /// (or always when `force` is true, like Android's getIdToken(true)).
    func validToken(force: Bool = false) async throws -> String {
        guard let current = session else { throw AuthFailure.wrongCredentials }
        if !force, current.expiresAt > Date().addingTimeInterval(120) { return current.idToken }

        let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
        let escaped = current.refreshToken.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? current.refreshToken
        request.httpBody = "grant_type=refresh_token&refresh_token=\(escaped)".data(using: .utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            // Offline or a temporary error: keep the session (like Android's SessionGuard).
            if current.expiresAt > Date() { return current.idToken }
            throw AuthFailure.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else { throw AuthFailure.network("No response") }
        guard http.statusCode == 200,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let idToken = json["id_token"] as? String else {
            // 4xx = the session was revoked, the account was disabled or deleted.
            if (400..<500).contains(http.statusCode) {
                signOut()
                throw AuthFailure.wrongCredentials
            }
            throw AuthFailure.network("HTTP \(http.statusCode)")
        }

        let seconds = Double((json["expires_in"] as? String) ?? "3600") ?? 3600
        var updated = current
        updated.idToken = idToken
        updated.refreshToken = (json["refresh_token"] as? String) ?? current.refreshToken
        updated.expiresAt = Date().addingTimeInterval(seconds)
        store(updated)
        return idToken
    }

    /// Android: firebaseUser.reload() + isEmailVerified.
    func isEmailVerified() async -> Bool {
        guard let token = try? await validToken(force: true) else { return false }
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["idToken": token])
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let users = json["users"] as? [[String: Any]],
              let first = users.first else { return false }
        if var current = session, let name = first["displayName"] as? String, !name.isEmpty, current.displayName != name {
            current.displayName = name
            store(current)
        }
        return (first["emailVerified"] as? Bool) ?? false
    }

    /// Android RegistrUser: createUserWithEmailAndPassword + updateProfile(displayName)
    /// + sendEmailVerification. The new session is NOT kept (Android signs out right after).
    func register(email: String, password: String, displayName: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = try await identityPost("accounts:signUp", [
            "email": cleanEmail,
            "password": password,
            "returnSecureToken": true
        ])
        guard let idToken = created["idToken"] as? String else { throw AuthFailure.network("Firebase user is missing") }
        _ = try await identityPost("accounts:update", [
            "idToken": idToken,
            "displayName": displayName,
            "returnSecureToken": false
        ])
        _ = try await identityPost("accounts:sendOobCode", [
            "requestType": "VERIFY_EMAIL",
            "idToken": idToken
        ])
    }

    func identityPost(_ action: String, _ body: [String: Any]) async throws -> [String: Any] {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/\(action)?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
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
            throw AuthFailure.network(AuthService.readable(message, status: http.statusCode))
        }
        return json
    }

    // MARK: account (Android: SettingsActivity password change / account deletion)

    /// Android: reauthenticate(EmailAuthProvider.getCredential(email, password)).
    func verifyPassword(_ password: String) async throws {
        guard let email = session?.email, !email.isEmpty else { throw AuthFailure.wrongCredentials }
        try await signIn(email: email, password: password)
    }

    /// Android: reauthenticate + updatePassword.
    func changePassword(old: String, new: String) async throws {
        try await verifyPassword(old)
        guard let token = session?.idToken else { throw AuthFailure.wrongCredentials }
        let json = try await identityPost("accounts:update", [
            "idToken": token,
            "password": new,
            "returnSecureToken": true
        ])
        if var current = session, let idToken = json["idToken"] as? String {
            current.idToken = idToken
            if let refresh = json["refreshToken"] as? String { current.refreshToken = refresh }
            let seconds = Double((json["expiresIn"] as? String) ?? "3600") ?? 3600
            current.expiresAt = Date().addingTimeInterval(seconds)
            store(current)
        }
    }

    /// Android: firebaseUser.delete() (the session is cleared afterwards by the caller).
    func deleteFirebaseUser() async throws {
        let token = try await validToken(force: true)
        _ = try await identityPost("accounts:delete", ["idToken": token])
    }

    /// Firebase REST codes -> the texts the Firebase Android SDK shows.
    private static func readable(_ code: String, status: Int) -> String {
        if code.hasPrefix("EMAIL_EXISTS") { return "The email address is already in use by another account." }
        if code.hasPrefix("WEAK_PASSWORD") { return "The given password is invalid. [ Password should be at least 6 characters ]" }
        if code.hasPrefix("INVALID_EMAIL") { return "The email address is badly formatted." }
        if code.hasPrefix("TOO_MANY_ATTEMPTS") { return "We have blocked all requests from this device due to unusual activity. Try again later." }
        return code.isEmpty ? "HTTP \(status)" : code
    }

    /// Android: FirebaseAuth.sendPasswordResetEmail.
    func sendPasswordReset(email: String) async throws {
        let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=\(Config.firebaseApiKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyKeyHeaders(&request)
        let body: [String: Any] = [
            "requestType": "PASSWORD_RESET",
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AuthFailure.network("No response") }
        guard http.statusCode == 200 else {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let message = ((json["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(http.statusCode)"
            throw AuthFailure.network(message)
        }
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
