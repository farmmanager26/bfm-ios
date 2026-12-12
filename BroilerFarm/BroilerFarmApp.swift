import SwiftUI
import UserNotifications

@main
struct BroilerFarmApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var store: FarmStore
    @StateObject private var app: AppState

    init() {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        let auth = AuthService()
        let api = ApiClient(auth: auth)
        _auth = StateObject(wrappedValue: auth)
        _store = StateObject(wrappedValue: FarmStore(api: api))
        _app = StateObject(wrappedValue: AppState(auth: auth))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(store)
                .environmentObject(app)
                .tint(AT.teal)
                // The Android-ported screens use fixed light colours (Android app is light-only).
                .preferredColorScheme(.light)
                .onAppear {
                    // Sheets, alerts and keyboards follow the same light look as the Android app.
                    for scene in UIApplication.shared.connectedScenes {
                        (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = .light }
                    }
                }
        }
    }
}
