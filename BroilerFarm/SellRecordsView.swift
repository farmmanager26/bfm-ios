import SwiftUI

/// Android: SellViewActivity + activity_sell_view.xml + item_sell_record.xml (sales history).
struct SellRecordsView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = SellBundle()
    @State private var houseFilter: String?
    @State private var flockFilter: Int?
    @State private var periodDays: Int?

    @State private var showHelp = false
    @State private var toastMessage: String?
    @State private var busy = false

    @State private var actionRecord: SellRecord?
    @State private var showActions = false
    @State private var editRecord: SellRecord?
    @State private var showEdit = false
    @State private var deleteRecord: SellRecord?
    @State private var showDelete = false
    @State private var editCount = ""
    @State private var editWeight = ""
    @State private var editCustomer = ""

    // MARK: derived

    private var allRecords: [SellRecord] {
        bundle.sales.sorted { a, b in
            if a.dateMillis != b.dateMillis { return a.dateMillis > b.dateMillis }
            return a.id > b.id
        }
    }

    private var houseOptions: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for r in allRecords where !r.houseNumber.isEmpty {
            if seen.insert(r.houseNumber).inserted { list.append(r.houseNumber) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max
            let y = Int(b) ?? Int.max
            if x != y { return x < y }
            return a < b
        }
    }

    private var flockOptions: [Int] {
        var seen = Set<Int>()
        var list: [Int] = []
        for r in allRecords where houseFilter == nil || r.houseNumber == houseFilter {
            if seen.insert(r.flockNo).inserted { list.append(r.flockNo) }
        }
        return list.sorted()
    }

    private var visible: [SellRecord] {
        let cutoff: Int? = periodDays.map { StFmt.nowMillis() - $0 * 86_400_000 }
        return allRecords.filter { r in
            if let houseFilter, r.houseNumber != houseFilter { return false }
            if let flockFilter, r.flockNo != flockFilter { return false }
            if let cutoff, r.dateMillis < cutoff { return false }
            return true
        }
    }

    /// Android: flockStartByKey
    private var flockStarts: [String: Date] {
        var map: [String: Date] = [:]
        for f in bundle.flocks {
            if let start = Days.parseDelivery(f.deliveryDate) {
                map["\(f.house.lowercased())|\(f.flockNo)"] = start
            }
        }
        return map
    }

    private func growthDay(_ r: SellRecord, _ starts: [String: Date]) -> Int? {
        guard let start = starts["\(r.houseNumber.lowercased())|\(r.flockNo)"] else { return nil }
        let startMillis = Days.start(start).timeIntervalSince1970 * 1000
        let days = ((Double(r.dateMillis) - startMillis) / 86_400_000.0).rounded()
        return max(0, Int(days))
    }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: body

    var body: some View {
        let items = visible
        let starts = flockStarts
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("sales_history"), onBack: { dismiss() }, onHelp: { showHelp = true })

            filters
            periodTabs
            summaryCard(items)

            if items.isEmpty && bundle.loaded {
                Spacer()
                VStack(spacing: 12) {
                    AIcon(name: "ic_chicken", size: 64)
                    Text(AL.t("no_sales_records_found"))
                        .font(.system(size: 16))
                        .foregroundColor(MC.sub)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(items) { record in
                            card(record, day: growthDay(record, starts))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .refreshable { bundle = await SellBundle.load(store.api) }
            }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .keyboardOKToolbar()
        .task { bundle = await SellBundle.load(store.api) }
        .alert(AL.t("sales_history_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("sales_history_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .confirmationDialog(actionTitle, isPresented: $showActions, titleVisibility: .visible) {
            Button(AL.t("edit_button")) {
                if let r = actionRecord {
                    Task {
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        beginEdit(r)
                    }
                }
            }
            Button(AL.t("delete_button"), role: .destructive) {
                if let r = actionRecord {
                    Task {
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        deleteRecord = r
                        showDelete = true
                    }
                }
            }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("edit_sell_title"), isPresented: $showEdit) {
            TextField(AL.t("edit_sell_count_hint"), text: $editCount)
                .keyboardType(.numberPad)
            TextField(AL.t("edit_sell_weight_hint"), text: $editWeight)
                .keyboardType(.decimalPad)
            TextField(AL.t("edit_sell_customer_hint"), text: $editCustomer)
            Button(AL.t("save_button")) { Task { await saveEdit() } }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("cancel_sell_title"), isPresented: $showDelete) {
            Button(AL.t("delete_button"), role: .destructive) { Task { await confirmDelete() } }
            Button(AL.t("cancel_button"), role: .cancel) {}
        } message: {
            Text(AL.f("cancel_sell_message", deleteRecord?.soldCount ?? 0))
        }
    }

    private var actionTitle: String {
        guard let r = actionRecord else { return "" }
        return AL.f("sell_card_title_format", r.soldCount, r.totalWeightKg)
    }

    // MARK: filters + tabs + summary

    private var filters: some View {
        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("select_house")) {
                Menu {
                    Button(AL.t("filter_all")) {
                        houseFilter = nil
                        flockFilter = nil
                    }
                    ForEach(houseOptions, id: \.self) { h in
                        Button(h) {
                            houseFilter = h
                            flockFilter = nil
                        }
                    }
                } label: {
                    StFieldBox(value: houseFilter ?? AL.t("filter_all"))
                }
            }
            StLabeled(label: AL.t("select_flock")) {
                Menu {
                    Button(AL.t("filter_all")) { flockFilter = nil }
                    ForEach(flockOptions, id: \.self) { n in
                        Button(AL.f("filter_flock_format", n)) { flockFilter = n }
                    }
                } label: {
                    StFieldBox(value: flockFilter.map { AL.f("filter_flock_format", $0) } ?? AL.t("filter_all"))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var periodTabs: some View {
        HStack(spacing: 8) {
            tab(AL.t("mx_sl_period_all"), selected: periodDays == nil) { periodDays = nil }
            tab(AL.t("mx_sl_period_30"), selected: periodDays == 30) { periodDays = 30 }
            tab(AL.t("mx_sl_period_7"), selected: periodDays == 7) { periodDays = 7 }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(selected ? .white : MC.sub)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? MC.teal : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? MC.teal : MC.stroke, lineWidth: 1))
        }
    }

    private func summaryCard(_ items: [SellRecord]) -> some View {
        let birds = items.reduce(0) { $0 + $1.soldCount }
        let kg = items.reduce(0.0) { $0 + $1.totalWeightKg }
        let avg = (birds > 0 && kg > 0) ? String(format: "%.3f", kg / Double(birds)) : "\u{2014}"
        let faded = Color.white.opacity(0.8)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(AL.t("total_summary"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text("\(items.count)")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                Text(AL.t("records"))
                    .font(.system(size: 13))
                    .foregroundColor(faded)
                    .padding(.leading, 2)
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        AIcon(name: "ic_chicken", size: 20, tint: .white)
                        Text(AL.t("sold")).font(.system(size: 13)).foregroundColor(faded)
                    }
                    Text("\(birds)").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        AIcon(name: "ic_weight", size: 20, tint: .white)
                        Text(AL.t("total_weight_kg")).font(.system(size: 13)).foregroundColor(faded).lineLimit(1)
                    }
                    Text(String(format: AL.t("total_weight_format"), kg))
                        .font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    Text(AL.t("mx_sl_avg_weight")).font(.system(size: 13)).foregroundColor(faded).lineLimit(1)
                    Text(avg).font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 18)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MC.teal))
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    // MARK: card (Android: item_sell_record)

    private func chip(_ text: String, fill: Color, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
    }

    private func card(_ r: SellRecord, day: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                chip(AL.f("mx_sl_flock_fmt", r.flockNo), fill: Color(hex: 0xE3F6F3), color: MC.save)
                if r.cycleFinished {
                    chip(AL.t("cycle_finished"), fill: Color(hex: 0xDDF3E4), color: AT.green)
                }
                Spacer(minLength: 0)
                Button {
                    actionRecord = r
                    showActions = true
                } label: {
                    Text("\u{22EF}")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(MC.sub)
                        .frame(width: 44, height: 36)
                }
            }

            HStack {
                Text(AL.f("sell_birds_format", r.soldCount))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(MC.text)
                Spacer()
                Text(AL.f("sell_weight_format", r.totalWeightKg))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(MC.text)
            }
            .padding(.top, 2)
            .padding(.trailing, 8)

            HStack(spacing: 6) {
                if r.soldCount > 0 && r.totalWeightKg > 0 {
                    let avg = r.totalWeightKg / Double(r.soldCount)
                    let suspicious = avg < 0.3 || avg > 6.0
                    let text = String(format: "%.3f", avg)
                    chip(AL.f(suspicious ? "mx_sl_avg_check" : "mx_sl_avg_card", text),
                         fill: suspicious ? Color(hex: 0xFEF3C7) : Color(hex: 0xEEF0F1),
                         color: suspicious ? AT.amber : MC.sub)
                }
                if let day {
                    chip(AL.f("mx_sl_day", day), fill: Color(hex: 0xE3F6F3), color: MC.save)
                }
            }
            .padding(.top, 6)

            HStack(spacing: 0) {
                Text(DLDay.format(Date(timeIntervalSince1970: Double(r.dateMillis) / 1000), "dd.MM.yyyy"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MC.text)
                HStack(spacing: 6) {
                    AIcon(name: "ic_poultry_house", size: 16, tint: MC.sub)
                    Text(r.houseNumber)
                        .font(.system(size: 13))
                        .foregroundColor(MC.text)
                }
                .padding(.leading, 14)
                Spacer(minLength: 0)
            }
            .padding(.top, 8)

            Text(r.customerName.isEmpty ? "\u{2014}" : r.customerName)
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
                .padding(.top, 6)
                .padding(.trailing, 8)
        }
        .padding(.leading, 14)
        .padding(.top, 6)
        .padding(.trailing, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
        .contentShape(Rectangle())
        .onLongPressGesture {
            actionRecord = r
            showActions = true
        }
    }

    // MARK: edit / delete (Android: updateSellRecord / cancelSellRecord, here the atomic web endpoints)

    private func beginEdit(_ r: SellRecord) {
        editRecord = r
        editCount = String(r.soldCount)
        editWeight = DLNum.input(r.totalWeightKg)
        editCustomer = r.customerName
        showEdit = true
    }

    private func flockSyncId(for r: SellRecord) -> String {
        if !r.flockSyncId.isEmpty { return r.flockSyncId }
        return bundle.flock(house: r.houseNumber, flockNo: r.flockNo)?.syncId ?? ""
    }

    private func saveEdit() async {
        guard let record = editRecord, !busy else { return }
        guard let count = Int(trimmed(editCount)), count > 0,
              let kg = DLNum.parseDouble(editWeight), kg > 0,
              !trimmed(editCustomer).isEmpty else { return }

        if kg / Double(count) > 8.0 {
            toastMessage = AL.t("sale_average_weight_too_high")
            return
        }
        busy = true
        defer { busy = false }

        let fresh = await SellBundle.load(store.api)
        bundle = fresh
        if !record.cycleFinished, let limit = fresh.availableForEdit(record), count > limit {
            toastMessage = AL.t("sold_more_than_available")
            return
        }
        let syncId = flockSyncId(for: record)
        if record.serverSaleId <= 0 || syncId.isEmpty {
            toastMessage = AL.t("flock_not_found")
            return
        }
        do {
            try await SellApi.edit(store.api, record: record, flockSyncId: syncId,
                                   count: count, weightKg: kg, customer: trimmed(editCustomer))
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }
        toastMessage = AL.t("sale_edit_synced")
        bundle = await SellBundle.load(store.api)
        await store.load()
    }

    private func confirmDelete() async {
        guard let record = deleteRecord, !busy else { return }
        busy = true
        defer { busy = false }
        if record.serverSaleId <= 0 {
            toastMessage = AL.t("flock_not_found")
            return
        }
        do {
            try await SellApi.delete(store.api, record: record)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }
        toastMessage = AL.t("sale_delete_synced")
        bundle = await SellBundle.load(store.api)
        await store.load()
    }
}
