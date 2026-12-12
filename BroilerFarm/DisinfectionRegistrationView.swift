import SwiftUI

/// Date field that starts empty (Android: etDate has no default on the disinfection form).
struct DisDateField: View {
    let label: String
    @Binding var date: Date?

    @State private var showSheet = false

    var body: some View {
        StLabeled(label: label) {
            Button { showSheet = true } label: {
                StFieldBox(value: date.map { DLDay.format($0, "dd.MM.yy") } ?? "", icon: "ic_calendar")
            }
        }
        .sheet(isPresented: $showSheet) {
            VStack {
                DatePicker("", selection: Binding(
                    get: { date ?? Date() },
                    set: { value in
                        date = value
                        showSheet = false
                    }
                ), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(MC.teal)
                    .padding()
                Spacer(minLength: 0)
            }
            .presentationDetents([.medium])
        }
    }
}

/// Android: DisinfectionRegistrationActivity + activity_disinfection_registration.xml (also the edit screen).
struct DisinfectionRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var auth: AuthService
    @Environment(\.dismiss) private var dismiss

    /// Record being edited (Android: extra editDisinfectionId); nil for a new record.
    var edit: DisRecord? = nil

    @State private var date: Date?
    @State private var house = ""
    @State private var area = ""
    @State private var product = ""
    @State private var dosage = ""
    @State private var method = ""
    @State private var used = ""
    @State private var usedUnit = AL.t("unit_ml")
    @State private var responsible = ""
    @State private var exposure = ""

    @State private var bundle = DisBundle()
    @State private var methods: [String] = []
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var shortage: String?
    @State private var goStorage = false
    @State private var showHelp = false
    @State private var loadedEdit = false

    // method dialogs (Android: showAddMethodDialog / long-press edit & delete)
    @State private var showAdd = false
    @State private var showEditMethod = false
    @State private var showDeleteMethod = false
    @State private var dialogText = ""

    // MARK: derived

    private var uid: String { auth.session?.uid ?? "" }

    private var responsibleKey: String { "bfm.disinfection.responsible." + uid }

    /// Everyone entered before: from the farm's disinfection records plus the names saved on this phone.
    private var responsibleNames: [String] {
        var seen = Set<String>()
        var out: [String] = []
        let saved = UserDefaults.standard.stringArray(forKey: responsibleKey) ?? []
        let fromRecords = bundle.records.sorted { $0.dateMillis > $1.dateMillis }.map { $0.responsiblePerson }
        for raw in saved + fromRecords {
            let n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { out.append(n) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }

    private func rememberResponsible(_ name: String) {
        let n = trimmed(name)
        guard !n.isEmpty else { return }
        var list = UserDefaults.standard.stringArray(forKey: responsibleKey) ?? []
        if !list.contains(where: { $0.lowercased() == n.lowercased() }) {
            list.append(n)
            UserDefaults.standard.set(list, forKey: responsibleKey)
        }
    }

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

    private var units: [String] {
        [AL.t("unit_ml"), AL.t("unit_l"), AL.t("unit_g"), AL.t("unit_kg")]
    }

    private var areaValue: Double? { DLNum.parseDouble(area) }
    private var usedValue: Double? { DLNum.parseDouble(used) }
    private var exposureValue: Double? { DLNum.parseDouble(exposure) }

    /// Exposure is required for new records; an old record saved before the field existed may stay without it.
    private var exposureValid: Bool {
        if let e = exposureValue { return e > 0 }
        if let old = edit { return old.exposureHours == nil && trimmed(exposure).isEmpty }
        return false
    }

    private var formValid: Bool {
        let areaOk: Bool = (areaValue ?? 0) > 0
        let usedOk: Bool = (usedValue ?? 0) > 0
        let texts: Bool = !trimmed(house).isEmpty && !trimmed(product).isEmpty
            && !trimmed(dosage).isEmpty && !trimmed(method).isEmpty && !trimmed(usedUnit).isEmpty
        return date != nil && areaOk && usedOk && texts && exposureValid
    }

    private struct Summary {
        let line: String
        let exposure: String?
        let stock: String
        let enough: Bool
    }

    /// Android: updateSummary
    private var summary: Summary? {
        let name = trimmed(product)
        guard !name.isEmpty, let amount = usedValue, amount > 0, !trimmed(usedUnit).isEmpty else { return nil }
        guard let stock = bundle.latest(name) else { return nil }

        var available = stock.quantity
        if let old = edit, let previous = bundle.latest(old.productName), previous.clientPharmacyId == stock.clientPharmacyId {
            available += DisCalc.convert(old.disinfectantUsed, from: old.disinfectantUnit, to: stock.unit)
        }
        let after = available - DisCalc.convert(amount, from: usedUnit, to: stock.unit)

        let line = AL.f("mx_ds_summary_line", name, DisCalc.trim(amount), usedUnit,
                        areaValue.map { DisCalc.trim($0) } ?? "\u{2014}")
        var exposureLine: String? = nil
        if let e = exposureValue, e > 0 { exposureLine = AL.f("mx_ds_summary_exposure", DisCalc.trim(e)) }
        if after >= 0 {
            return Summary(line: line, exposure: exposureLine,
                           stock: AL.f("mx_summary_stock_after", DisCalc.trim(after), stock.unit), enough: true)
        }
        return Summary(line: line, exposure: exposureLine,
                       stock: AL.f("mx_summary_stock_short", DisCalc.trim(available), stock.unit), enough: false)
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("disinfection"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    form
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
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
        .stockShortageAlert($shortage) { goStorage = true }
        .navigationDestination(isPresented: $goStorage) {
            StorageRegistrationView(initialHouse: trimmed(house), startWithMedicine: true)
        }
        // Back from the Storage: the balances are fresh, so the red shortage line goes away.
        .onChange(of: goStorage) { _, open in
            if !open { Task { bundle = await DisBundle.load(store.api) } }
        }
        .keyboardOKToolbar()
        .task { await start() }
        .alert(AL.t("disinfection_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("disinfection_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("add_method_disinfection"), isPresented: $showAdd) {
            TextField(AL.t("method_of_disinfection"), text: $dialogText)
            Button(AL.t("add_action")) { addMethod() }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("edit_item_title"), isPresented: $showEditMethod) {
            TextField(AL.t("method_of_disinfection"), text: $dialogText)
            Button(AL.t("save_button")) { editMethod() }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("delete_item_title"), isPresented: $showDeleteMethod) {
            Button(AL.t("delete_button"), role: .destructive) { deleteMethod() }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text(AL.f("delete_item_message", trimmed(method)))
        }
    }

    // MARK: form

    @ViewBuilder
    private var form: some View {
        HStack(alignment: .top, spacing: 12) {
            DisDateField(label: AL.t("date"), date: $date)
            StLabeled(label: AL.t("select_house")) {
                StPicker(placeholder: "-", value: house, options: houseNumbers) { picked in
                    house = picked
                    pickHouse()
                }
            }
        }

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("area_m2")) {
                StTextBox(placeholder: "0", text: $area, keyboard: .decimalPad)
            }
            .frame(maxWidth: 140)
            StLabeled(label: AL.t("product_name")) {
                StPicker(placeholder: "-", value: product, options: bundle.productNames) { picked in
                    product = picked
                    autoFill()
                }
            }
        }
        .padding(.top, 12)

        StLabeled(label: AL.t("dosage")) {
            DisDoseBox(text: $dosage)
        }
        .padding(.top, 12)

        StLabeled(label: AL.t("method_of_disinfection")) {
            HStack(spacing: 10) {
                methodMenu
                StAddButton {
                    dialogText = ""
                    showAdd = true
                }
            }
        }
        .padding(.top, 12)

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("disinfectant_used")) {
                StTextBox(placeholder: "0", text: $used, keyboard: .decimalPad)
            }
            StLabeled(label: AL.t("unit")) {
                StPicker(placeholder: "-", value: usedUnit, options: units) { usedUnit = $0 }
            }
            .frame(maxWidth: 120)
        }
        .padding(.top, 12)

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("mx_ds_exposure")) {
                StTextBox(placeholder: "0", text: $exposure, keyboard: .decimalPad)
            }
            .frame(maxWidth: 140)
            StLabeled(label: AL.t("responsible_person")) {
                HStack(spacing: 8) {
                    StTextBox(placeholder: "", text: $responsible)
                    // Names typed before are offered as a list (saved with every record).
                    if !responsibleNames.isEmpty {
                        Menu {
                            ForEach(responsibleNames, id: \.self) { name in
                                Button(name) { responsible = name }
                            }
                        } label: {
                            AIcon(name: "ic_chevron_down", size: 20)
                                .frame(width: 44, height: 48)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.stroke, lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(.top, 12)

        if let s = summary {
            summaryCard(s)
                .padding(.top, 16)
        }
    }

    private func summaryCard(_ s: Summary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(AL.t("mx_summary_title"))
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(MC.summaryTitle)
            Text(s.line)
                .font(.system(size: 13))
                .foregroundColor(MC.text)
            if let e = s.exposure {
                Text(e)
                    .font(.system(size: 13))
                    .foregroundColor(MC.text)
            }
            if s.enough {
                Text(s.stock)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(AT.green)
            } else {
                // A shortage: tapping it opens the Storage screen to register the missing disinfectant.
                Button { goStorage = true } label: {
                    Text(s.stock + "  \u{2022}  " + AL.t("stock_alert_open_storage") + " \u{203A}")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: 0xC62828))
                        .underline()
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.summaryFill))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MC.summaryStroke, lineWidth: 1))
    }

    // MARK: methods

    private var methodMenu: some View {
        let current = trimmed(method)
        let known = methods.contains { $0.caseInsensitiveCompare(current) == .orderedSame }
        return Menu {
            ForEach(methods, id: \.self) { item in
                Button(item) { method = item }
            }
            if known {
                Divider()
                Button(AL.t("edit_button")) {
                    dialogText = current
                    showEditMethod = true
                }
                Button(AL.t("delete_button"), role: .destructive) { showDeleteMethod = true }
            }
        } label: {
            StFieldBox(value: method, placeholder: "-")
        }
    }

    private func addMethod() {
        let name = trimmed(dialogText)
        if name.isEmpty {
            toastMessage = AL.t("value_empty")
            return
        }
        if methods.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            toastMessage = AL.t("already_exists")
            return
        }
        methods = DisMethods.normalized(methods + [name])
        DisMethods.save(uid, methods)
        method = name
        toastMessage = AL.t("added")
    }

    private func editMethod() {
        let old = trimmed(method)
        let name = trimmed(dialogText)
        if name.isEmpty {
            toastMessage = AL.t("value_empty")
            return
        }
        let duplicate = methods.contains {
            $0.caseInsensitiveCompare(name) == .orderedSame && $0.caseInsensitiveCompare(old) != .orderedSame
        }
        if duplicate {
            toastMessage = AL.t("already_exists")
            return
        }
        guard let index = methods.firstIndex(where: { $0.caseInsensitiveCompare(old) == .orderedSame }) else { return }
        methods[index] = name
        methods = DisMethods.normalized(methods)
        DisMethods.save(uid, methods)
        method = name
        toastMessage = AL.t("dropdown_updated")
    }

    private func deleteMethod() {
        let old = trimmed(method)
        methods = methods.filter { $0.caseInsensitiveCompare(old) != .orderedSame }
        DisMethods.save(uid, methods)
        method = ""
        toastMessage = AL.t("dropdown_deleted")
    }

    // MARK: bottom bar

    private var bottomBar: some View {
        VStack(spacing: 0) {
            StSaveButton(title: AL.t(edit == nil ? "mx_ds_save" : "update_record"), enabled: formValid, busy: busy) {
                Task { await save() }
            }
            NavigationLink(value: Route.disinfectionRecords) {
                Text(AL.t("mx_view_records"))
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

    // MARK: loading and autofill

    private func start() async {
        methods = DisMethods.load(uid)
        if store.houses.isEmpty || store.flocks.isEmpty { await store.load() }
        bundle = await DisBundle.load(store.api)

        if let record = edit, !loadedEdit {
            loadedEdit = true
            date = Date(timeIntervalSince1970: Double(record.dateMillis) / 1000)
            house = record.houseNumber
            area = DisCalc.trim(record.areaM2)
            product = record.productName
            dosage = record.dosage
            method = record.method
            used = DisCalc.trim(record.disinfectantUsed)
            usedUnit = DisCalc.localUnit(DisCalc.unitCode(record.disinfectantUnit))
            responsible = record.responsiblePerson
            exposure = record.exposureHours.map { DisCalc.trim($0) } ?? ""
        }
    }

    /// Android: house picked -> area of the house, then the dose is calculated.
    private func pickHouse() {
        let number = trimmed(house)
        if number.isEmpty { return }
        if let found = store.houses.first(where: { sameHouse($0.houseNumber, number) }) {
            area = DisCalc.trim(found.areaM2)
            autoFill()
        } else {
            area = ""
            toastMessage = AL.t("select_house_number")
        }
    }

    /// Android: tryAutoFillDisinfectant
    private func autoFill() {
        let name = trimmed(product)
        guard !name.isEmpty, let squareMeters = areaValue, squareMeters > 0 else { return }
        guard let item = bundle.latest(name) else {
            toastMessage = AL.t("disinfectant_not_found")
            return
        }
        dosage = DisCalc.dosageText(item)
        usedUnit = DisCalc.localUnit(DisCalc.unitCode(item.unit))
        if let result = DisCalc.autoUsed(item, area: squareMeters) {
            let converted = DisCalc.convert(result.value, from: result.unit, to: item.unit)
            used = DisCalc.trim(converted)
            toastMessage = AL.t("disinfectant_used_auto")
        }
    }

    // MARK: save (Android: btnSave / saveDisinfectionTransaction)

    private func save() async {
        if busy { return }
        guard formValid, let day = date, let squareMeters = areaValue, let amount = usedValue else {
            toastMessage = AL.t("storage_form_incomplete")
            return
        }
        busy = true
        defer { busy = false }

        let houseNo = trimmed(house)
        let name = trimmed(product)
        let exposureHours = exposureValue

        // Fresh balances: another device may have used the same disinfectant in the meantime.
        let fresh = await DisBundle.load(store.api)
        bundle = fresh

        // Android: the newest flock number of the house.
        let flockNo = store.flocks.filter { sameHouse($0.house, houseNo) && !$0.deleted }.map { $0.flockNo }.max()
        guard let flockNumber = flockNo else {
            toastMessage = AL.t("no_flock_found_for_selected_house")
            return
        }
        guard let stock = fresh.latest(name) else {
            toastMessage = AL.t("disinfectant_not_found")
            return
        }

        let newUse = DisCalc.convert(amount, from: usedUnit, to: stock.unit)
        let dayMillis = DLDay.millis(day)

        do {
            if let old = edit {
                guard let oldStock = fresh.latest(old.productName) else {
                    toastMessage = AL.t("original_disinfectant_not_found")
                    return
                }
                var available = stock.quantity
                if stock.clientPharmacyId == oldStock.clientPharmacyId {
                    available += DisCalc.convert(old.disinfectantUsed, from: old.disinfectantUnit, to: oldStock.unit)
                }
                if available < newUse {
                    shortage = AL.f("not_enough_disinfectant_full", DisCalc.trim(available), stock.unit)
                    return
                }
                try await DisApi.edit(store.api, record: old, used: amount, usedUnit: trimmed(usedUnit),
                                      house: houseNo, flockNo: flockNumber, day: dayMillis, area: squareMeters,
                                      product: name, dosage: trimmed(dosage), method: trimmed(method),
                                      responsible: trimmed(responsible), exposure: exposureHours)
            } else {
                if stock.quantity < newUse {
                    shortage = AL.f("not_enough_disinfectant_full", DisCalc.trim(stock.quantity), stock.unit)
                    return
                }
                try await DisApi.create(store.api, stock: stock, used: amount, usedUnit: trimmed(usedUnit),
                                        house: houseNo, flockNo: flockNumber, day: dayMillis, area: squareMeters,
                                        product: name, dosage: trimmed(dosage), method: trimmed(method),
                                        responsible: trimmed(responsible), exposure: exposureHours)
            }
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }

        toastMessage = AL.t(edit == nil ? "disinfection_saved_ok" : "disinfection_updated_ok")
        if edit != nil {
            try? await Task.sleep(nanoseconds: 700_000_000)
            dismiss()
        } else {
            clearForm()
            bundle = await DisBundle.load(store.api)
        }
    }

    private func clearForm() {
        date = nil
        house = ""
        area = ""
        product = ""
        dosage = ""
        method = ""
        used = ""
        usedUnit = AL.t("unit_ml")
        rememberResponsible(responsible)
        responsible = ""
        exposure = ""
    }
}

/// Dosage field: teal fill, bold teal text (Android: bg_med_dose).
struct DisDoseBox: View {
    @Binding var text: String

    var body: some View {
        TextField("", text: $text)
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(MC.save)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xBFE6E0), lineWidth: 1))
    }
}
