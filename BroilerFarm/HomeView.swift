import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                TodayCard()
                section("daily", tiles: [.disinfection, .medicine, .dailyLog])
                section("production", tiles: [.flocks, .productivity, .sales])
                section("management", tiles: [.houses, .storage, .economy, .reports])
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await store.load() }
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 12) {
            Text(String(userName.prefix(1)).uppercased())
                .font(.title.weight(.heavy))
                .foregroundStyle(Theme.tealDeep)
                .frame(width: 56, height: 56)
                .background(Theme.tealSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(userName)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(store.workspace?.name ?? "")
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                if let chip = planChip {
                    Text(chip)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.tealDeep)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Theme.tealSoft)
                        .clipShape(Capsule())
                }
            }

            Spacer()

            NavigationLink(value: Route.settings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.teal)
                    .frame(width: 48, height: 48)
            }
        }
        .padding(.top, 8)
    }

    private var userName: String {
        let email = auth.session?.email ?? ""
        let name = email.split(separator: "@").first.map(String.init) ?? email
        return name.isEmpty ? "—" : name
    }

    private var planChip: String? {
        guard let workspace = store.workspace else { return nil }
        let base: String
        switch workspace.plan {
        case "FARM_PREMIUM": base = "Farm Premium"
        case "PERSONAL_PREMIUM": base = "Premium"
        case "FREE": base = "Free"
        default: base = workspace.plan.capitalized
        }
        if workspace.subscriptionStatus == "TRIAL" {
            return "\(base) Trial"
        }
        return base
    }

    // MARK: tiles

    private func section(_ titleKey: String, tiles: [Route]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(L.t(titleKey))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.tealDeep)
                Rectangle()
                    .fill(Color(hex: 0xCFE3E2))
                    .frame(height: 1.5)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(tiles, id: \.self) { route in
                    NavigationLink(value: route) {
                        TileView(route: route, subtitle: subtitle(route))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func subtitle(_ route: Route) -> String {
        switch route {
        case .disinfection: return L.t("s_disinfection")
        case .medicine: return L.t("s_medicine")
        case .dailyLog: return L.t("s_daily")
        case .flocks: return L.t("s_flocks")
        case .productivity: return L.t("s_productivity")
        case .sales: return L.t("s_sales")
        case .houses: return L.t("s_houses")
        case .storage: return L.t("s_storage")
        case .economy: return L.t("s_economy")
        case .reports: return L.t("s_reports")
        case .settings: return ""
        }
    }
}

struct TileView: View {
    let route: Route
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundStyle(Theme.teal)
                .frame(width: 48, height: 48)
                .background(Theme.tealSoft)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

            Spacer(minLength: 4)

            Text(L.t(route.titleKey))
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .card()
    }

    private var symbol: String {
        switch route {
        case .disinfection: return "checkmark.shield"
        case .medicine: return "pills"
        case .dailyLog: return "book"
        case .flocks: return "bird"
        case .productivity: return "chart.bar"
        case .sales: return "cart"
        case .houses: return "building.2"
        case .storage: return "shippingbox"
        case .economy: return "creditcard"
        case .reports: return "doc.text"
        case .settings: return "gearshape"
        }
    }
}

struct TodayCard: View {
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        let active = store.activeFlocks
        let birds = active.reduce(0) { $0 + $1.currentBirdCount }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L.f("today", Days.shortDay(Date())))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.tealDeep)
                Spacer()
                if !active.isEmpty {
                    Text(L.f("chickens", formatInt(birds)))
                        .font(.headline)
                        .foregroundStyle(Theme.muted)
                }
            }

            if active.isEmpty {
                Text(store.loading ? "…" : L.t("no_active"))
                    .foregroundStyle(Theme.muted)
            } else {
                ForEach(active) { flock in
                    HouseTodayCard(stats: store.stats(for: flock))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xEAF6F4))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: 0xCBE6E1), lineWidth: 1.5))
    }
}

struct HouseTodayCard: View {
    let stats: FlockStats

    private var attention: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return (!stats.morningToday && hour >= 12) || (!stats.eveningToday && hour >= 19)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "building.2")
                    .foregroundStyle(Theme.teal)
                Text(L.f("house", stats.flock.house))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.ink)
            }

            Text(L.f("flock_line", stats.flock.flockNo, stats.day, formatInt(stats.birdsNow)))
                .foregroundStyle(Theme.muted)

            HStack(spacing: 8) {
                dot("M", on: stats.morningToday)
                dot("E", on: stats.eveningToday)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(attention ? Theme.amberSoft : Color(hex: 0xE9F6EE))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(attention ? Color(hex: 0xF2DC9A) : Color(hex: 0xBFE3CF), lineWidth: 2)
        )
    }

    private func dot(_ letter: String, on: Bool) -> some View {
        Text(letter)
            .font(.footnote.weight(.heavy))
            .foregroundStyle(on ? Color.white : Theme.muted)
            .frame(width: 34, height: 34)
            .background(on ? Theme.green : Color.white)
            .clipShape(Circle())
            .overlay(Circle().stroke(on ? Theme.green : Theme.line, lineWidth: 1.5))
    }
}
