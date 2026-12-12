import SwiftUI

/// Android: StorageActivity + activity_storage.xml (feed delivery / pharmacy registration).
struct StorageRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    /// Opened from the daily log when the silo has too little feed: the feed form with that house.
    var initialHouse: String? = nil
    var startWithFeed = false
    var startWithMedicine = false

    init(initialHouse: String? = nil, startWithFeed: Bool = false, startWithMedicine: Bool = false) {
        self.initialHouse = initialHouse
        self.startWithFeed = startWithFeed
        self.startWithMedicine = startWithMedicine
    }

    @State private var isFeed = true
    @State private var date = Date()
    @State private var house = ""

    // feed form
    @State private var supplier = ""
    @State private var feedType = ""
    @State private var silo = ""
    @State private var qty = ""
    @State private var qtyError: String?
    @State private var siloError: String?

    // pharmacy form
    @State private var medType = ""
    @State private var medName = ""
    @State private var medQty = ""
    @State private var medUnit = ""
    @State private var dose1 = ""
    @State private var doseUnit1 = ""
    @State private var dose2 = ""
    @State private var doseUnit2 = ""
    @State private var doseTarget = ""
    @State private var vet = ""
    @State private var withdrawal = ""

    @State private var bundle = StorageBundle()
    @State private var hidden: [String: Set<String>] = [:]
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var rejected: String?
    @State private var showHelp = false

    // catalog dialogs (Android: showAddItemDialog / attachManageOnLongPress)
    @State private var dialogKind: StCat.Kind = .suppliers
    @State private var showAdd = false
    @State private var showEdit = false
    @State private var showDelete = false
    @State private var dialogText = ""

    // MARK: derived

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var houseNumbers: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for h in store.houses where !h.deleted {
            let n = trimmed(h.houseNumber)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { list.append(n) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max
            let y = Int(b) ?? Int.max
            if x != y { return x < y }
            return a < b
        }
    }

    private var houseInfo: String {
        store.houses.first(where: { sameHouse($0.houseNumber, house) })?.silosInfo ?? ""
    }

    private var siloItems: [String] { StSilo.numbers(houseInfo) }

    private func options(for kind: StCat.Kind) -> [String] {
        if kind == .medNames { return medNameItems }
        return StCat.list(kind, bundle.catalogs, removed: hidden[kind.serverType] ?? [])
    }

    /// Android: refreshMedicineNamesByType. With a type chosen the list shows the medicines of that type that were
    /// registered in the storage before (so a vaccine list holds vaccines only), plus the built-in examples of the type.
    private var medNameItems: [String] {
        let all = StCat.list(.medNames, bundle.catalogs, removed: hidden[StCat.medName] ?? [])
        let code = StCat.storedMedType(medType)
        if code.isEmpty { return all }

        func key(_ s: String) -> String { trimmed(s).lowercased() }
        var seen = Set<String>()
        var names: [String] = []
        func add(_ raw: String) {
            let n = trimmed(raw)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { names.append(n) }
        }

        // registered with this type
        for item in bundle.pharmacy where StCat.storedMedType(item.medicineType) == code { add(item.medicineName) }

        // built-in examples belong to antibiotics and vitamins only
        let builtIn = StCat.defaults(.medNames)
        if code == "antibiotic" {
            for n in builtIn.prefix(2) { add(n) }
        } else if code == "vitamin" {
            for n in builtIn.dropFirst(2) { add(n) }
        }

        // names added by hand that are not registered under another type
        var otherTypes = Set<String>()
        for item in bundle.pharmacy where StCat.storedMedType(item.medicineType) != code { otherTypes.insert(key(item.medicineName)) }
        let defaultKeys = Set(builtIn.map { key($0) })
        for n in all where !otherTypes.contains(key(n)) && !defaultKeys.contains(key(n)) { add(n) }

        let hiddenKeys = hidden[StCat.medName] ?? []
        names = names.filter { !hiddenKeys.contains(key($0)) }
        names.sort { $0.lowercased() < $1.lowercased() }
        return names
    }

    private var isDisinfectant: Bool { StCat.storedMedType(medType) == "disinfectant" }

    /// A medicine that was registered in the storage before: take its latest unit, dose, veterinarian and withdrawal.
    private func fillLastDose() {
        let name = trimmed(medName).lowercased()
        if name.isEmpty { return }
        let code = StCat.storedMedType(medType)
        let candidates = bundle.pharmacy.filter {
            trimmed($0.medicineName).lowercased() == name
                && (code.isEmpty || StCat.storedMedType($0.medicineType) == code)
        }
        guard let last = candidates.max(by: { a, b in
            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis < b.dateDayMillis }
            return a.clientPharmacyId < b.clientPharmacyId
        }) else { return }

        if code.isEmpty {
            let lastCode = StCat.storedMedType(last.medicineType)
            if !lastCode.isEmpty { medType = StCat.displayMedType(lastCode) }
        }
        if !trimmed(last.unit).isEmpty { medUnit = last.unit }
        if let v1 = last.doseValue1, v1 > 0 {
            dose1 = MedCalc.trim(v1)
            doseUnit1 = last.doseUnit1
        }
        if let v2 = last.doseValue2, v2 > 0 {
            dose2 = MedCalc.trim(v2)
            doseUnit2 = last.doseUnit2
        }
        if !trimmed(last.doseTarget).isEmpty { doseTarget = last.doseTarget }
        if trimmed(vet).isEmpty { vet = last.veterinarianName }
        if StCat.storedMedType(last.medicineType) != "disinfectant" { withdrawal = String(last.withdrawalDays) }
    }

    private func isAreaUnit(_ s: String) -> Bool {
        let n = s.lowercased()
        return n == "m2" || n == "м2" || n == "m²" || n == "м²" || s == AL.t("unit_m2")
    }

    /// Android: refreshDoseOptionsByType
    private var secondaryUnits: [String] {
        if isDisinfectant { return [AL.t("unit_m2")] }
        return AL.list("dosage_units_secondary").filter { !isAreaUnit($0) }
    }

    private var doseTargets: [String] {
        if isDisinfectant { return [AL.t("dosage_target_area")] }
        return AL.list("dosage_targets").filter { $0 != AL.t("dosage_target_area") }
    }

    private var medUnits: [String] {
        [AL.t("unit_ml"), AL.t("unit_l"), AL.t("unit_g"), AL.t("unit_kg"), AL.t("unit_dose")]
    }

    private var dosagePreview: String {
        let v1 = trimmed(dose1), u1 = trimmed(doseUnit1), v2 = trimmed(dose2), u2 = trimmed(doseUnit2), t = trimmed(doseTarget)
        if !v1.isEmpty && !u1.isEmpty && !v2.isEmpty && !u2.isEmpty && !t.isEmpty {
            return AL.f("dosage_format_full", v1, u1, v2, u2, t)
        }
        return AL.t("dosage_hint_full")
    }

    private func positive(_ s: String) -> Bool { (DLNum.parseDouble(s) ?? 0) > 0 }

    private var feedValid: Bool {
        !trimmed(house).isEmpty && !trimmed(supplier).isEmpty && !trimmed(feedType).isEmpty
            && !trimmed(silo).isEmpty && positive(qty)
    }

    private var pharmacyValid: Bool {
        let basics: Bool = !trimmed(house).isEmpty && !trimmed(medType).isEmpty && !trimmed(medName).isEmpty
        let amounts: Bool = positive(medQty) && positive(dose1) && positive(dose2)
        let units: Bool = !trimmed(medUnit).isEmpty && !trimmed(doseUnit1).isEmpty && !trimmed(doseUnit2).isEmpty
        let rest: Bool = !trimmed(doseTarget).isEmpty && !trimmed(vet).isEmpty
        var withdrawalOk = isDisinfectant
        if !withdrawalOk {
            let days: Int = Int(trimmed(withdrawal)) ?? -1
            withdrawalOk = days >= 0
        }
        return basics && amounts && units && rest && withdrawalOk
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("storage"), onBack: { dismiss() }, onHelp: { showHelp = true })

            StToggle(left: AL.t("feed_registration"), right: AL.t("medicine_registration"), isLeft: $isFeed)
                .padding(.horizontal, 16)
                .padding(.top, 6)

            HStack(alignment: .top, spacing: 12) {
                StDateField(label: AL.t("date"), date: $date)
                StLabeled(label: AL.t("select_house")) {
                    StPicker(placeholder: "-", value: house, options: houseNumbers) { picked in
                        house = picked
                        silo = ""
                        siloError = nil
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isFeed { feedForm } else { pharmacyForm }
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
        .alert(AL.t(isFeed ? "storage_feed_help_title" : "storage_pharmacy_help_title").trimmingCharacters(in: .whitespacesAndNewlines),
               isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t(isFeed ? "storage_feed_help_text" : "storage_pharmacy_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("storage_rejected_title"), isPresented: Binding(get: { rejected != nil }, set: { if !$0 { rejected = nil } })) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(rejected ?? "")
        }
        .alert(addTitle, isPresented: $showAdd) {
            TextField(AL.t("enter_value"), text: $dialogText)
            Button(AL.t("save")) { Task { await catalogAdd() } }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("edit_item_title"), isPresented: $showEdit) {
            TextField(AL.t("enter_value"), text: $dialogText)
            Button(AL.t("save_button")) { Task { await catalogEdit() } }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("delete_item_title"), isPresented: $showDelete) {
            Button(AL.t("delete_button"), role: .destructive) { Task { await catalogDelete() } }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text(AL.f("delete_item_message", selection(dialogKind)))
        }
    }

    private var addTitle: String {
        switch dialogKind {
        case .suppliers: return AL.t("add_supplier_title")
        case .feedTypes: return AL.t("add_feed_type")
        case .medTypes: return AL.t("add_medicine_type")
        case .medNames: return AL.t("add_medicine_name")
        case .vets: return AL.t("add_veterinarian")
        }
    }

    // MARK: feed form

    @ViewBuilder
    private var feedForm: some View {
        catalogRow(.suppliers, label: AL.t("feed_supplier_name"), value: supplier, set: { supplier = $0 })
        catalogRow(.feedTypes, label: AL.t("feed_type"), value: feedType, set: { feedType = $0 })
            .padding(.top, 10)

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("silo_no"), error: siloError) {
                StPicker(placeholder: "-", value: silo, options: siloItems, error: siloError != nil) { picked in
                    silo = picked
                    siloError = nil
                }
            }
            StLabeled(label: AL.t("feed_quantity_kg"), error: qtyError) {
                StTextBox(placeholder: "0", text: $qty, keyboard: .decimalPad, error: qtyError != nil)
                    .onChange(of: qty) { _, _ in qtyError = nil }
            }
        }
        .padding(.top, 10)
    }

    // MARK: pharmacy form

    /// Quantities registered earlier for the same medicine, most used first (Android: MedQtyHistory).
    private var medQtySuggestions: [String] {
        let name = trimmed(medName).lowercased()
        if name.isEmpty { return [] }
        var counts: [Double: Int] = [:]
        var order: [Double] = []
        for item in bundle.pharmacy where item.quantity > 0 && trimmed(item.medicineName).lowercased() == name {
            if counts[item.quantity] == nil { order.append(item.quantity) }
            counts[item.quantity, default: 0] += 1
        }
        let ranked = order.enumerated().sorted { a, b in
            let ca = counts[a.element] ?? 0, cb = counts[b.element] ?? 0
            return ca != cb ? ca > cb : a.offset < b.offset
        }
        return ranked.prefix(4).map { StFmt.trimmed($0.element) }
    }

    @ViewBuilder
    private var pharmacyForm: some View {
        catalogRow(.medTypes, label: AL.t("medicine_type"), value: medType, onPick: { picked in
            medType = picked
            medName = ""
            doseUnit2 = ""
            doseTarget = ""
        }, set: { _ in })

        catalogRow(.medNames, label: AL.t("medicine_name"), value: medName, set: { medName = $0; fillLastDose() })
            .padding(.top, 10)

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("medication_quantity")) {
                VStack(alignment: .leading, spacing: 6) {
                    StTextBox(placeholder: "0", text: $medQty, keyboard: .decimalPad)
                    if !medQtySuggestions.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(medQtySuggestions, id: \.self) { q in
                                Button {
                                    medQty = q
                                } label: {
                                    Text(q)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(MC.save)
                                        .padding(.horizontal, 12)
                                        .frame(height: 30)
                                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white))
                                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(MC.stroke, lineWidth: 1))
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            StLabeled(label: AL.t("unit")) {
                StPicker(placeholder: "-", value: medUnit, options: medUnits) { medUnit = $0 }
            }
        }
        .padding(.top, 10)

        StLabeled(label: AL.t("dosage")) {
            HStack(spacing: 10) {
                StTextBox(placeholder: AL.t("dose_value_1_hint"), text: $dose1, keyboard: .decimalPad)
                StPicker(placeholder: AL.t("unit_ml"), value: doseUnit1, options: AL.list("dosage_units_primary")) { doseUnit1 = $0 }
            }
        }
        .padding(.top, 10)

        StLabeled(label: AL.t("dosage_per_label")) {
            HStack(spacing: 8) {
                StTextBox(placeholder: AL.t("dose_value_2_hint"), text: $dose2, keyboard: .decimalPad)
                StPicker(placeholder: AL.t("unit_l"), value: doseUnit2, options: secondaryUnits) { doseUnit2 = $0 }
                StPicker(placeholder: AL.t("dosage_target_water"), value: doseTarget, options: doseTargets) { doseTarget = $0 }
            }
        }
        .padding(.top, 8)

        Text(dosagePreview)
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(MC.save)
            .padding(.top, 10)

        catalogRow(.vets, label: AL.t("veterinarian_name"), value: vet, set: { vet = $0 })
            .padding(.top, 10)

        if !isDisinfectant {
            StLabeled(label: AL.t("withdrawal_period_days")) {
                StTextBox(placeholder: "0", text: $withdrawal, keyboard: .numberPad)
            }
            .padding(.top, 10)
        }
    }

    // MARK: catalog row (dropdown + add; long press on Android = edit/delete in the menu here)

    private func selection(_ kind: StCat.Kind) -> String {
        switch kind {
        case .suppliers: return supplier
        case .feedTypes: return feedType
        case .medTypes: return medType
        case .medNames: return medName
        case .vets: return vet
        }
    }

    private func setSelection(_ kind: StCat.Kind, _ value: String) {
        switch kind {
        case .suppliers: supplier = value
        case .feedTypes: feedType = value
        case .medTypes: medType = value
        case .medNames: medName = value
        case .vets: vet = value
        }
    }

    private func catalogRow(_ kind: StCat.Kind, label: String, value: String,
                            onPick: ((String) -> Void)? = nil,
                            set: @escaping (String) -> Void) -> some View {
        let list = options(for: kind)
        let current = trimmed(value)
        let known = list.contains { $0.caseInsensitiveCompare(current) == .orderedSame }
        return StLabeled(label: label) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(list, id: \.self) { item in
                        Button(item) {
                            if let onPick { onPick(item) } else { set(item) }
                        }
                    }
                    if known {
                        Divider()
                        Button(AL.t("edit_button")) {
                            dialogKind = kind
                            dialogText = current
                            showEdit = true
                        }
                        Button(AL.t("delete_button"), role: .destructive) {
                            dialogKind = kind
                            showDelete = true
                        }
                    }
                } label: {
                    StFieldBox(value: value, placeholder: AL.t("hint_choose_or_add"))
                }
                StAddButton {
                    dialogKind = kind
                    dialogText = ""
                    showAdd = true
                }
            }
        }
    }

    // MARK: bottom bar

    private var bottomBar: some View {
        VStack(spacing: 8) {
            StSaveButton(title: AL.t("save"),
                         enabled: isFeed ? feedValid : pharmacyValid,
                         busy: busy) {
                Task { if isFeed { await saveFeed() } else { await savePharmacy() } }
            }
            NavigationLink(value: isFeed ? Route.storageFeed : Route.storagePharmacy) {
                StCardLink(title: AL.t(isFeed ? "view_storage_feed" : "view_storage_pharmacy"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(AT.screenBg)
    }

    // MARK: loading

    private func start() async {
        if store.houses.isEmpty { await store.load() }
        if house.isEmpty {
            if let wanted = initialHouse?.trimmingCharacters(in: .whitespacesAndNewlines), !wanted.isEmpty,
               let match = houseNumbers.first(where: { $0.caseInsensitiveCompare(wanted) == .orderedSame }) {
                house = match
            } else if let first = houseNumbers.first {
                house = first
            }
        }
        if startWithFeed { isFeed = true }
        if startWithMedicine { isFeed = false }
        bundle = await StorageBundle.load(store.api)
    }

    private func reloadCatalogs() async {
        if let items: [StCatalogItem] = try? await store.api.get("/api/storage/catalogs") {
            bundle.catalogs = items
        }
    }

    // MARK: catalog actions (Android: StorageSyncRepository.saveCatalogChange / deleteCatalogChange)

    private func putCatalog(_ kind: StCat.Kind, _ value: String) async throws {
        try await store.api.sendJSON("PUT", "/api/storage/catalogs", [
            "catalogType": kind.serverType,
            "value": StCat.toServer(kind, value),
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ])
    }

    private func normalizedInput(_ kind: StCat.Kind, _ raw: String) -> String {
        kind == .medTypes ? StCat.displayMedType(StCat.storedMedType(raw)) : raw
    }

    private func catalogAdd() async {
        let kind = dialogKind
        let raw = trimmed(dialogText)
        if raw.isEmpty { toastMessage = AL.t("value_empty"); return }
        let value = normalizedInput(kind, raw)
        if options(for: kind).contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) {
            toastMessage = AL.t("value_exists")
            return
        }
        do {
            try await putCatalog(kind, value)
            hidden[kind.serverType]?.remove(value.lowercased())
            await reloadCatalogs()
            setSelection(kind, value)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
        }
    }

    private func catalogEdit() async {
        let kind = dialogKind
        let old = trimmed(selection(kind))
        let raw = trimmed(dialogText)
        if raw.isEmpty { toastMessage = AL.t("value_empty"); return }
        let newValue = normalizedInput(kind, raw)
        let duplicate = options(for: kind).contains {
            $0.caseInsensitiveCompare(newValue) == .orderedSame && $0.caseInsensitiveCompare(old) != .orderedSame
        }
        if duplicate { toastMessage = AL.t("value_exists"); return }
        do {
            try await putCatalog(kind, newValue)
            let same = old.caseInsensitiveCompare(newValue) == .orderedSame
            await reloadCatalogs()
            if !same && !StCat.isBuiltIn(kind, old) {
                for id in StCat.ids(kind, value: old, in: bundle.catalogs) {
                    _ = try? await store.api.send("DELETE", "/api/storage/catalogs/\(id)")
                }
                await reloadCatalogs()
            }
            setSelection(kind, newValue)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
        }
    }

    private func catalogDelete() async {
        let kind = dialogKind
        let old = trimmed(selection(kind))
        setSelection(kind, "")
        if StCat.isBuiltIn(kind, old) {
            // Built-in values are not stored on the server: they are only hidden here.
            hidden[kind.serverType, default: []].insert(old.lowercased())
            return
        }
        await reloadCatalogs()
        for id in StCat.ids(kind, value: old, in: bundle.catalogs) {
            _ = try? await store.api.send("DELETE", "/api/storage/catalogs/\(id)")
        }
        await reloadCatalogs()
    }

    // MARK: save feed (Android: btnSaveFeed)

    private func shortNumber(_ v: Double) -> String { StFmt.qty(v) }

    private func saveFeed() async {
        if busy { return }
        qtyError = nil
        siloError = nil
        guard let amount = DLNum.parseDouble(qty), amount > 0 else {
            qtyError = AL.t("value_range_error")
            return
        }
        busy = true
        defer { busy = false }

        // Fresh balances: another device may have changed the silo since this screen opened.
        bundle = await StorageBundle.load(store.api)

        let houseNo = trimmed(house)
        let siloNo = trimmed(silo)
        guard let capacity = StSilo.capacities(houseInfo)[siloNo] else {
            siloError = AL.f("silo_capacity_not_found", siloNo)
            return
        }
        if amount > capacity {
            qtyError = StX.f("silo_max", shortNumber(amount), siloNo, shortNumber(capacity))
            return
        }

        let day = DLDay.millis(date)
        let delivered = bundle.delivered(house: houseNo, silo: siloNo, to: day)
        let used = bundle.consumed(house: houseNo, silo: siloNo, to: day)
        let balance = max(0, delivered - used)
        let free = max(0, capacity - balance)
        if amount > free {
            qtyError = StX.f("silo_free", siloNo, shortNumber(balance), shortNumber(free))
            return
        }

        let body = StFeed.body(id: StFmt.newId(), house: houseNo, day: day, supplier: trimmed(supplier),
                               feedType: trimmed(feedType), silo: siloNo, quantity: amount,
                               updatedAt: StFmt.nowMillis())
        do {
            try await store.api.sendJSON("PUT", "/api/storage/feed", body)
        } catch {
            rejected = StFmt.reason(error)
            return
        }

        toastMessage = AL.t("saved_feed_synced")
        supplier = ""
        feedType = ""
        silo = ""
        qty = ""
        qtyError = nil
        siloError = nil
        bundle = await StorageBundle.load(store.api)
    }

    // MARK: save pharmacy (Android: btnSavePharmacy)

    private func savePharmacy() async {
        if busy { return }
        guard pharmacyValid, let amount = DLNum.parseDouble(medQty) else {
            toastMessage = AL.t("storage_form_incomplete")
            return
        }
        busy = true
        defer { busy = false }

        let code = StCat.storedMedType(trimmed(medType))
        let category = code == "vaccine" ? "vaccine" : (code == "disinfectant" ? "disinfectant" : "medicine")
        let target = code == "vaccine" ? "vaccination" : (code == "disinfectant" ? "disinfection" : "treatment")

        let item = StPharm(
            id: StFmt.newId(), house: trimmed(house), day: DLDay.millis(date),
            category: category, target: target, medicineType: code,
            medicineName: trimmed(medName), quantity: amount, unit: trimmed(medUnit),
            vet: trimmed(vet), withdrawalDays: code == "disinfectant" ? 0 : (Int(trimmed(withdrawal)) ?? 0),
            dose1: DLNum.parseDouble(dose1), unit1: trimmed(doseUnit1),
            dose2: DLNum.parseDouble(dose2), unit2: trimmed(doseUnit2),
            doseTarget: trimmed(doseTarget), dosageText: dosagePreview)

        do {
            try await store.api.sendJSON("PUT", "/api/storage/pharmacy", item.body(updatedAt: StFmt.nowMillis()))
        } catch {
            rejected = StFmt.reason(error)
            return
        }

        toastMessage = AL.t("saved_pharmacy_synced")
        medType = ""
        medName = ""
        medQty = ""
        medUnit = ""
        dose1 = ""
        doseUnit1 = ""
        dose2 = ""
        doseUnit2 = ""
        doseTarget = ""
        vet = ""
        withdrawal = ""
        bundle = await StorageBundle.load(store.api)
    }
}
