import SwiftUI

enum Route: Hashable {
    case disinfection, medicine, dailyLog, flocks, productivity, sales
    case houses, storage, registration, settings, houseRegistration, flockList
    case storageFeed, storagePharmacy
    case sellRecords, disinfectionRecords
    case vaccinationRecords, treatmentRecords, medicineCalendar
    case dailyLogHouse(String)
    case medicineEvent(MedCalendarPrefill)

    var titleKey: String {
        switch self {
        case .disinfection, .disinfectionRecords: return "t_disinfection"
        case .medicine, .vaccinationRecords, .treatmentRecords, .medicineCalendar, .medicineEvent: return "t_medicine"
        case .dailyLog, .dailyLogHouse: return "t_daily"
        case .flocks: return "t_flocks"
        case .productivity: return "t_productivity"
        case .sales, .sellRecords: return "t_sales"
        case .houses: return "t_houses"
        case .storage: return "t_storage"
        case .registration: return "t_flocks"
        case .houseRegistration: return "t_houses"
        case .flockList: return "t_flocks"
        case .storageFeed, .storagePharmacy: return "t_storage"
        case .settings: return "settings"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @AppStorage("bfm.lang") private var lang = ""

    var body: some View {
        Group {
            switch app.stage {
            case .welcome: WelcomeView()
            case .login: LoginView()
            case .register: UserRegistrationView()
            case .pinLock: PinLoginView()
            case .securitySetup: SecuritySetupView()
            case .main: MainView()
            }
        }
        .id(lang)
        .animation(.easeInOut(duration: 0.15), value: app.stage)
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if !signedIn {
                Offline.wipe()
                store.clear()
                app.path = []
                if app.stage == .main || app.stage == .securitySetup { app.stage = .login }
            }
        }
    }
}

struct MainView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var toastMessage: String?
    @ObservedObject private var notifRouter = NotificationRouter.shared

    /// A tapped vaccination / treatment reminder opens its registration form directly.
    private func openPendingReminder() {
        if let route = notifRouter.pendingRoute {
            notifRouter.pendingRoute = nil
            app.path = [route]
            return
        }
        guard let plan = notifRouter.pending else { return }
        notifRouter.pending = nil
        app.path = [.medicineEvent(plan)]
    }

    var body: some View {
        NavigationStack(path: $app.path) {
            MenuView()
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                }
        }
        .safeAreaInset(edge: .top, spacing: 0) { OfflineBar() }
        .toast($toastMessage)
        .onReceive(NotificationCenter.default.publisher(for: Offline.synced)) { _ in
            Task { await store.load() }
        }
        .task {
            Offline.start()
            await store.api.flushQueue()
            if let notice = app.notice {
                toastMessage = notice
                app.notice = nil
            }
            app.guardSession(auth: auth)
            openPendingReminder()
            await store.load()
            await Reminders.refresh(api: store.api)
        }
        .onChange(of: notifRouter.pending) { _, _ in openPendingReminder() }
        .onChange(of: notifRouter.pendingRoute) { _, _ in openPendingReminder() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                app.guardSession(auth: auth)
                Task { await store.api.flushQueue() }
                Task { await Reminders.refresh(api: store.api) }
            }
        }
        .onChange(of: app.notice) { _, notice in
            if let notice {
                toastMessage = notice
                app.notice = nil
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .flocks:
            FlockOverviewView()
        case .settings:
            SettingsView()
        case .dailyLog:
            DailyLogView()
        case .dailyLogHouse(let house):
            DailyLogView(house: house)
        case .productivity:
            PremiumGate(feature: "PRODUCTIVITY", titleKey: "productivity") { ProductivityView() }
        case .houses:
            HouseListView()
        case .storage:
            StorageRegistrationView()
        case .storageFeed:
            StorageFeedOverviewView()
        case .storagePharmacy:
            StoragePharmacyHistoryView()
        case .medicine:
            MedicineRegistrationView()
        case .medicineEvent(let plan):
            MedicineRegistrationView(prefill: plan)
        case .vaccinationRecords:
            MedicineRecordsView(initialType: "vaccination")
        case .treatmentRecords:
            MedicineRecordsView(initialType: "treatment")
        case .medicineCalendar:
            MedicineCalendarView()
        case .disinfection:
            DisinfectionRegistrationView()
        case .disinfectionRecords:
            DisinfectionRecordsView()
        case .sales:
            SellRegistrationView()
        case .sellRecords:
            SellRecordsView()
        case .registration:
            FlockRegistrationView()
        case .houseRegistration:
            HouseRegistrationView()
        case .flockList:
            FlockListView()
        }
    }
}

struct ComingSoonView: View {
    let title: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "hammer")
                .font(.system(size: 40))
                .foregroundStyle(Theme.teal)
            Text(L.t("coming"))
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text(L.t("coming_sub"))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
