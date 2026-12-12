import SwiftUI

/// Android: RegistrFlock + flock_registr.xml (create mode).
struct FlockRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    /// syncId of the flock being edited (Android: intent extra "editFlockId"); nil = create.
    var editSyncId: String? = nil
    @State private var loadedEdit = false
    @State private var occupiedAlert: String?
    @State private var sales: [DLSale] = []
    @State private var autoFlockNo = ""

    private static let crosses = ["Arbor Acres", "Ross 308", "Ross 708", "Cobb 500", "Cobb 700", "Hubbard", "Rustic Gold", "Freedom Ranger"]

    @State private var house = ""
    @State private var flockNo = ""
    @State private var deliveryDate = Date()
    @State private var chicks = ""
    @State private var cross = ""
    @State private var avgWeight = ""
    @State private var supplier = ""
    @State private var suppliers: [String] = []

    @State private var showAll = false
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var showHelp = false
    @State private var showDate = false
    @State private var showAddSupplier = false
    @State private var showEditSupplier = false
    @State private var showDeleteSupplier = false
    @State private var supplierText = ""

    // MARK: helpers

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd.MM.yyyy"
        return f
    }()

    private var dateText: String { Self.dateFormatter.string(from: deliveryDate) }

    /// Android: normalizeCrossName
    private func normalizeCross(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
        let map: [String: String] = [
            "arbon aces": "Arbor Acres", "арбон ацес": "Arbor Acres", "arbor acres plus": "Arbor Acres",
            "ross308": "Ross 308", "ross708": "Ross 708", "cobb500": "Cobb 500", "cobb700": "Cobb 700",
            "habbard": "Hubbard", "rustik gold": "Rustic Gold", "freedomranger": "Freedom Ranger"
        ]
        return map[cleaned.lowercased()] ?? cleaned
    }

    private var houseNumbers: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for h in store.houses {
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

    // MARK: validation (Android: validateInputs)

    /// A house that already has a flock in production (create mode only).
    private var occupiedFlock: Flock? {
        guard editSyncId == nil, !trimmed(house).isEmpty else { return nil }
        return store.flocks.first { !$0.deleted && sameHouse($0.house, trimmed(house)) && isActive($0) }
    }

    private var editedFlock: Flock? {
        guard let editSyncId else { return nil }
        return store.flocks.first { $0.syncId == editSyncId }
    }

    /// Editing a finished flock (sold out / closed) could bring it back to life while another flock already
    /// stands in the same house: that would give the house two active flocks.
    private var reactivationConflict: Flock? {
        guard let edited = editedFlock, !isActive(edited) else { return nil }
        return store.flocks.first {
            !$0.deleted && $0.syncId != edited.syncId && sameHouse($0.house, edited.house) && isActive($0)
        }
    }

    private var houseMessage: String? {
        if trimmed(house).isEmpty { return AL.t("field_required") }
        if let flock = occupiedFlock { return AL.f("house_already_has_active_flock", trimmed(house), flock.flockNo) }
        if let flock = reactivationConflict { return PX.f("p16_fr_finished_conflict", trimmed(house), flock.flockNo) }
        return nil
    }

    /// Birds that already left the flock: dead, culled and sold (edit mode).
    private var removedBirds: Int {
        guard let edited = editedFlock else { return 0 }
        var gone = 0
        for log in store.logs(for: edited) { gone += log.deadBirds + log.culledBirds }
        gone += sales.filter { sameHouse($0.houseNumber, edited.house) && $0.flockNo == edited.flockNo }
            .reduce(0) { $0 + $1.soldCount }
        return gone
    }

    private var houseArea: Double {
        store.houses.first { sameHouse($0.houseNumber, trimmed(house)) }?.areaM2 ?? 0
    }

    private var dateMessage: String? {
        let today = Days.start(Date())
        let day = Days.start(deliveryDate)
        if day > today { return PX.t("p16_fr_date_future") }
        if editSyncId == nil {
            if Days.between(day, today) > 120 { return PX.t("p16_fr_date_old") }
            let previous = store.flocks
                .filter { !$0.deleted && sameHouse($0.house, trimmed(house)) }
                .compactMap { f -> (Int, Date)? in Days.parseDelivery(f.deliveryDate).map { (f.flockNo, $0) } }
                .max { $0.1 < $1.1 }
            if let previous, day <= Days.start(previous.1) {
                return PX.f("p16_fr_date_before_prev", previous.0, Days.shortDayYear(previous.1))
            }
        } else if let edited = editedFlock {
            let first = store.logs(for: edited).map { Days.start($0.date) }.min()
            if let first, day > first {
                return PX.f("p16_fr_date_after_logs", Days.shortDayYear(first))
            }
        }
        return nil
    }
    private var crossMessage: String? { trimmed(cross).isEmpty ? AL.t("field_required") : nil }
    private var supplierMessage: String? { trimmed(supplier).isEmpty ? AL.t("field_required") : nil }

    private var flockNoMessage: String? {
        let t = trimmed(flockNo)
        if t.isEmpty { return AL.t("field_required") }
        if let v = Int(t), (1...9999).contains(v) { return nil }
        return AL.t("flock_no_invalid_range")
    }

    private var chicksMessage: String? {
        let t = trimmed(chicks)
        if t.isEmpty { return AL.t("field_required") }
        guard let v = Int(t), (1...200_000).contains(v) else { return AL.t("chick_count_invalid_range") }
        if editSyncId != nil, v < removedBirds { return PX.f("p16_fr_chicks_below_removed", removedBirds) }
        if houseArea > 0, Double(v) / houseArea > 40 {
            return PX.f("p16_fr_density", DLNum.fmt(houseArea), Int((houseArea * 40).rounded(.down)))
        }
        return nil
    }

    private var weightMessage: String? {
        let t = trimmed(avgWeight)
        if t.isEmpty { return AL.t("field_required") }
        if let v = Int(t), (20...120).contains(v) { return nil }
        return PX.t("p16_fr_weight_range")
    }

    private var problems: Int {
        [houseMessage, crossMessage, supplierMessage, flockNoMessage, chicksMessage, weightMessage, dateMessage].filter { $0 != nil }.count
    }

    private func shown(_ message: String?, blank: Bool) -> String? {
        guard let message else { return nil }
        return (showAll || !blank) ? message : nil
    }

    private var deliveryHint: (String, Color) {
        let days = Days.between(deliveryDate, Date())
        if days == 0 { return (AL.t("mx_fr_hint_today"), AT.tealText) }
        if days > 0 { return (AL.f("mx_fr_hint_days_ago", days), MC.sub) }
        return (AL.t("mx_fr_hint_future"), AT.amber)
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("registration_flock"), onBack: { dismiss() }, onHelp: { showHelp = true })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 12) {
                        MedDropdown(label: AL.t("select_house"), value: house, placeholder: AL.t("hint_select_house"),
                                    error: shown(houseMessage, blank: trimmed(house).isEmpty)) {
                            ForEach(houseNumbers, id: \.self) { n in
                                Button(n) {
                                    house = n
                                    suggestFlockNo(for: n)
                                    if editSyncId == nil,
                                       let flock = store.flocks.first(where: { !$0.deleted && sameHouse($0.house, n) && isActive($0) }) {
                                        occupiedAlert = AL.f("house_already_has_active_flock", n, flock.flockNo)
                                    }
                                }
                            }
                        }
                        .disabled(editSyncId != nil)
                        .opacity(editSyncId != nil ? 0.75 : 1)
                        MedField(label: AL.t("flock_no"), placeholder: AL.t("hint_flock_no"), text: $flockNo,
                                 keyboard: .numberPad, error: shown(flockNoMessage, blank: trimmed(flockNo).isEmpty),
                                 disabled: editSyncId != nil)
                            .opacity(editSyncId != nil ? 0.75 : 1)
                    }

                    HStack(alignment: .top, spacing: 12) {
                        dateField
                        MedField(label: AL.t("chick_count"), placeholder: AL.t("hint_chick_count"), text: $chicks,
                                 keyboard: .numberPad, error: shown(chicksMessage, blank: trimmed(chicks).isEmpty))
                    }
                    .padding(.top, 12)

                    HStack(alignment: .top, spacing: 12) {
                        MedDropdown(label: AL.t("cross"), value: cross, placeholder: AL.t("hint_cross"),
                                    error: shown(crossMessage, blank: trimmed(cross).isEmpty)) {
                            ForEach(Self.crosses, id: \.self) { c in
                                Button(c) { cross = c }
                            }
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            MedField(label: AL.t("average_weight"), placeholder: AL.t("hint_average_weight"), text: $avgWeight,
                                     keyboard: .numberPad, error: shown(weightMessage, blank: trimmed(avgWeight).isEmpty))
                            Text(AL.t("mx_fr_hint_weight"))
                                .font(.system(size: 11))
                                .foregroundColor(MC.sub)
                                .padding(.top, 3)
                        }
                    }
                    .padding(.top, 12)

                    Text(AL.t("poultry_supplier"))
                        .font(.system(size: 12))
                        .foregroundColor(MC.sub)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                    HStack(spacing: 10) {
                        supplierMenu
                        Button {
                            supplierText = ""
                            showAddSupplier = true
                        } label: {
                            AIcon(name: "ic_add", size: 24)
                                .frame(width: 48, height: 48)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.addStroke, lineWidth: 1))
                        }
                    }
                    if let message = shown(supplierMessage, blank: trimmed(supplier).isEmpty) {
                        Text(message).font(.system(size: 11)).foregroundColor(AT.error).padding(.top, 3)
                    }

                    if problems == 0 {
                        MedSummaryCard(
                            title: AL.t(editSyncId != nil ? "mx_fr_sum_title_edit" : "mx_fr_sum_title"),
                            line1: AL.f("mx_fr_sum_line1", trimmed(house), trimmed(flockNo), trimmed(cross)),
                            line2: AL.f("mx_fr_sum_line2", formatInt(Int(trimmed(chicks)) ?? 0), trimmed(avgWeight), trimmed(supplier)),
                            ok: AL.t("mx_fr_sum_ok"))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()

            MedBottomBar(
                reason: problems == 0 ? nil : AL.f("mx_fr_reason", problems),
                title: busy ? AL.t("registering") : AL.t(editSyncId != nil ? "save_button" : "register_flock"),
                busy: false,
                action: { Task { await register() } }
            ) {
                NavigationLink(value: Route.flockList) {
                    MedLinkLabel(text: store.flocks.isEmpty ? AL.t("flock_list") : AL.f("mx_fr_list_fmt", store.flocks.count))
                }
            }
            .opacity(busy ? 0.5 : 1)
            .disabled(busy)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await start() }
        .sheet(isPresented: $showDate) { dateSheet }
        .alert(occupiedAlert ?? "", isPresented: Binding(get: { occupiedAlert != nil }, set: { if !$0 { occupiedAlert = nil } })) {
            Button(AL.t("ok"), role: .cancel) {}
        }
        .alert(AL.t("flock_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("flock_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("add_supplier_title"), isPresented: $showAddSupplier) {
            TextField(AL.t("supplier_name_hint"), text: $supplierText)
            Button(AL.t("add_button")) { addSupplier() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("edit_supplier_title"), isPresented: $showEditSupplier) {
            TextField(AL.t("supplier_name_hint"), text: $supplierText)
            Button(AL.t("save_button")) { editSupplier() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        }
        .alert(AL.t("delete_supplier_title"), isPresented: $showDeleteSupplier) {
            Button(AL.t("delete_button"), role: .destructive) { deleteSupplier() }
            Button(AL.t("cancel_button"), role: .cancel) {}
        } message: {
            Text(AL.f("delete_supplier_message", supplier))
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(AL.t("ok")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
    }

    private var dateField: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(AL.t("delivery_date"))
                .font(.system(size: 12))
                .foregroundColor(MC.sub)
                .padding(.bottom, 4)
            Button { showDate = true } label: {
                HStack {
                    Text(dateText).font(.system(size: 15)).foregroundColor(MC.text)
                    Spacer(minLength: 4)
                    AIcon(name: "ic_calendar", size: 20)
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.stroke, lineWidth: 1))
            }
            if let message = dateMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundColor(AT.error)
                    .padding(.top, 3)
            } else {
                Text(deliveryHint.0)
                    .font(.system(size: 11))
                    .foregroundColor(deliveryHint.1)
                    .padding(.top, 3)
            }
        }
    }

    private var supplierMenu: some View {
        Menu {
            ForEach(suppliers, id: \.self) { s in
                Button(s) { supplier = s }
            }
            if !trimmed(supplier).isEmpty {
                Divider()
                Button(AL.t("edit_button")) {
                    supplierText = supplier
                    showEditSupplier = true
                }
                Button(AL.t("delete_button"), role: .destructive) { showDeleteSupplier = true }
            }
        } label: {
            HStack {
                Text(supplier.isEmpty ? AL.t("hint_supplier") : supplier)
                    .font(.system(size: 15))
                    .foregroundColor(supplier.isEmpty ? Color(hex: 0x9AA5A1) : MC.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                AIcon(name: "ic_chevron_down", size: 18)
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(shown(supplierMessage, blank: trimmed(supplier).isEmpty) != nil ? AT.error : MC.stroke, lineWidth: 1)
            )
        }
    }

    private var dateSheet: some View {
        VStack {
            DatePicker("", selection: Binding(
                get: { deliveryDate },
                set: { value in
                    deliveryDate = value
                    showDate = false
                }
            ), in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(MC.teal)
                .padding()
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium])
    }

    // MARK: suppliers (Android: SharedPreferences list per user)

    private var supplierKey: String { "bfm.suppliers." + (auth.session?.uid ?? "") }

    private func saveSuppliers() {
        var seen = Set<String>()
        let clean = suppliers.map { trimmed($0) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            .sorted { $0.lowercased() < $1.lowercased() }
        suppliers = clean
        UserDefaults.standard.set(clean, forKey: supplierKey)
    }

    private func loadSuppliers() {
        if let saved = UserDefaults.standard.stringArray(forKey: supplierKey) {
            suppliers = saved
        } else {
            // First use on this phone: start from the suppliers of the farm's existing flocks.
            suppliers = store.flocks.map { $0.supplier }
            saveSuppliers()
        }
    }

    private func addSupplier() {
        let name = trimmed(supplierText)
        if name.isEmpty {
            toastMessage = AL.t("supplier_name_required")
            return
        }
        if !suppliers.contains(where: { $0.lowercased() == name.lowercased() }) {
            suppliers.append(name)
            saveSuppliers()
        }
        supplier = name
    }

    private func editSupplier() {
        let name = trimmed(supplierText)
        if name.isEmpty {
            toastMessage = AL.t("supplier_name_required")
            return
        }
        let old = supplier
        if suppliers.contains(where: { $0.lowercased() == name.lowercased() && $0.lowercased() != old.lowercased() }) {
            toastMessage = AL.t("supplier_already_exists")
            return
        }
        if let index = suppliers.firstIndex(where: { $0.lowercased() == old.lowercased() }) {
            suppliers[index] = name
            saveSuppliers()
        }
        supplier = name
    }

    private func deleteSupplier() {
        let old = supplier
        suppliers.removeAll { $0.lowercased() == old.lowercased() }
        saveSuppliers()
        supplier = ""
    }

    // MARK: actions

    private func start() async {
        if store.houses.isEmpty && store.flocks.isEmpty { await store.load() }
        loadSuppliers()
        if editSyncId != nil {
            if let list: [DLSale] = try? await store.api.get("/api/sells") { sales = list }
            loadForEdit()
        } else if houseNumbers.isEmpty {
            toastMessage = AL.t("register_house_first")
        }
    }

    /// Next flock number of the house (create mode); a number typed by the user is never overwritten.
    private func suggestFlockNo(for houseNo: String) {
        guard editSyncId == nil else { return }
        if !trimmed(flockNo).isEmpty && flockNo != autoFlockNo { return }
        let last = store.flocks.filter { !$0.deleted && sameHouse($0.house, houseNo) }.map { $0.flockNo }.max() ?? 0
        autoFlockNo = String(last + 1)
        flockNo = autoFlockNo
    }

    private func loadForEdit() {
        guard let editSyncId, !loadedEdit,
              let flock = store.flocks.first(where: { $0.syncId == editSyncId }) else { return }
        loadedEdit = true
        house = flock.house
        flockNo = "\(flock.flockNo)"
        if let date = Days.parseDelivery(flock.deliveryDate) { deliveryDate = date }
        chicks = "\(flock.initialBirdCount > 0 ? flock.initialBirdCount : flock.currentBirdCount)"
        cross = normalizeCross(flock.cross)
        avgWeight = "\(Int(flock.avgWeightGram.rounded()))"
        supplier = flock.supplier
    }

    private func register() async {
        showAll = true
        if problems > 0 { return }

        let houseValue = trimmed(house)
        guard let number = Int(trimmed(flockNo)), let count = Int(trimmed(chicks)), let weight = Int(trimmed(avgWeight)) else {
            toastMessage = AL.t("fill_all_fields")
            return
        }
        let crossValue = normalizeCross(cross)
        let supplierValue = trimmed(supplier)

        if let editSyncId {
            // Never bring a finished flock back while the house already has another active flock.
            if let other = reactivationConflict {
                toastMessage = AL.f("error_prefix", PX.f("p16_fr_finished_conflict", trimmed(house), other.flockNo))
                return
            }
            // Android: PUT /api/v1/flock-states/{syncId}; house and flock number are immutable.
            busy = true
            defer { busy = false }
            let edit: [String: Any] = [
                "deliveryDate": dateText,
                "initialBirdCount": count,
                "cross": crossValue,
                "avgWeightGram": weight,
                "supplier": supplierValue,
                "source": "ANDROID",
                "clientUpdatedAtMillis": Int(Date().timeIntervalSince1970 * 1000)
            ]
            do {
                try await store.api.sendJSON("PUT", "/api/v1/flock-states/\(editSyncId)", edit)
            } catch {
                toastMessage = AL.f("error_prefix", error.localizedDescription)
                return
            }
            await store.load()
            app.notice = AL.t("changes_saved")
            dismiss()
            return
        }

        // Rule 1: the same flock number cannot be reused in the same house.
        if store.flocks.contains(where: { sameHouse($0.house, houseValue) && $0.flockNo == number }) {
            toastMessage = AL.f("error_prefix", AL.f("flock_number_already_used_for_house", number, houseValue))
            return
        }
        // Rule 2: only one active flock is allowed in one poultry house.
        if let active = store.flocks.first(where: { sameHouse($0.house, houseValue) && isActive($0) }) {
            toastMessage = AL.f("error_prefix", AL.f("house_already_has_active_flock", houseValue, active.flockNo))
            return
        }

        busy = true
        defer { busy = false }

        let body: [String: Any] = [
            "syncId": UUID().uuidString.lowercased(),
            "house": houseValue,
            "flockNo": number,
            "deliveryDate": dateText,
            "initialBirdCount": count,
            "cross": crossValue,
            "avgWeightGram": weight,
            "supplier": supplierValue,
            "source": "ANDROID",
            "clientUpdatedAtMillis": Int(Date().timeIntervalSince1970 * 1000)
        ]
        do {
            try await store.api.sendJSON("POST", "/api/v1/flock-states", body)
        } catch {
            toastMessage = AL.f("error_prefix", error.localizedDescription)
            return
        }
        await store.load()
        app.notice = AL.t("flock_registered_success")
        dismiss()
    }
}
