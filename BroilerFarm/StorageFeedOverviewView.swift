import SwiftUI

// MARK: - Calculation (Android: StorageFeedOverviewActivity)

struct StFlockPeriod {
    let house: String
    let flockNo: Int
    let start: Int
    let end: Int?
    let status: String
}

struct StSiloUi: Identifiable {
    let no: String
    let capacity: Double
    let remaining: Double
    let feedType: String?
    let lastDelivery: Int?
    let daysLeft: Int?
    /// Feed written off in the Daily Log that was never delivered (kg).
    var overdrawn: Double = 0

    var id: String { no }
    var isEmpty: Bool { remaining < 0.05 }
    var percent: Double { capacity > 0 ? remaining * 100 / capacity : 0 }
}

struct StHouseStock: Identifiable {
    let houseId: Int
    let houseNo: String
    let flockNo: Int?
    let cycleDay: Int
    let silos: [StSiloUi]

    var id: String { houseNo }
    var total: Double { silos.reduce(0) { $0 + $1.remaining } }
}

struct StFeedRow: Identifiable {
    let feed: StFeed
    let flockLabel: String
    var id: Int { feed.clientFeedId }
}

enum StFeedCalc {
    static func latestFlocks(_ flocks: [Flock]) -> [Flock] {
        var map: [String: Flock] = [:]
        for f in flocks where !f.deleted {
            map["\(f.house.lowercased())|\(f.flockNo)"] = f
        }
        return Array(map.values)
    }

    static func startMillis(_ flock: Flock) -> Int {
        guard let d = Days.parseDelivery(flock.deliveryDate) else { return 0 }
        return DLDay.millis(d)
    }

    static func periods(houses: [String], flocks: [Flock], bundle: StorageBundle) -> [StFlockPeriod] {
        let latest = latestFlocks(flocks)
        var list: [StFlockPeriod] = []
        for house in houses {
            let mine = latest.filter { sameHouse($0.house, house) }.sorted { $0.flockNo < $1.flockNo }
            for f in mine {
                let finish = bundle.sales
                    .filter { sameHouse($0.houseNumber, house) && $0.flockNo == f.flockNo && $0.cycleFinished }
                    .map { $0.dateMillis }.max()
                list.append(StFlockPeriod(house: house, flockNo: f.flockNo, start: startMillis(f), end: finish, status: f.status))
            }
        }
        return list
    }

    /// Feed is delivered before the chicks arrive, so a flock's window starts after the previous one ended.
    static func flockLabel(house: String, day: Int, periods: [StFlockPeriod]) -> String {
        let ordered = periods.filter { sameHouse($0.house, house) }.sorted { $0.start < $1.start }
        for (index, period) in ordered.enumerated() {
            let previous = index > 0 ? ordered[index - 1] : nil
            let windowStart: Int
            if index == 0 {
                windowStart = Int.min
            } else if let end = previous?.end {
                windowStart = end + 1
            } else {
                windowStart = period.start
            }
            let windowEnd = period.end ?? Int.max
            if day >= windowStart && day <= windowEnd { return String(period.flockNo) }
        }
        return AL.t("placeholder_dash")
    }

    static func rows(bundle: StorageBundle, periods: [StFlockPeriod]) -> [StFeedRow] {
        bundle.feed
            .sorted { a, b in
                if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis > b.dateDayMillis }
                return a.clientFeedId > b.clientFeedId
            }
            .map { StFeedRow(feed: $0, flockLabel: flockLabel(house: $0.houseNumber, day: $0.dateDayMillis, periods: periods)) }
    }

    static func displayFeedType(_ raw: String) -> String { StCat.localizedFeedType(raw) }

    static func stock(houses: [House], flocks: [Flock], bundle: StorageBundle) -> [StHouseStock] {
        let today = DLDay.millis(Date())
        let dayMs = 86_400_000

        var seen = Set<String>()
        var unique: [House] = []
        for h in houses where !h.deleted {
            let n = h.houseNumber.trimmingCharacters(in: .whitespaces)
            if seen.insert(n.lowercased()).inserted { unique.append(h) }
        }
        unique.sort { a, b in
            let x = Int(a.houseNumber) ?? Int.max
            let y = Int(b.houseNumber) ?? Int.max
            if x != y { return x < y }
            return a.houseNumber < b.houseNumber
        }

        let latest = latestFlocks(flocks)
        return unique.map { h in
            let houseNo = h.houseNumber.trimmingCharacters(in: .whitespaces)
            let active = latest.filter { sameHouse($0.house, houseNo) && isActive($0) }.max { $0.flockNo < $1.flockNo }
            var cycleDay = 0
            if let active {
                let start = startMillis(active)
                if start > 0 {
                    cycleDay = max(0, (StFmt.nowMillis() - start) / dayMs)
                }
            }
            let caps = HouseSilos.map(h.silosInfo)
            let silos: [StSiloUi] = caps.keys
                .compactMap { Int($0) }
                .sorted()
                .map { String($0) }
                .map { siloNo in
                    let capacity = caps[siloNo] ?? 0
                    let income = bundle.delivered(house: houseNo, silo: siloNo, to: today)
                    let consumed = bundle.consumed(house: houseNo, silo: siloNo, to: today)
                    var remaining = max(0, income - consumed)
                    var overdrawn = max(0, consumed - income)
                    let latestDelivery = bundle.feed
                        .filter { sameHouse($0.houseNumber, houseNo) && $0.siloNo == siloNo }
                        .max { a, b in
                            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis < b.dateDayMillis }
                            return a.clientFeedId < b.clientFeedId
                        }

                    // Stock / average daily use over the last 3 full days (at least 2 days with use).
                    var daysLeft: Int? = nil
                    if active != nil && remaining >= 0.05 {
                        let yesterday = today - dayMs
                        let c0 = bundle.consumed(house: houseNo, silo: siloNo, to: yesterday)
                        let c1 = bundle.consumed(house: houseNo, silo: siloNo, to: yesterday - dayMs)
                        let c2 = bundle.consumed(house: houseNo, silo: siloNo, to: yesterday - 2 * dayMs)
                        let c3 = bundle.consumed(house: houseNo, silo: siloNo, to: yesterday - 3 * dayMs)
                        let used = [c0 - c1, c1 - c2, c2 - c3].filter { $0 > 0 }
                        if used.count >= 2 {
                            let avg = used.reduce(0, +) / Double(used.count)
                            if avg > 0 { daysLeft = min(99, max(0, Int(remaining / avg))) }
                        }
                    }

                    // The server's number wins when it answered (one formula for every app).
                    if let server = bundle.siloServer[StSiloServer.key(house: houseNo, silo: siloNo)] {
                        remaining = server.contentKg
                        overdrawn = server.overdrawnKg
                        if active != nil { daysLeft = server.daysLeft }
                    }

                    let type = latestDelivery.map { displayFeedType($0.feedType) }.flatMap { $0.isEmpty ? nil : $0 }
                    return StSiloUi(no: siloNo, capacity: capacity, remaining: remaining, feedType: type,
                                    lastDelivery: latestDelivery?.dateDayMillis, daysLeft: daysLeft, overdrawn: overdrawn)
                }
            return StHouseStock(houseId: h.clientHouseId, houseNo: houseNo, flockNo: active?.flockNo,
                                cycleDay: cycleDay, silos: silos)
        }
    }

    static func isFinished(_ status: String) -> Bool {
        let v = status.trimmingCharacters(in: .whitespaces)
        return v.caseInsensitiveCompare("Finished") == .orderedSame
            || v.caseInsensitiveCompare(AL.t("status_finished")) == .orderedSame
    }

    /// Android: editCapacityProblem. Lowering a quantity is always allowed.
    static func editProblem(item: StFeed, newQty: Double, houses: [House], bundle: StorageBundle) -> String? {
        guard let house = houses.first(where: { sameHouse($0.houseNumber, item.houseNumber) }),
              let capacity = HouseSilos.map(house.silosInfo)[item.siloNo] else { return nil }
        let today = DLDay.millis(Date())
        if item.dateDayMillis > today { return nil }
        let income = bundle.delivered(house: item.houseNumber, silo: item.siloNo, to: today)
        let consumed = bundle.consumed(house: item.houseNumber, silo: item.siloNo, to: today)
        let after = income - consumed - item.quantityKg + newQty
        if after <= capacity + 0.001 { return nil }
        return AL.f("storage_edit_over_capacity", String(Int(newQty.rounded())), item.siloNo,
                    String(Int(capacity.rounded())), String(Int(after.rounded())))
    }
}

// MARK: - Edit / delete a delivery (Android: showEditDialogById)

struct FeedEditAlerts: ViewModifier {
    @EnvironmentObject private var store: FarmStore
    @Binding var item: StFeed?
    let bundle: StorageBundle
    let toast: (String) -> Void
    let onChanged: () async -> Void

    @State private var text = ""
    @State private var rejected: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: item?.clientFeedId) { _, _ in
                if let item { text = DLNum.input(item.quantityKg) }
            }
            .alert(StX.t("edit_qty_title"),
                   isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
                   presenting: item) { target in
                TextField(AL.t("feed_quantity_kg"), text: $text)
                    .keyboardType(.decimalPad)
                Button(AL.t("save_button")) { Task { await save(target) } }
                Button(AL.t("delete_button"), role: .destructive) { Task { await remove(target) } }
                Button(AL.t("cancel"), role: .cancel) {}
            } message: { target in
                Text("\(target.houseNumber) · №\(target.siloNo) · \(StFmt.day(target.dateDayMillis))")
            }
            .alert(AL.t("storage_rejected_title"),
                   isPresented: Binding(get: { rejected != nil }, set: { if !$0 { rejected = nil } })) {
                Button(AL.t("ok"), role: .cancel) {}
            } message: {
                Text(rejected ?? "")
            }
    }

    private func save(_ target: StFeed) async {
        guard let newQty = DLNum.parseDouble(text), newQty > 0 else {
            toast(AL.t("value_range_error"))
            return
        }
        if newQty > target.quantityKg,
           let problem = StFeedCalc.editProblem(item: target, newQty: newQty, houses: store.houses, bundle: bundle) {
            toast(problem)
            return
        }
        do {
            try await store.api.sendJSON("PUT", "/api/storage/feed", target.body(quantity: newQty, updatedAt: StFmt.nowMillis()))
            toast(AL.t("storage_edit_synced"))
        } catch {
            rejected = StFmt.reason(error)
        }
        await onChanged()
    }

    private func remove(_ target: StFeed) async {
        do {
            try await store.api.send("DELETE", "/api/storage/feed/\(target.clientFeedId)")
            toast(AL.t("storage_delete_synced"))
        } catch {
            toast(AL.f("error_with_message", StFmt.reason(error)))
        }
        await onChanged()
    }
}

extension View {
    func feedEditAlerts(item: Binding<StFeed?>, bundle: StorageBundle,
                        toast: @escaping (String) -> Void,
                        onChanged: @escaping () async -> Void) -> some View {
        modifier(FeedEditAlerts(item: item, bundle: bundle, toast: toast, onChanged: onChanged))
    }
}

// MARK: - Deliveries table (Android: TableLayout with header, body, footer)

struct StFeedTable: View {
    let rows: [StFeedRow]
    let showLocation: Bool
    let onTap: (StFeed) -> Void

    private struct Column {
        let title: String
        let minWidth: CGFloat
        let footer: String
        let value: (StFeedRow) -> String
    }

    private var totalQty: Double { rows.reduce(0) { $0 + $1.feed.quantityKg } }

    private var columns: [Column] {
        var list: [Column] = []
        list.append(Column(title: AL.t("date"), minWidth: 72, footer: "") { StFmt.day($0.feed.dateDayMillis) })
        if showLocation {
            list.append(Column(title: AL.t("house"), minWidth: 64, footer: "") { $0.feed.houseNumber })
            list.append(Column(title: AL.t("flock"), minWidth: 56, footer: "") { $0.flockLabel })
        }
        list.append(Column(title: AL.t("feed_type"), minWidth: 90, footer: "") { StFeedCalc.displayFeedType($0.feed.feedType) })
        list.append(Column(title: AL.t("silo_no"), minWidth: 64, footer: "") { $0.feed.siloNo })
        list.append(Column(title: AL.t("feed_quantity_kg"), minWidth: 80, footer: StFmt.qty(totalQty)) { StFmt.qty($0.feed.quantityKg) })
        let supplierTitle = AL.t("feed_supplier_name").components(separatedBy: "(").first?
            .trimmingCharacters(in: .whitespaces) ?? AL.t("feed_supplier_name")
        list.append(Column(title: supplierTitle, minWidth: 110, footer: "") { $0.feed.supplierName })
        return list
    }

    private func textWidth(_ text: String, size: CGFloat, bold: Bool) -> CGFloat {
        let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func widths(_ cols: [Column]) -> [CGFloat] {
        var result: [CGFloat] = cols.map { col in
            let headerWord = col.title.components(separatedBy: " ").map { textWidth($0, size: 12, bold: true) }.max() ?? 0
            let content = max(rows.map { textWidth(col.value($0), size: 13, bold: false) }.max() ?? 0,
                              textWidth(col.footer, size: 13, bold: true))
            return max(col.minWidth, min(max(headerWord, content) + 16, 240))
        }
        let available = UIScreen.main.bounds.width - 24
        let total = result.reduce(0, +)
        if total > 0 && total < available {
            let scale = available / total
            result = result.map { floor($0 * scale) }
        }
        return result
    }

    var body: some View {
        let cols = columns
        let w = widths(cols)
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(cols.indices, id: \.self) { i in
                        Text(cols[i].title)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(MC.save)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 10)
                            .frame(width: w[i], alignment: .leading)
                    }
                }
                .background(MC.addFill)

                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    Button { onTap(row.feed) } label: {
                        HStack(spacing: 0) {
                            ForEach(cols.indices, id: \.self) { i in
                                Text(cols[i].value(row))
                                    .font(.system(size: 13))
                                    .foregroundColor(MC.text)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 10)
                                    .frame(width: w[i], alignment: .leading)
                            }
                        }
                        .background(index % 2 == 0 ? Color.white : Color(hex: 0xF4F8F7))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 0) {
                    ForEach(cols.indices, id: \.self) { i in
                        Text(i == 0 ? AL.t("history_total_label") : cols[i].footer)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(MC.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 10)
                            .frame(width: w[i], alignment: .leading)
                    }
                }
                .background(MC.addFill)
            }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))
    }
}

/// "Starter: 1 000 · Grower: 500 · Total: 1 500 kg"
func stFeedSummary(_ rows: [StFeedRow]) -> String {
    var order: [String] = []
    var sums: [String: Double] = [:]
    var names: [String: String] = [:]
    var total = 0.0
    for r in rows {
        total += r.feed.quantityKg
        let name = StFeedCalc.displayFeedType(r.feed.feedType)
        if name.isEmpty { continue }
        let key = name.lowercased()
        if sums[key] == nil { order.append(key); names[key] = name }
        sums[key, default: 0] += r.feed.quantityKg
    }
    var parts = order.map { "\(names[$0] ?? $0): \(StFmt.qty(sums[$0] ?? 0))" }
    parts.append("\(AL.t("history_total_label")): \(StFmt.qty(total)) \(AL.t("unit_kg"))")
    return parts.joined(separator: " · ")
}

// MARK: - Screen

struct StorageFeedOverviewView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = StorageBundle()
    @State private var houseFilter: String?
    @State private var flockFilter: String?
    @State private var from: Date?
    @State private var to: Date?
    @State private var silosExpanded = false

    @State private var showPeriod = false
    @State private var draftFrom = Date()
    @State private var draftTo = Date()
    @State private var showHelp = false
    @State private var toastMessage: String?
    @State private var editing: StFeed?
    @State private var houseSheet: String?
    @State private var editHouseId: Int?

    // MARK: derived

    private var houseNumbers: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for h in store.houses where !h.deleted {
            let n = h.houseNumber.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { list.append(n) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max
            let y = Int(b) ?? Int.max
            if x != y { return x < y }
            return a < b
        }
    }

    private var flockNumbers: [String] {
        guard let houseFilter else { return [] }
        let nos = Set(StFeedCalc.latestFlocks(store.flocks).filter { sameHouse($0.house, houseFilter) }.map { $0.flockNo })
        return nos.sorted(by: >).map { String($0) }
    }

    private var filterActive: Bool { houseFilter != nil || flockFilter != nil || from != nil || to != nil }

    private var stock: [StHouseStock] {
        StFeedCalc.stock(houses: store.houses, flocks: store.flocks, bundle: bundle)
    }

    private var periods: [StFlockPeriod] {
        var houses = Set(bundle.feed.map { $0.houseNumber })
        if let houseFilter { houses.insert(houseFilter) }
        return StFeedCalc.periods(houses: Array(houses), flocks: store.flocks, bundle: bundle)
    }

    private var selectedPeriod: StFlockPeriod? {
        guard let houseFilter, let flockFilter else { return nil }
        return periods.first { sameHouse($0.house, houseFilter) && String($0.flockNo) == flockFilter }
    }

    private var filteredRows: [StFeedRow] {
        let all = StFeedCalc.rows(bundle: bundle, periods: periods)
        let period = selectedPeriod
        let fromMillis = from.map { DLDay.millis($0) }
        let toMillis = to.map { DLDay.millis($0) }
        return all.filter { row in
            let houseOk = houseFilter == nil || sameHouse(row.feed.houseNumber, houseFilter ?? "")
            let flockOk: Bool
            if flockFilter == nil {
                flockOk = true
            } else if let period {
                flockOk = sameHouse(row.feed.houseNumber, period.house) && row.flockLabel == String(period.flockNo)
            } else {
                flockOk = false
            }
            let fromOk = fromMillis.map { row.feed.dateDayMillis >= $0 } ?? true
            let toOk = toMillis.map { row.feed.dateDayMillis <= $0 } ?? true
            return houseOk && flockOk && fromOk && toOk
        }
    }

    private var periodText: String {
        if from == nil && to == nil { return "" }
        let a = from.map { DLDay.format($0, "dd.MM.yy") } ?? "…"
        let b = to.map { DLDay.format($0, "dd.MM.yy") } ?? "…"
        return "\(a) – \(b)"
    }

    private func levelColor(_ percent: Double) -> Color {
        if percent >= 30 { return Color(hex: 0x16A34A) }
        if percent >= 10 { return Color(hex: 0xD97706) }
        return Color(hex: 0xDC2626)
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("view_storage_feed"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    filterCard
                    siloSection
                    if filterActive { incomeSection }
                    if !filterActive && !stock.flatMap({ $0.silos }).isEmpty {
                        Text(AL.t("feed_ov_hint2"))
                            .font(.system(size: 12))
                            .foregroundColor(MC.sub)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .refreshable { await reload(full: true) }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await reload(full: false) }
        .navigationDestination(item: $houseSheet) { house in
            StorageHouseFeedView(house: house)
        }
        .navigationDestination(item: $editHouseId) { id in
            HouseRegistrationView(editId: id)
        }
        .sheet(isPresented: $showPeriod) { periodSheet }
        .alert(AL.t("feed_stock_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("feed_ov_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .feedEditAlerts(item: $editing, bundle: bundle, toast: { toastMessage = $0 }) {
            await reload(full: false)
        }
    }

    // MARK: filters

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                StLabeled(label: AL.t("house")) {
                    StPicker(placeholder: AL.t("all"), value: houseFilter ?? AL.t("all"),
                             options: [AL.t("all")] + houseNumbers) { picked in
                        houseFilter = picked == AL.t("all") ? nil : picked
                        flockFilter = nil
                        silosExpanded = false
                    }
                }
                StLabeled(label: AL.t("flock")) {
                    StPicker(placeholder: AL.t("all"), value: flockFilter ?? AL.t("all"),
                             options: [AL.t("all")] + flockNumbers) { picked in
                        flockFilter = picked == AL.t("all") ? nil : picked
                    }
                }
                StLabeled(label: AL.t("feed_period_hint")) {
                    Button {
                        draftFrom = from ?? Date()
                        draftTo = to ?? Date()
                        showPeriod = true
                    } label: {
                        StFieldBox(value: periodText, placeholder: AL.t("feed_period_hint"), icon: "ic_calendar")
                    }
                }
            }
            if filterActive {
                Button {
                    houseFilter = nil
                    flockFilter = nil
                    from = nil
                    to = nil
                    silosExpanded = false
                } label: {
                    Text("\u{2715} " + AL.t("reset"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AT.tealText)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))
    }

    private var periodSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(AL.t("feed_period_hint"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
            DatePicker(StX.t("period_from"), selection: $draftFrom, displayedComponents: .date)
                .tint(MC.teal)
            DatePicker(StX.t("period_to"), selection: $draftTo, in: draftFrom..., displayedComponents: .date)
                .tint(MC.teal)
            HStack(spacing: 12) {
                Button {
                    from = nil
                    to = nil
                    showPeriod = false
                } label: {
                    Text(AL.t("reset"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AT.tealText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                }
                Button {
                    from = draftFrom
                    to = draftTo
                    showPeriod = false
                } label: {
                    Text(AL.t("apply"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationDetents([.medium])
    }

    // MARK: silos (Android: renderSilos)

    @ViewBuilder
    private var siloSection: some View {
        let all = stock
        let allSilos = all.flatMap { $0.silos }
        let houseMode = houseFilter != nil
        if houseMode, let period = selectedPeriod, StFeedCalc.isFinished(period.status) {
            EmptyView()
        } else if !filterActive {
            if allSilos.isEmpty && bundle.feed.isEmpty {
                if bundle.loaded { nothingRegisteredCard(all) }
            } else {
                if !allSilos.isEmpty {
                    let empty = allSilos.filter { $0.isEmpty }.count
                    let low = allSilos.filter { !$0.isEmpty && $0.percent < 30 }.count
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AL.f("feed_ov_total", StFmt.qty(allSilos.reduce(0) { $0 + $1.remaining })))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(MC.text)
                        Text(AL.f("feed_ov_counts", allSilos.count, empty, low))
                            .font(.system(size: 12))
                            .foregroundColor(MC.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(all) { houseCard($0) }
                if !allSilos.isEmpty && bundle.feed.isEmpty { noFeedBanner }
            }
        } else if houseMode {
            if let h = all.first(where: { sameHouse($0.houseNo, houseFilter ?? "") }) {
                houseCard(h)
            }
        } else if !allSilos.isEmpty {
            collapsedRow(allSilos)
            if silosExpanded { ForEach(all) { houseCard($0) } }
        }
    }

    private func collapsedRow(_ allSilos: [StSiloUi]) -> some View {
        Button { silosExpanded.toggle() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(AL.f("feed_ov_collapsed_title", allSilos.count))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(MC.text)
                    Text(AL.f("feed_ov_collapsed_sub", StFmt.qty(allSilos.reduce(0) { $0 + $1.remaining }),
                              allSilos.filter { $0.isEmpty }.count))
                        .font(.system(size: 12))
                        .foregroundColor(MC.sub)
                }
                Spacer()
                Text(AL.t(silosExpanded ? "feed_ov_hide" : "feed_ov_show"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(AT.tealText)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func houseCard(_ h: StHouseStock) -> some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(h.flockNo != nil ? Color(hex: 0x16A34A) : Color(hex: 0x9AA5A1))
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.flockNo != nil ? AL.f("feed_ov_house_flock", h.houseNo, h.flockNo ?? 0)
                                          : AL.f("feed_ov_house_only", h.houseNo))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(MC.text)
                    Text(h.silos.isEmpty ? AL.t("feed_ov_sub_nosilo")
                         : (h.flockNo != nil ? AL.f("feed_ov_sub_active", h.cycleDay) : AL.t("feed_ov_sub_none")))
                        .font(.system(size: 12))
                        .foregroundColor(MC.sub)
                }
                Spacer(minLength: 8)
                Text(h.silos.isEmpty ? "\u{2014}" : "\(StFmt.qty(h.total)) \(AL.t("unit_kg"))")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(AT.tealText)
            }
            if h.silos.isEmpty {
                Text(AL.t("feed_ov_c_text"))
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: 0x5F6368))
                    .padding(.top, 8)
                Button { editHouseId = h.houseId } label: {
                    Text(AL.t("feed_ov_c_btn"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AT.tealText)
                        .padding(.vertical, 8)
                }
            } else {
                ForEach(h.silos) { siloRow($0) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))

        return Group {
            if h.silos.isEmpty {
                content
            } else {
                Button { houseSheet = h.houseNo } label: { content }
                    .buttonStyle(.plain)
            }
        }
    }

    private func siloRow(_ s: StSiloUi) -> some View {
        let pct = min(100, max(0, s.percent))
        let color = s.isEmpty ? Color(hex: 0x6B7280) : levelColor(pct)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AL.f("silo_label_storage", s.no))
                    .font(.system(size: 14))
                    .foregroundColor(MC.text)
                Spacer()
                Text(s.isEmpty ? AL.t("feed_ov_empty_chip") : "\(Int(pct.rounded()))%")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0xE5EBEA))
                    Capsule()
                        .fill(s.isEmpty ? Color(hex: 0xC9D3D0) : color)
                        .frame(width: s.isEmpty ? 0 : geo.size.width * CGFloat(pct / 100))
                }
            }
            .frame(height: 10)
            .padding(.top, 6)
            HStack(alignment: .center) {
                Text(leftText(s))
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0x4B5563))
                Spacer(minLength: 8)
                if s.isEmpty && s.overdrawn >= 0.05 {
                    // More feed was written off than was ever delivered: say so, do not hide it.
                    Text(AL.f("feed_ov_overdrawn", StFmt.qty(s.overdrawn)))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xDC2626))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: 0xDC2626).opacity(0.15)))
                } else if s.isEmpty {
                    Text(s.lastDelivery.map { AL.f("feed_ov_last_delivery", StFmt.day($0)) } ?? AL.t("feed_ov_never"))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x6B7280))
                } else if let days = s.daysLeft {
                    Text(AL.f("feed_ov_days", days))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(color.opacity(0.15)))
                }
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 8)
    }

    private func leftText(_ s: StSiloUi) -> String {
        if s.isEmpty { return AL.f("feed_ov_silo_of", StFmt.qty(0), StFmt.qty(s.capacity)) }
        if let type = s.feedType {
            return AL.f("feed_ov_silo_of_type", StFmt.qty(s.remaining), StFmt.qty(s.capacity), type)
        }
        return AL.f("feed_ov_silo_of", StFmt.qty(s.remaining), StFmt.qty(s.capacity))
    }

    private var noFeedBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AL.t("feed_ov_b_text"))
                .font(.system(size: 13))
                .foregroundColor(MC.text)
            NavigationLink(value: Route.storage) {
                Text(AL.t("feed_ov_b_btn"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xFEF3C7)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MC.summaryStroke, lineWidth: 1))
    }

    private func nothingRegisteredCard(_ all: [StHouseStock]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(AL.t("feed_ov_a_title"))
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(MC.text)
            Text(AL.t("feed_ov_a_body"))
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
            if let first = all.first {
                Button { editHouseId = first.houseId } label: {
                    Text(AL.t("feed_ov_a_house_edit"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
                .padding(.top, 4)
            } else {
                NavigationLink(value: Route.houseRegistration) {
                    Text(AL.t("feed_ov_a_house"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
                .padding(.top, 4)
            }
            NavigationLink(value: Route.storage) {
                Text(AL.t("feed_ov_a_feed"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AT.tealText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))
    }

    // MARK: deliveries table

    @ViewBuilder
    private var incomeSection: some View {
        let rows = filteredRows
        Text(AL.t("feed_income"))
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(MC.text)
        if rows.isEmpty {
            Text(AL.t("no_records"))
                .font(.system(size: 14))
                .foregroundColor(MC.sub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        } else {
            Text(stFeedSummary(rows))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(AT.tealText)
            Text(AL.t("feed_table_hint"))
                .font(.system(size: 11))
                .foregroundColor(MC.sub)
            StFeedTable(rows: rows, showLocation: houseFilter == nil || flockFilter == nil) { editing = $0 }
        }
    }

    // MARK: loading

    private func reload(full: Bool) async {
        if full || (store.houses.isEmpty && store.flocks.isEmpty) { await store.load() }
        bundle = await StorageBundle.load(store.api)
        if let houseFilter, !houseNumbers.contains(where: { sameHouse($0, houseFilter) }) {
            self.houseFilter = nil
            flockFilter = nil
        }
    }
}

// MARK: - Deliveries of one house (Android: sheet_feed_house, opened from a house card)

struct StorageHouseFeedView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    let house: String

    @State private var bundle = StorageBundle()
    @State private var toastMessage: String?
    @State private var editing: StFeed?

    private var rows: [StFeedRow] {
        let periods = StFeedCalc.periods(houses: [house], flocks: store.flocks, bundle: bundle)
        return StFeedCalc.rows(bundle: bundle, periods: periods)
            .filter { sameHouse($0.feed.houseNumber, house) }
            .reversed()
    }

    var body: some View {
        let list = Array(rows)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
                }
                Text(AL.f("feed_sheet_title", house))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(MC.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                Color.clear.frame(width: 48, height: 48)
            }
            .padding(.horizontal, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if list.isEmpty {
                        Text(AL.t("feed_sheet_empty"))
                            .font(.system(size: 14))
                            .foregroundColor(MC.sub)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                        NavigationLink(value: Route.storage) {
                            Text(AL.t("feed_ov_b_btn"))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                        }
                    } else {
                        Text(AL.f("feed_sheet_sub", list.count, StFmt.qty(list.reduce(0) { $0 + $1.feed.quantityKg })))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AT.tealText)
                        Text(AL.t("feed_sheet_hint"))
                            .font(.system(size: 11))
                            .foregroundColor(MC.sub)
                        StFeedTable(rows: list, showLocation: false) { editing = $0 }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { bundle = await StorageBundle.load(store.api) }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { bundle = await StorageBundle.load(store.api) }
        .feedEditAlerts(item: $editing, bundle: bundle, toast: { toastMessage = $0 }) {
            bundle = await StorageBundle.load(store.api)
        }
    }
}
