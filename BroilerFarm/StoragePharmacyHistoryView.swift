import SwiftUI

/// Optional date (Android: filter dialog fields; empty = no limit).
struct StOptionalDate: View {
    let label: String
    @Binding var date: Date?

    var body: some View {
        StLabeled(label: label) {
            if let current = date {
                HStack(spacing: 10) {
                    DatePicker("", selection: Binding(get: { current }, set: { date = $0 }), displayedComponents: .date)
                        .labelsHidden()
                        .tint(MC.teal)
                    Spacer()
                    Button { date = nil } label: {
                        Text("\u{2715}")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(MC.sub)
                            .frame(width: 40, height: 40)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.stroke, lineWidth: 1))
            } else {
                Button { date = Date() } label: {
                    StFieldBox(value: "", placeholder: "\u{2014}", icon: "ic_calendar")
                }
            }
        }
    }
}

/// Android: StoragePharmacyHistoryActivity (activity_medicine_records + item_storage_pharmacy_history).
struct StoragePharmacyHistoryView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = StorageBundle()
    @State private var search = ""
    @State private var houseFilter: String?
    @State private var typeFilter: String?
    @State private var from: Date?
    @State private var to: Date?

    @State private var showFilters = false
    @State private var showHelp = false
    @State private var toastMessage: String?
    @State private var editItem: StPharm?
    @State private var deleteItem: StPharm?
    @State private var rejected: String?

    // draft values of the filter sheet
    @State private var draftHouse: String?
    @State private var draftType: String?
    @State private var draftFrom: Date?
    @State private var draftTo: Date?

    // MARK: derived

    private var baseItems: [StPharm] {
        bundle.pharmacy
            .filter { item in
                if let houseFilter, item.houseNumber != houseFilter { return false }
                if let typeFilter, item.medicineType != typeFilter { return false }
                if let from, item.dateDayMillis < DLDay.millis(from) { return false }
                if let to, item.dateDayMillis > DLDay.millis(to) { return false }
                return true
            }
            .sorted { a, b in
                if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis > b.dateDayMillis }
                return a.clientPharmacyId > b.clientPharmacyId
            }
    }

    private var visibleItems: [StPharm] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return baseItems }
        return baseItems.filter {
            $0.medicineName.lowercased().contains(q) || $0.medicineType.lowercased().contains(q)
                || StCat.localizedMedType($0.medicineType).lowercased().contains(q)
                || $0.houseNumber.lowercased().contains(q) || $0.veterinarianName.lowercased().contains(q)
                || $0.unit.lowercased().contains(q)
        }
    }

    private var activeFilters: Int {
        [houseFilter != nil, typeFilter != nil, from != nil, to != nil].filter { $0 }.count
    }

    private var houseOptions: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for item in bundle.pharmacy where !item.houseNumber.isEmpty {
            if seen.insert(item.houseNumber).inserted { list.append(item.houseNumber) }
        }
        return list.sorted { (Int($0) ?? Int.max, $0) < (Int($1) ?? Int.max, $1) }
    }

    private var typeOptions: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for item in bundle.pharmacy where !item.medicineType.isEmpty {
            if seen.insert(item.medicineType).inserted { list.append(item.medicineType) }
        }
        return list.sorted()
    }

    private func typeLabel(_ code: String) -> String {
        let name = StCat.localizedMedType(code)
        switch StCat.canonicalMedType(code) {
        case "disinfectant": return "\u{1F9F4} \(name)"
        case "vaccine": return "\u{1F489} \(name)"
        case "antibiotic": return "\u{1F48A} \(name)"
        case "vitamin": return "\u{1F34B} \(name)"
        case "probiotic": return "\u{1F9A0} \(name)"
        case "coccidiostat": return "\u{1F6E1}\u{FE0F} \(name)"
        case "enzyme": return "\u{2697}\u{FE0F} \(name)"
        case "acidifier": return "\u{1F9EA} \(name)"
        case "electrolyte": return "\u{26A1} \(name)"
        case "painkiller": return "\u{1F489} \(name)"
        default: return name
        }
    }

    // MARK: body

    var body: some View {
        let items = visibleItems
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("storage_pharmacy_history"), onBack: { dismiss() }, onHelp: { showHelp = true })

            HStack(spacing: 10) {
                TextField(AL.t("search_medicine"), text: $search)
                    .font(.system(size: 14))
                    .foregroundColor(.black)
                    .autocorrectionDisabled()
                AIcon(name: "ic_search", size: 24)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 6)

            Button {
                draftHouse = houseFilter
                draftType = typeFilter
                draftFrom = from
                draftTo = to
                showFilters = true
            } label: {
                HStack(spacing: 8) {
                    AIcon(name: "ic_filter", size: 22)
                    Text(AL.t("filters"))
                        .font(.system(size: 14))
                        .foregroundColor(MC.text)
                    if activeFilters > 0 {
                        Text("\(activeFilters)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Circle().fill(MC.teal))
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            HStack {
                Text(AL.f("mx_ph_total", items.count))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(MC.teal))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            if items.isEmpty && bundle.loaded {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(items) { card($0) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .refreshable { bundle = await StorageBundle.load(store.api) }
            }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .keyboardOKToolbar()
        .task {
            if store.houses.isEmpty { await store.load() }
            bundle = await StorageBundle.load(store.api)
        }
        .sheet(isPresented: $showFilters) { filterSheet }
        .sheet(item: $editItem) { item in
            StPharmEditSheet(item: item) { updated in
                Task { await save(updated) }
            }
        }
        .alert(AL.t("storage_pharmacy_history_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("storage_pharmacy_history_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("delete_medicine_title"),
               isPresented: Binding(get: { deleteItem != nil }, set: { if !$0 { deleteItem = nil } }),
               presenting: deleteItem) { target in
            Button(AL.t("yes"), role: .destructive) { Task { await remove(target) } }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: { _ in
            Text(AL.t("delete_medicine_message"))
        }
        .alert(AL.t("storage_rejected_title"),
               isPresented: Binding(get: { rejected != nil }, set: { if !$0 { rejected = nil } })) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(rejected ?? "")
        }
    }

    // MARK: pieces

    private var emptyState: some View {
        let filtered = !search.trimmingCharacters(in: .whitespaces).isEmpty || activeFilters > 0
        return VStack(spacing: 8) {
            Spacer(minLength: 30)
            Text(AL.t(filtered ? "mx_empty_filtered_title" : "mx_ph_empty_title"))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(MC.text)
            Text(AL.t(filtered ? "mx_empty_filtered_sub" : "mx_ph_empty_sub"))
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
                .multilineTextAlignment(.center)
            if filtered {
                Button {
                    search = ""
                    houseFilter = nil
                    typeFilter = nil
                    from = nil
                    to = nil
                } label: {
                    Text(AL.t("mx_reset_filters"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
                .padding(.top, 6)
            }
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
    }

    private func card(_ item: StPharm) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(typeLabel(item.medicineType))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(MC.save)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MC.addFill))
                Spacer()
                Button { editItem = item } label: {
                    AIcon(name: "ic_edit", size: 22).frame(width: 44, height: 44)
                }
                Button { confirmDelete(item) } label: {
                    AIcon(name: "ic_delete", size: 22).frame(width: 44, height: 44)
                }
            }
            Text(item.medicineName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.trailing, 8)
            Text("\(StFmt.trimmed(item.quantity)) \(item.unit)")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(AT.green)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xDDF3E4)))
                .padding(.top, 6)
            if !item.dosageText.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(item.dosageText)
                    .font(.system(size: 12))
                    .foregroundColor(MC.sub)
                    .padding(.top, 8)
            }
            Text(StFmt.day(item.dateDayMillis))
                .font(.system(size: 13))
                .foregroundColor(MC.text)
                .padding(.top, 8)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
    }

    private var filterSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AL.t("filters"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
            StLabeled(label: AL.t("house_no").trimmingCharacters(in: .whitespaces)) {
                StPicker(placeholder: AL.t("all"), value: draftHouse ?? AL.t("all"),
                         options: [AL.t("all")] + houseOptions) { picked in
                    draftHouse = picked == AL.t("all") ? nil : picked
                }
            }
            StLabeled(label: AL.t("medicine_type")) {
                Menu {
                    Button(AL.t("all")) { draftType = nil }
                    ForEach(typeOptions, id: \.self) { code in
                        Button(StCat.localizedMedType(code)) { draftType = code }
                    }
                } label: {
                    StFieldBox(value: draftType.map { StCat.localizedMedType($0) } ?? AL.t("all"), placeholder: AL.t("all"))
                }
            }
            StOptionalDate(label: AL.t("date_from"), date: $draftFrom)
            StOptionalDate(label: AL.t("date_to"), date: $draftTo)
            HStack(spacing: 12) {
                Button {
                    houseFilter = nil
                    typeFilter = nil
                    from = nil
                    to = nil
                    showFilters = false
                } label: {
                    Text(AL.t("reset"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AT.tealText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                }
                Button {
                    houseFilter = draftHouse
                    typeFilter = draftType
                    from = draftFrom
                    to = draftTo
                    showFilters = false
                } label: {
                    Text(AL.t("apply"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationDetents([.large])
    }

    // MARK: actions

    private func confirmDelete(_ item: StPharm) {
        if bundle.usedMedicineNames.contains(item.medicineName.lowercased()) {
            toastMessage = AL.t("medicine_already_used_delete_blocked")
            return
        }
        deleteItem = item
    }

    private func remove(_ item: StPharm) async {
        do {
            try await store.api.send("DELETE", "/api/storage/pharmacy/\(item.clientPharmacyId)")
            toastMessage = AL.t("storage_delete_synced")
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
        }
        bundle = await StorageBundle.load(store.api)
    }

    private func save(_ item: StPharm) async {
        do {
            try await store.api.sendJSON("PUT", "/api/storage/pharmacy", item.body(updatedAt: StFmt.nowMillis()))
            toastMessage = AL.t("storage_edit_synced")
        } catch {
            rejected = StFmt.reason(error)
        }
        bundle = await StorageBundle.load(store.api)
    }
}

/// Android: dialog_edit_storage_pharmacy (name, quantity, unit, veterinarian, withdrawal, dosage).
struct StPharmEditSheet: View {
    @Environment(\.dismiss) private var dismiss

    let item: StPharm
    let onSave: (StPharm) -> Void

    @State private var name = ""
    @State private var qty = ""
    @State private var unit = ""
    @State private var vet = ""
    @State private var withdrawal = ""
    @State private var dose1 = ""
    @State private var unit1 = ""
    @State private var dose2 = ""
    @State private var unit2 = ""
    @State private var target = ""
    @State private var loaded = false

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            Text(AL.t("edit_medicine"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.top, 20)
                .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    StLabeled(label: AL.t("hint_medicine_name")) {
                        StTextBox(text: $name)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        StLabeled(label: AL.t("hint_quantity")) { StTextBox(text: $qty, keyboard: .decimalPad) }
                        StLabeled(label: AL.t("hint_unit")) { StTextBox(text: $unit) }
                    }
                    HStack(alignment: .top, spacing: 12) {
                        StLabeled(label: AL.t("hint_veterinarian")) { StTextBox(text: $vet) }
                        StLabeled(label: AL.t("hint_withdrawal_days")) { StTextBox(text: $withdrawal, keyboard: .numberPad) }
                    }
                    Text(AL.t("mx_ph_dosage"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(MC.sub)
                        .padding(.top, 4)
                    HStack(alignment: .top, spacing: 12) {
                        StLabeled(label: AL.t("hint_dose_value_1")) { StTextBox(text: $dose1, keyboard: .decimalPad) }
                        StLabeled(label: AL.t("hint_dose_unit_1")) { StTextBox(text: $unit1) }
                    }
                    HStack(alignment: .top, spacing: 12) {
                        StLabeled(label: AL.t("hint_dose_value_2")) { StTextBox(text: $dose2, keyboard: .decimalPad) }
                        StLabeled(label: AL.t("hint_dose_unit_2")) { StTextBox(text: $unit2) }
                    }
                    StLabeled(label: AL.t("hint_dose_target")) { StTextBox(text: $target) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Text(AL.t("cancel"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(AT.tealText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                }
                Button {
                    onSave(updated())
                    dismiss()
                } label: {
                    Text(AL.t("save"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.save))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .keyboardOKToolbar()
        .onAppear {
            if loaded { return }
            loaded = true
            name = item.medicineName
            qty = DLNum.input(item.quantity)
            unit = item.unit
            vet = item.veterinarianName
            withdrawal = String(item.withdrawalDays)
            dose1 = item.doseValue1.map { DLNum.input($0) } ?? ""
            unit1 = item.doseUnit1
            dose2 = item.doseValue2.map { DLNum.input($0) } ?? ""
            unit2 = item.doseUnit2
            target = item.doseTarget
        }
        .presentationDetents([.large])
    }

    /// Android: the dosage line is rebuilt only when all five parts are filled.
    private func updated() -> StPharm {
        var next = item
        next.medicineName = trimmed(name)
        next.quantity = DLNum.parseDouble(qty) ?? item.quantity
        next.unit = trimmed(unit)
        next.veterinarianName = trimmed(vet)
        next.withdrawalDays = Int(trimmed(withdrawal)) ?? item.withdrawalDays
        next.doseValue1 = DLNum.parseDouble(dose1)
        next.doseUnit1 = trimmed(unit1)
        next.doseValue2 = DLNum.parseDouble(dose2)
        next.doseUnit2 = trimmed(unit2)
        next.doseTarget = trimmed(target)
        let v1 = trimmed(dose1), u1 = trimmed(unit1), v2 = trimmed(dose2), u2 = trimmed(unit2), t = trimmed(target)
        if !v1.isEmpty && !u1.isEmpty && !v2.isEmpty && !u2.isEmpty && !t.isEmpty {
            next.dosageText = "\(v1) \(u1) / \(v2) \(u2) \(t)"
        } else {
            next.dosageText = ""
        }
        return next
    }
}
