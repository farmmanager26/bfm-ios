import SwiftUI

@main
struct BroilerFarmApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var store: FarmStore

    init() {
        let auth = AuthService()
        let api = ApiClient(auth: auth)
        _auth = StateObject(wrappedValue: auth)
        _store = StateObject(wrappedValue: FarmStore(api: api))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(store)
                .tint(Theme.teal)
        }
    }
}
