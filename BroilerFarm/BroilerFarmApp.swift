import SwiftUI

@main
struct BroilerFarmApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var store: FarmStore
    @StateObject private var app: AppState

    init() {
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
        }
    }
}
