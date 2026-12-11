import SwiftUI

// MARK: - Data for the main menu (Android: MenuActivity.updateTopSummary / updateMenuStatus)

struct TodayHouse: Identifiable {
    let house: String
    let flockNo: Int
    let day: Int
    let birds: Int
    let morningDone: Bool
    let eveningDone: Bool
    let weightDeviationPct: Double?

    var id: String { house }
}

struct MenuSummary {
    var houseCount = 0
    var activeFlocks = 0
    var rows: [TodayHouse] = []
    var morningAll = false
    var eveningAll = false
    var housesWithoutLogToday = 0
    var weightDeviationPct: Double? = nil
}

@MainActor
func buildMenuSummary(_ store: FarmStore, now: Date = Date()) -> MenuSummary {
    var summary = MenuSummary()
    summary.houseCount = store.houses.count

    let today = Days.start(now)

    // The last active flock of every house.
    var lastByHouse: [String: Flock] = [:]
    // Flocks of houses that no longer exist (older data) are ignored.
    let liveFlocks = store.activeFlocks.filter { houseExists($0.house, in: store.houses) }
    for flock in liveFlocks {
        let key = flock.house.lowercased()
        if let current = lastByHouse[key], current.flockNo >= flock.flockNo { continue }
        lastByHouse[key] = flock
    }
    summary.activeFlocks = liveFlocks.count

    let ordered = lastByHouse.values.sorted { $0.house.localizedStandardCompare($1.house) == .orderedAscending }
    summary.morningAll = !ordered.isEmpty
    summary.eveningAll = !ordered.isEmpty

    var rows: [TodayHouse] = []
    for flock in ordered {
        let logs = store.logs(for: flock)
        let todayLogs = logs.filter { Days.start($0.date) == today }
        let morning = todayLogs.contains { $0.isMorning }
        let evening = todayLogs.contains { $0.isEvening }
        let delivery = Days.parseDelivery(flock.deliveryDate)
        let day = delivery.map { max(0, Days.between($0, today)) } ?? 0

        if !morning { summary.morningAll = false }
        if !evening { summary.eveningAll = false }
        if !morning && !evening { summary.housesWithoutLogToday += 1 }

        var deviation: Double? = nil
        if let weighed = logs.filter({ $0.weightG > 0 }).max(by: { $0.dateDayMillis < $1.dateDayMillis }) {
            let weighedDay = delivery.map { max(0, Days.between($0, weighed.date)) } ?? 0
            if let target = store.norm("weight", cross: flock.cross, day: weighedDay), target > 0 {
                deviation = (weighed.weightG - target) / target * 100
            }
        }

        rows.append(TodayHouse(
            house: flock.house,
            flockNo: flock.flockNo,
            day: day,
            birds: flock.currentBirdCount,
            morningDone: morning,
            eveningDone: evening,
            weightDeviationPct: deviation
        ))
    }
    summary.rows = rows

    let deviations = rows.compactMap { $0.weightDeviationPct }
    if !deviations.isEmpty { summary.weightDeviationPct = deviations.reduce(0, +) / Double(deviations.count) }
    return summary
}

private func spaced(_ value: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = " "
    f.usesGroupingSeparator = true
    return f.string(from: NSNumber(value: value)) ?? "\(value)"
}

private func parseServerDate(_ raw: String) -> Date? {
    if raw.isEmpty { return nil }
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFraction.date(from: raw) { return date }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: raw)
}

// MARK: - Menu

/// Android: menu_home.xml + MenuActivity.
struct MenuView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @StateObject private var layout = MenuLayoutStore()
    @State private var showMenuEditor = false

    private struct Tile: Identifiable {
        let route: Route
        let icon: String
        let title: String
        let subtitle: String
        let subtitleColor: Color
        var badge: Int? = nil
        var id: Route { route }
    }

    var body: some View {
        let summary = buildMenuSummary(store)

        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(spacing: 0) {
                    todayCard(summary)

                    if layout.isDefault {
                        sectionTitle(AL.t("daily_operations"))
                        tileRow(dailyTiles(summary))

                        sectionTitle(AL.t("flock_and_production"))
                        tileRow(productionTiles(summary))

                        sectionTitle(AL.t("managment"))
                        tileRow(managementTiles(summary))
                    } else {
                        customTiles(summary)
                    }

                    customizeButton
                }
                .padding(.bottom, 24)
            }
            .refreshable { await store.load() }
        }
        .sheet(isPresented: $showMenuEditor) {
            MenuEditorSheet(layout: layout, tiles: allTiles(summary).map {
                MenuTileInfo(key: String(describing: $0.route), title: $0.title, icon: $0.icon)
            })
        }
        .background(AT.screenBg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        // Renewals and unconfirmed purchases are delivered by StoreKit from now on.
        .task { SubscriptionStore.shared.startListening(store: store) }
    }

    // MARK: header

    private var userName: String {
        if let name = auth.session?.displayName, !name.trimmingCharacters(in: .whitespaces).isEmpty { return name }
        let email = auth.session?.email ?? ""
        let local = email.split(separator: "@").first.map(String.init) ?? ""
        return local.isEmpty ? AL.t("not_set") : local
    }

    private var farmName: String {
        let name = store.workspace?.name ?? ""
        return name.isEmpty ? AL.t("farm_name") : name
    }

    private var avatarLetter: String {
        let source = userName == AL.t("not_set") ? farmName : userName
        return source.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "F"
    }

    private var subscriptionBadge: String {
        guard let workspace = store.workspace else { return AL.t("subscription_free_badge") }
        if workspace.subscriptionStatus.uppercased() == "TRIAL", let end = parseServerDate(workspace.trialEndsAt), end > Date() {
            let days = max(1, Int(ceil(end.timeIntervalSinceNow / 86_400)))
            return AL.f("subscription_trial_badge", days)
        }
        switch workspace.plan.uppercased() {
        case "FARM_PREMIUM": return AL.t("subscription_farm_badge")
        case "PERSONAL_PREMIUM": return AL.t("subscription_personal_badge")
        default: return AL.t("subscription_free_badge")
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(avatarLetter)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(AT.tealText)
                .frame(width: 44, height: 44)
                .background(Circle().fill(AT.iconBg))

            VStack(alignment: .leading, spacing: 0) {
                Text(userName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.black)
                    .lineLimit(1)
                Text(farmName)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x777777))
                    .lineLimit(1)
                Text(subscriptionBadge)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(AT.tealText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AT.iconBg))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)

            NavigationLink(value: Route.settings) {
                AIcon(name: "ic_settings", size: 26)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(AL.t("cd_settings"))
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    // MARK: today card

    private func entryState(_ row: TodayHouse, eveningDue: Bool) -> Int {
        let missing = !row.morningDone || (eveningDue && !row.eveningDone)
        if !row.morningDone && !row.eveningDone { return 0 }
        return missing ? 1 : 2
    }

    @ViewBuilder
    private func todayCard(_ summary: MenuSummary) -> some View {
        if summary.houseCount == 0 && summary.rows.isEmpty {
            EmptyView()
        } else {
            let eveningDue = Calendar.current.component(.hour, from: Date()) >= 17
            let ordered = summary.rows.enumerated()
                .sorted { lhs, rhs in
                    let a = entryState(lhs.element, eveningDue: eveningDue)
                    let b = entryState(rhs.element, eveningDue: eveningDue)
                    return a != b ? a < b : lhs.offset < rhs.offset
                }
                .map { $0.element }

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(AL.f("menu_today_title", Days.shortDay(Date())))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AT.tealText)
                    Spacer()
                    if !summary.rows.isEmpty {
                        Text(AL.f("menu_chickens_count", spaced(summary.rows.reduce(0) { $0 + $1.birds })))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(AT.hint)
                    }
                }

                if summary.rows.isEmpty {
                    Text(AL.t("menu_today_none"))
                        .font(.system(size: 13))
                        .foregroundColor(Color(hex: 0x4B5563))
                        .padding(.top, 8)

                    NavigationLink(value: Route.registration) {
                        Text(AL.t("menu_today_register"))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AT.tealText))
                    }
                    .padding(.top, 8)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ordered) { row in
                                NavigationLink(value: Route.dailyLogHouse(row.house)) {
                                    houseCard(row, state: entryState(row, eveningDue: eveningDue))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF2FBF9)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xCFEAE5), lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    private func houseCard(_ row: TodayHouse, state: Int) -> some View {
        let fill: Color = state == 0 ? .white : (state == 1 ? Color(hex: 0xFFF7E3) : Color(hex: 0xEAF7EE))
        let stroke: Color = state == 0 ? AT.tileStroke : (state == 1 ? Color(hex: 0xF0D58A) : Color(hex: 0xA9DBB9))
        let morningLetter = String(AL.t("morning").prefix(1)).uppercased()
        let eveningLetter = String(AL.t("evening").prefix(1)).uppercased()

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                AIcon(name: "ic_poultry_house", size: 18)
                Text(AL.f("menu_today_house", row.house))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AT.text)
                    .lineLimit(1)
            }
            Text(AL.f("menu_today_flock_line", row.flockNo, row.day, spaced(row.birds)))
                .font(.system(size: 12))
                .foregroundColor(AT.hint)
                .lineLimit(1)
                .padding(.top, 2)
            HStack(spacing: 4) {
                dot(morningLetter, done: row.morningDone)
                dot(eveningLetter, done: row.eveningDone)
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minWidth: 156, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(stroke, lineWidth: 1))
    }

    private func dot(_ letter: String, done: Bool) -> some View {
        Text(letter)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(done ? .white : Color(hex: 0x9CA3AF))
            .frame(width: 20, height: 20)
            .background(Circle().fill(done ? Color(hex: 0x2E9E5B) : Color.white))
            .overlay(Circle().stroke(done ? Color.clear : Color(hex: 0xCBD5D3), lineWidth: 1))
    }

    // MARK: sections and tiles

    private func sectionTitle(_ text: String) -> some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(AT.tealText)
            Rectangle().fill(AT.divider).frame(height: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }

    private func tileRow(_ tiles: [Tile]) -> some View {
        HStack(spacing: 8) {
            ForEach(tiles) { tile in
                NavigationLink(value: tile.route) {
                    tileView(tile)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func allTiles(_ s: MenuSummary) -> [Tile] {
        dailyTiles(s) + productionTiles(s) + managementTiles(s)
    }

    /// The user's own order: only the tiles that are switched on, laid out in rows whose size follows their number.
    @ViewBuilder
    private func customTiles(_ s: MenuSummary) -> some View {
        let all = allTiles(s)
        let visible: [Tile] = layout.order.compactMap { key in
            guard layout.isVisible(key) else { return nil }
            return all.first { String(describing: $0.route) == key }
        }
        if visible.isEmpty {
            Text(PZ.t("p19_menu_all_hidden"))
                .font(.system(size: 13))
                .foregroundColor(AT.hint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 28)
        } else {
            // 1-2 tiles: one wide column; 3-4: two columns; more: three columns. The last row stretches.
            let columns = visible.count <= 2 ? 1 : (visible.count <= 4 ? 2 : 3)
            let height: CGFloat = columns == 1 ? 112 : (columns == 2 ? 140 : 128)
            let rows = stride(from: 0, to: visible.count, by: columns).map {
                Array(visible[$0..<min($0 + columns, visible.count)])
            }
            VStack(spacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        ForEach(row) { tile in
                            NavigationLink(value: tile.route) {
                                tileView(tile, height: height)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
        }
    }

    private var customizeButton: some View {
        Button {
            showMenuEditor = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                Text(PZ.t("p19_menu_customize"))
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(AT.tealText)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(Capsule().fill(AT.iconBg))
        }
        .buttonStyle(.plain)
        .padding(.top, 20)
    }

    private func tileView(_ tile: Tile, height: CGFloat = 128) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AIcon(name: tile.icon, size: 22)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(AT.iconBg))

            Text(tile.title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(AT.text)
                .lineLimit(2)
                .minimumScaleFactor(0.62)
                .allowsTightening(true)
                .multilineTextAlignment(.leading)
                .padding(.top, 10)

            Text(tile.subtitle)
                .font(.system(size: 10))
                .foregroundColor(tile.subtitleColor)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.leading)
                .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(AT.tileStroke, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if let badge = tile.badge {
                Text("\(badge)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AT.badge))
                    .padding(8)
            }
        }
    }

    private func dailyTiles(_ s: MenuSummary) -> [Tile] {
        var dailyLogSubtitle = AL.t("menu_daily_log_subtitle")
        var dailyLogColor = AT.grey
        if s.activeFlocks > 0 {
            let done = "\u{2714}"
            let open = "\u{2014}"
            dailyLogSubtitle = "\(AL.t("morning")) \(s.morningAll ? done : open) \u{00B7} \(AL.t("evening")) \(s.eveningAll ? done : open)"
            dailyLogColor = (s.morningAll && s.eveningAll) ? AT.green : AT.amber
        }
        let afternoon = Calendar.current.component(.hour, from: Date()) >= 12
        let badge = (afternoon && s.housesWithoutLogToday > 0) ? s.housesWithoutLogToday : nil

        return [
            Tile(route: .disinfection, icon: "ic_disinfection_menu", title: AL.t("disinfection"),
                 subtitle: AL.t("menu_disinfection_subtitle"), subtitleColor: AT.grey),
            Tile(route: .medicine, icon: "ic_medicine_menu", title: AL.t("medicine"),
                 subtitle: AL.t("menu_medicine_subtitle"), subtitleColor: AT.grey),
            Tile(route: .dailyLog, icon: "ic_daily_log", title: AL.t("daily_log"),
                 subtitle: dailyLogSubtitle, subtitleColor: dailyLogColor, badge: badge)
        ]
    }

    private func productionTiles(_ s: MenuSummary) -> [Tile] {
        var productivitySubtitle = AL.t("menu_productivity_subtitle")
        var productivityColor = AT.grey
        if let deviation = s.weightDeviationPct {
            let pct = Int(deviation.rounded())
            let signed = (pct > 0 ? "+" : "") + "\(pct) %"
            productivitySubtitle = AL.f("menu_weight_vs_norm", signed)
            productivityColor = (pct < 0 && abs(pct) >= 5) ? AT.amber : AT.green
        }
        return [
            Tile(route: .flocks, icon: "ic_flock_overview", title: AL.t("flock_overview"),
                 subtitle: AL.t("menu_flock_overview_subtitle"), subtitleColor: AT.grey),
            Tile(route: .productivity, icon: "ic_productivity", title: AL.t("productivity"),
                 subtitle: productivitySubtitle, subtitleColor: productivityColor),
            Tile(route: .sales, icon: "ic_sell", title: AL.t("sell"),
                 subtitle: AL.t("menu_sell_subtitle"), subtitleColor: AT.grey)
        ]
    }

    private func managementTiles(_ s: MenuSummary) -> [Tile] {
        [
            Tile(route: .houseRegistration, icon: "ic_poultry_house", title: AL.t("poultry_houses"),
                 subtitle: s.houseCount > 0 ? AL.f("menu_houses_count", s.houseCount) : AL.t("menu_poultry_houses_subtitle"),
                 subtitleColor: AT.grey),
            Tile(route: .registration, icon: "ic_registration",
                 title: AL.t("registration1").trimmingCharacters(in: .whitespaces),
                 subtitle: s.activeFlocks > 0 ? AL.f("menu_active_flocks", s.activeFlocks) : AL.t("menu_registration_subtitle"),
                 subtitleColor: AT.grey),
            Tile(route: .storage, icon: "ic_storage", title: AL.t("storage"),
                 subtitle: AL.t("menu_storage_subtitle"), subtitleColor: AT.grey)
        ]
    }
}
