import SwiftUI

enum Route: Hashable {
    case disinfection, medicine, dailyLog, flocks, productivity, sales
    case houses, storage, economy, reports, settings

    var titleKey: String {
        switch self {
        case .disinfection: return "t_disinfection"
        case .medicine: return "t_medicine"
        case .dailyLog: return "t_daily"
        case .flocks: return "t_flocks"
        case .productivity: return "t_productivity"
        case .sales: return "t_sales"
        case .houses: return "t_houses"
        case .storage: return "t_storage"
        case .economy: return "t_economy"
        case .reports: return "t_reports"
        case .settings: return "settings"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        Group {
            if auth.isSignedIn {
                MainView()
            } else {
                LoginView()
            }
        }
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if !signedIn { store.clear() }
        }
    }
}

struct MainView: View {
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        NavigationStack {
            HomeView()
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                }
        }
        .task {
            await store.load()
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
        case .productivity:
            ProductivityView()
        case .houses:
            HousesView()
        case .storage:
            StorageView()
        case .medicine:
            MedicineView()
        case .disinfection:
            DisinfectionView()
        case .sales:
            SalesView()
        case .economy:
            EconomyView()
        case .reports:
            ReportsView()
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
