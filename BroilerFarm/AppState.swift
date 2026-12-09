import SwiftUI

/// Where the user is in the Android start-up flow:
/// start screen -> sign in -> (PIN set-up) -> menu, or PIN lock on a later launch.
enum Stage {
    case welcome, login, register, pinLock, securitySetup, main
}

@MainActor
final class AppState: ObservableObject {
    @Published var stage: Stage = .welcome
    @Published var notice: String?
    /// Screens opened from the menu. It lives here so that changing the language (which rebuilds the
    /// whole tree) keeps the user on the Settings screen, like Android's activity recreation.
    @Published var path: [Route] = []

    private var lastGuardCheck: Date = .distantPast
    private var checking = false

    init(auth: AuthService) {
        // Android MainActivity: a user with a PIN goes straight to the PIN screen.
        if let uid = auth.session?.uid, PinStore.isEnabled(uid: uid) {
            stage = .pinLock
        } else {
            stage = .welcome
        }
    }

    /// Android SessionGuard: a revoked / disabled / deleted session sends the user back to sign-in.
    /// A missing network is not treated as a revoked session. At most once per 30 seconds.
    func guardSession(auth: AuthService) {
        guard auth.isSignedIn, !checking, Date().timeIntervalSince(lastGuardCheck) > 30 else { return }
        checking = true
        lastGuardCheck = Date()
        Task {
            do {
                _ = try await auth.validToken(force: true)
            } catch AuthFailure.wrongCredentials {
                // validToken already signed the user out
                notice = AL.t("logged_out")
                stage = .login
            } catch {
                // offline or a temporary error: keep the session
            }
            checking = false
        }
    }
}
