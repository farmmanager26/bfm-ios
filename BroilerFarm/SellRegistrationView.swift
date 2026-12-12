import SwiftUI

/// Android: SellRegistrationActivity + activity_sell_registration.xml.
struct SellRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var auth: AuthService
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var house = ""
    @State private var flockText = ""
    @State private var count = ""
    @State private var customer = ""
    @State private var weight = ""
    @State private var cycleFinished = false

    @State private var bundle = SellBundle()
    @State private var customers: [String] = []
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var showHelp = false

    // customer dialogs (Android: showAddCustomerDialog / showCustomerActionsDialog)
    @State private var showAdd = false
    @State private var showEdit = false
    @State private var showDelete = false
    @State private var dialogText = ""

    // MARK: derived

    private var uid: String { auth.session?.uid ?? "" }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var houseNumbers: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for f in bundle.activeFlocks {
            let n = trimmed(f.house)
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
        let h = trimmed(house)
        if h.isEmpty { return [] }
        return bundle.activeFlocks
            .filter { sameHouse($0.house, h) }
            .map { $0.flockNo }
            .sorted()
            .map { String($0) }
    }

    private var flockNo: Int? { Int(trimmed(flockText)) }
    private var soldCount: Int? { Int(trimmed(count)) }
    private var totalWeight: Double? { DLNum.parseDouble(weight) }
    private var saleDay: Int { DLDay.millis(date) }

    private var selectedFlock: Flock? {
        guard let n = flockNo, !trimmed(house).isEmpty else { return nil }
        guard let f = bundle.flock(house: trimmed(house), flockNo: n), isActive(f) else { return nil }
        return f
    }

    /// The two most recent distinct sold counts (Android: quickCounts); 100 / 500 until there is history.
    private var quickCounts: [Int] {
        var out: [Int] = []
        for r in bundle.sales.sorted(by: { ($0.dateMillis, $0.id) > ($1.dateMillis, $1.id) }) where r.soldCount > 0 {
            if !out.contains(r.soldCount) { out.append(r.soldCount) }
            if out.count == 2 { break }
        }
        for fallback in [100, 500] where out.count < 2 && !out.contains(fallback) { out.append(fallback) }
        return out
    }

    /// Live birds in the selected flock (Android: availableBirds).
    private var available: Int? { selectedFlock.map { bundle.actualBirds($0) } }

    private var blocking: SellTreatment? {
        guard selectedFlock != nil, let n = flockNo else { return nil }
        return bundle.blockingTreatment(house: trimmed(house), flockNo: n, saleDay: saleDay)
    }

    /// Sale rules that the Android app does not have: date and plausible weight per bird for the age.
    private var ruleError: String? {
        guard let flock = selectedFlock else { return nil }
        let sold: Int = soldCount ?? 0
        let kg: Double = totalWeight ?? 0
        return SellRules.check(bundle: bundle, flock: flock, saleDate: date, sold: sold, totalKg: kg)
    }

    private var formValid: Bool {
        let sold: Int = soldCount ?? 0
        let kg: Double = totalWeight ?? 0
        let basics: Bool = !trimmed(house).isEmpty && flockNo != nil && sold > 0 && !trimmed(customer).isEmpty
        let weightOk: Bool = kg > 0 && kg <= Double(sold) * 8.0
        return basics && weightOk && blocking == nil && ruleError == nil
    }

    private var summaryText: String {
        guard let flock = selectedFlock else { return AL.t("sell_summary_empty") }
        let birds = available ?? 0
        if let start = Days.parseDelivery(flock.deliveryDate) {
            let day = max(0, Days.between(start, date))
            return AL.f("sell_summary_format", birds, day)
        }
        let pattern = AL.t("sell_summary_format").replacingOccurrences(of: "%2$ld", with: "\u{2014}")
        return String(format: pattern, birds)
    }

    private var warningText: String? {
        guard let t = blocking else { return nil }
        let left = max(0, (t.withdrawalEndMillis - saleDay) / 86_400_000)
        return AL.f("sell_warning_withdrawal", left, StFmt.day(t.withdrawalEndMillis), t.medicineName)
    }

    private var saveReason: String? {
        if formValid { return nil }
        let sold: Int = soldCount ?? 0
        let kg: Double = totalWeight ?? 0
        if blocking != nil { return AL.t("mx_sl_reason_withdrawal") }
        if let a = available, sold > a { return AL.t("mx_sl_reason_over") }
        if sold > 0 && kg > Double(sold) * 8.0 { return AL.t("mx_sl_reason_weight") }
        if let rule = ruleError { return rule }
        return AL.t("mx_sl_reason_fill")
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("sell"), onBack: { dismiss() }, onHelp: { showHelp = true })

            Text(summaryText)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MC.sub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)

            if let warning = warningText {
                Text(warning)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(AT.amber)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.summaryFill))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MC.summaryStroke, lineWidth: 1))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    form
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()

            HideWhileTyping { bottomBar }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .keyboardOKToolbar()
        .task { await start() }
        .alert(AL.t("sell_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("sell_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("add_customer_title"), isPresented: $showAdd) {
            TextField(AL.t("customer_name_hint"), text: $dialogText)
            Button(AL.t("add_button")) { addCustomer() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("edit_item_title"), isPresented: $showEdit) {
            TextField(AL.t("customer_name_hint"), text: $dialogText)
            Button(AL.t("save_button")) { editCustomer() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("delete_item_title"), isPresented: $showDelete) {
            Button(AL.t("delete_button"), role: .destructive) { deleteCustomer() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        } message: {
            Text(AL.f("delete_item_message", trimmed(customer)))
        }
    }

    // MARK: form

    @ViewBuilder
    private var form: some View {
        HStack(alignment: .top, spacing: 12) {
            StDateField(label: AL.t("date"), date: $date, maxDate: Date())
            StLabeled(label: AL.t("select_house")) {
                StPicker(placeholder: "-", value: house, options: houseNumbers) { picked in
                    house = picked
                    flockText = ""
                    count = ""
                }
            }
        }

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("flock_no").trimmingCharacters(in: .whitespaces)) {
                StPicker(placeholder: "-", value: flockText, options: flockNumbers) { picked in
                    flockText = picked
                    if let f = selectedFlock { count = String(bundle.actualBirds(f)) }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                StLabeled(label: AL.t("chick_count").trimmingCharacters(in: .whitespaces)) {
                    StTextBox(placeholder: "0", text: $count, keyboard: .numberPad)
                }
                countHint
            }
        }
        .padding(.top, 10)

        HStack(spacing: 8) {
            if let a = available {
                chip(AL.f("mx_sl_all_chip", a)) { count = String(a) }
            }
            ForEach(quickCounts, id: \.self) { n in
                chip(String(n)) { count = String(n) }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)

        StLabeled(label: AL.t("customer_slaughterhouse")) {
            HStack(spacing: 10) {
                customerMenu
                StAddButton {
                    dialogText = ""
                    showAdd = true
                }
            }
        }
        .padding(.top, 12)

        StLabeled(label: AL.t("total_weight_kg")) {
            StTextBox(placeholder: "0", text: $weight, keyboard: .decimalPad)
        }
        .padding(.top, 12)
        weightHint
        if let rule = ruleError {
            Text(rule)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: 0xC62828))
                .padding(.top, 6)
        }

        cycleCard
            .padding(.top, 16)
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MC.save)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MC.stroke, lineWidth: 1))
        }
    }

    @ViewBuilder
    private var countHint: some View {
        if let a = available {
            let sold: Int = soldCount ?? 0
            if sold <= 0 {
                hint(AL.f("mx_sl_in_flock", a), MC.sub)
            } else if sold > a {
                hint(AL.f("mx_sl_over", a), Color(hex: 0xC62828))
            } else {
                hint(AL.f("mx_sl_left", a - sold), MC.sub)
            }
        }
    }

    @ViewBuilder
    private var weightHint: some View {
        let sold: Int = soldCount ?? 0
        let kg: Double = totalWeight ?? 0
        if sold > 0 && kg > 0 {
            let avg = String(format: "%.3f", kg / Double(sold))
            if kg / Double(sold) > 8.0 {
                hint(AL.f("mx_sl_avg_high", avg), Color(hex: 0xC62828))
            } else {
                hint(AL.f("mx_sl_avg", avg), MC.sub)
            }
        }
    }

    private func hint(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(color)
            .padding(.top, 4)
    }

    private var cycleCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { cycleFinished.toggle() } label: {
                HStack {
                    Text(AL.t("cycle_finished"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(MC.text)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    AIcon(name: cycleFinished ? "ic_checkbox_checked" : "ic_checkbox_unchecked", size: 26)
                }
                .frame(minHeight: 48)
            }
            if cycleFinished {
                let sold: Int = soldCount ?? 0
                let left: Int = (available ?? 0) - sold
                Text(left > 0 && available != nil ? AL.f("mx_sl_cycle_hint_left", left) : AL.t("mx_sl_cycle_hint"))
                    .font(.system(size: 12))
                    .foregroundColor(AT.amber)
                    .padding(.bottom, 8)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
    }

    // MARK: customers (Android: setupCustomers)

    private var customerMenu: some View {
        let current = trimmed(customer)
        let known = customers.contains { $0.caseInsensitiveCompare(current) == .orderedSame }
        return Menu {
            ForEach(customers, id: \.self) { item in
                Button(item) { customer = item }
            }
            if known {
                Divider()
                Button(AL.t("edit_button")) {
                    dialogText = current
                    showEdit = true
                }
                Button(AL.t("delete_button"), role: .destructive) { showDelete = true }
            }
        } label: {
            StFieldBox(value: customer, placeholder: AL.t("hint_choose_or_add"))
        }
    }

    private func addCustomer() {
        let name = trimmed(dialogText)
        if name.isEmpty { return }
        if !customers.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            customers = SellCustomers.normalized(customers + [name])
            SellCustomers.save(uid, customers)
        }
        customer = name
    }

    private func editCustomer() {
        let old = trimmed(customer)
        let name = trimmed(dialogText)
        if name.isEmpty { return }
        let duplicate = customers.contains {
            $0.caseInsensitiveCompare(name) == .orderedSame && $0.caseInsensitiveCompare(old) != .orderedSame
        }
        if duplicate {
            toastMessage = AL.t("item_already_exists")
            return
        }
        guard let index = customers.firstIndex(where: { $0.caseInsensitiveCompare(old) == .orderedSame }) else { return }
        customers[index] = name
        customers = SellCustomers.normalized(customers)
        SellCustomers.save(uid, customers)
        customer = name
    }

    private func deleteCustomer() {
        let old = trimmed(customer)
        customers = customers.filter { $0.caseInsensitiveCompare(old) != .orderedSame }
        SellCustomers.save(uid, customers)
        customer = ""
    }

    // MARK: bottom bar

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let reason = saveReason {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundColor(AT.amber)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
            }
            StSaveButton(title: AL.t("mx_sl_save"), enabled: formValid, busy: busy) {
                Task { await save() }
            }
            NavigationLink(value: Route.sellRecords) {
                Text(AL.t("mx_sl_view"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(MC.save)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(AT.screenBg)
    }

    // MARK: loading

    private func start() async {
        customers = SellCustomers.load(uid)
        if store.flocks.isEmpty { await store.load() }
        bundle = await SellBundle.load(store.api)
        if bundle.activeFlocks.isEmpty { toastMessage = AL.t("no_houses_for_sale") }
    }

    // MARK: save (Android: btnSaveSell)

    private func save() async {
        if busy { return }
        let houseNo = trimmed(house)
        let name = trimmed(customer)

        guard houseNo.isEmpty == false, let flockNumber = flockNo else {
            toastMessage = AL.t("select_house_flock")
            return
        }
        if blocking != nil {
            toastMessage = AL.t("sell_blocked_by_withdrawal")
            return
        }
        guard let sold = soldCount, sold > 0 else {
            toastMessage = AL.t("enter_sold_count")
            return
        }
        if name.isEmpty {
            toastMessage = AL.t("select_customer")
            return
        }
        guard let kg = totalWeight, kg > 0 else {
            toastMessage = AL.t("enter_total_weight")
            return
        }
        if kg / Double(sold) > 8.0 {
            toastMessage = AL.t("sale_average_weight_too_high")
            return
        }
        if let rule = ruleError {
            toastMessage = rule
            return
        }

        busy = true
        defer { busy = false }

        // Fresh numbers: another device may have sold from this flock in the meantime.
        let fresh = await SellBundle.load(store.api)
        bundle = fresh

        guard let flock = fresh.flock(house: houseNo, flockNo: flockNumber) else {
            toastMessage = AL.t("flock_not_found")
            return
        }
        if sold > fresh.actualBirds(flock) {
            toastMessage = AL.t("sold_more_than_available")
            return
        }
        if let rule = SellRules.check(bundle: fresh, flock: flock, saleDate: date, sold: sold, totalKg: kg) {
            toastMessage = rule
            return
        }
        if fresh.blockingTreatment(house: houseNo, flockNo: flockNumber, saleDay: saleDay) != nil {
            toastMessage = AL.t("sell_blocked_by_withdrawal")
            return
        }

        do {
            try await SellApi.create(store.api, flock: flock, house: houseNo, flockNo: flockNumber,
                                     day: saleDay, soldCount: sold, customer: name, weightKg: kg,
                                     cycleFinished: cycleFinished)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }

        toastMessage = AL.t("sale_saved_synced")
        date = Date()
        house = ""
        flockText = ""
        count = ""
        customer = ""
        weight = ""
        cycleFinished = false

        await store.load()
        bundle = await SellBundle.load(store.api)
    }
}
