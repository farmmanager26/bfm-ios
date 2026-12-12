import SwiftUI

/// A planned calendar event the form is opened for (Android: intent extras cal_event_id, cal_kind, cal_house ...).
struct MedCalendarPrefill: Hashable {
    var eventId: Int
    var kind: String          // TREATMENT | VACCINATION
    var house: String
    var disease: String
    var product: String
    var method: String
    var amount: Double
    var unit: String
    var days: Int
}

/// Field with a unit label on its right (Android: TextInputEditText + tvVaccineUnit / tvMedicineUnit).
struct MedUsedBox: View {
    @Binding var text: String
    let unit: String
    var keyboard: UIKeyboardType = .decimalPad

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("0", text: $text)
                .keyboardType(keyboard)
                .focused($focused)
                .font(.system(size: 15))
                .foregroundColor(MC.text)
                .autocorrectionDisabled()
            Text(unit)
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(focused ? MC.teal : MC.stroke, lineWidth: focused ? 2 : 1)
        )
    }
}

/// Android: MedicineActivity + activity_medicine.xml (vaccination and treatment tabs).
struct MedicineRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    /// Planned calendar event this form was opened for; nil when opened normally.
    var prefill: MedCalendarPrefill? = nil

    @State private var isVaccination = true

    // vaccination
    @State private var vDate = Date()
    @State private var vHouse = ""
    @State private var vDisease = ""
    @State private var vVaccine = ""
    @State private var vMethod = ""
    @State private var vUsed = ""

    // treatment
    @State private var tDate = Date()
    @State private var tHouse = ""
    @State private var tDisease = ""
    @State private var tMedicine = ""
    @State private var tDays = ""
    @State private var tUsed = ""

    @State private var bundle = MedBundle()
    @State private var removed: [String: Set<String>] = [:]
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var shortage: String?
    @State private var goStorage = false
    @State private var showHelp = false
    @State private var started = false
    @State private var calendarEventId = 0

    // planning a vaccination / treatment for a later day (same data as the Calendar and the website)
    @State private var planVM: CalendarVM?
    @State private var planPrefill = CalFormSheet.Prefill()
    @State private var showPlan = false

    // catalog dialogs (Android: showAddItemDialog / long-press edit & delete)
    @State private var dialogKind: MedCat.Kind = .disease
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

    private func options(_ kind: MedCat.Kind) -> [String] {
        MedCat.list(kind, bundle.catalogs, removed: removed[kind.serverType] ?? [])
    }

    private func selection(_ kind: MedCat.Kind) -> String {
        switch kind {
        case .disease: return vDisease
        case .method: return vMethod
        case .treatDisease: return tDisease
        }
    }

    private func setSelection(_ kind: MedCat.Kind, _ value: String) {
        switch kind {
        case .disease: vDisease = value
        case .method: vMethod = value
        case .treatDisease: tDisease = value
        }
    }

    private var vUsedValue: Double? { DLNum.parseDouble(vUsed) }
    private var tUsedValue: Double? { DLNum.parseDouble(tUsed) }
    private var tDaysValue: Int? { Int(trimmed(tDays)) }

    private var vaccinationValid: Bool {
        guard let used = vUsedValue else { return false }
        return !trimmed(vHouse).isEmpty && !trimmed(vDisease).isEmpty && !trimmed(vVaccine).isEmpty
            && !trimmed(vMethod).isEmpty && used >= 0 && used <= 100000
    }

    private var treatmentValid: Bool {
        guard let used = tUsedValue, let days = tDaysValue else { return false }
        return !trimmed(tHouse).isEmpty && !trimmed(tDisease).isEmpty && !trimmed(tMedicine).isEmpty
            && days >= 1 && days <= 14 && used >= 0 && used <= 100000
    }

    private var vItem: StPharm? {
        let name = trimmed(vVaccine)
        return name.isEmpty ? nil : bundle.latestVaccine(name)
    }

    private var tItem: StPharm? {
        let name = trimmed(tMedicine)
        return name.isEmpty ? nil : bundle.latestMedicine(name)
    }

    private func unitLabel(_ item: StPharm?) -> String {
        guard let item, !trimmed(item.unit).isEmpty else { return AL.t("medicine_unit_unknown") }
        return MedCalc.localUnit(MedCalc.unitCode(item.unit))
    }

    private func grouped(_ value: Int) -> String {
        String(value).reversed().enumerated().map { ($0.offset > 0 && $0.offset % 3 == 0) ? "\($0.element) " : "\($0.element)" }
            .reversed().joined().trimmingCharacters(in: .whitespaces)
    }

    /// Android: refreshTopInfoActual -> flock title, cycle day, actual birds on the selected day.
    private func topInfo(house: String, date: Date) -> (flock: String, day: String, birds: String) {
        let number = trimmed(house)
        guard !number.isEmpty, let flock = bundle.activeFlock(number) else {
            return (AL.t("flock_no"), AL.t("day"), AL.f("mx_birds_count", "0"))
        }
        let dayMillis = DLDay.millis(date)
        return (AL.f("flock_number_title", flock.flockNo),
                AL.f("day_value", bundle.dayNumber(flock, dayMillis: dayMillis)),
                AL.f("mx_birds_count", grouped(bundle.actualBirds(flock, dayMillis: dayMillis))))
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("medicine"), onBack: { dismiss() }, onHelp: { showHelp = true })

            StToggle(left: AL.t("vaccination"), right: AL.t("treatment"), isLeft: $isVaccination)
                .padding(.horizontal, 16)
                .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isVaccination { vaccinationForm } else { treatmentForm }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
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
            StorageRegistrationView(initialHouse: trimmed(isVaccination ? vHouse : tHouse), startWithMedicine: true)
        }
        // Back from the Storage: the balances are fresh, so the red shortage line goes away.
        .onChange(of: goStorage) { _, open in
            if !open { Task { bundle = await bundle.reloaded(store.api) } }
        }
        .keyboardOKToolbar()
        .sheet(isPresented: $showPlan, onDismiss: {
            if let t = planVM?.toast, t == AL.t("cal_saved") {
                toastMessage = t
                planVM?.toast = nil
            }
        }) {
            if let vm = planVM {
                CalFormSheet(vm: vm, existing: nil, copy: false, prefill: planPrefill)
            }
        }
        .task { await start() }
        .onChange(of: vDate) { _, _ in autoFillVaccination() }
        .onChange(of: tDate) { _, _ in autoFillTreatment() }
        .alert(AL.t(isVaccination ? "vaccination_help_title" : "treatment_help_title")
            .trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t(isVaccination ? "vaccination_help_text" : "treatment_help_text")
                .trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t(dialogKind.addTitleKey), isPresented: $showAdd) {
            TextField("", text: $dialogText)
            Button(AL.t("add_action")) { Task { await catalogAdd() } }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("edit_item_title"), isPresented: $showEdit) {
            TextField("", text: $dialogText)
            Button(AL.t("save_button")) { Task { await catalogEdit() } }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("delete_item_title"), isPresented: $showDelete) {
            Button(AL.t("delete_button"), role: .destructive) { Task { await catalogDelete() } }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text(AL.f("delete_item_message", trimmed(selection(dialogKind))))
        }
    }

    // MARK: info pill

    private func infoPill(house: String, date: Date) -> some View {
        let info = topInfo(house: house, date: date)
        return HStack(spacing: 0) {
            Circle().fill(Color(hex: 0x16A34A)).frame(width: 8, height: 8)
            Text(info.flock)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: 0x374151))
                .padding(.leading, 8)
            Text("\u{B7}").font(.system(size: 13)).foregroundColor(Color(hex: 0x9CA3AF)).padding(.horizontal, 6)
            Text(info.day)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: 0x374151))
            Text("\u{B7}").font(.system(size: 13)).foregroundColor(Color(hex: 0x9CA3AF)).padding(.horizontal, 6)
            Text(info.birds)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: 0x374151))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(Color(hex: 0xF3F5F4)))
        .overlay(Capsule().stroke(Color(hex: 0xE1E6E4), lineWidth: 1))
        .padding(.bottom, 12)
    }

    // MARK: catalog row (dropdown + add button; edit / delete live in the menu)

    private func catalogRow(_ kind: MedCat.Kind, label: String) -> some View {
        let list = options(kind)
        let current = trimmed(selection(kind))
        let known = list.contains { $0.caseInsensitiveCompare(current) == .orderedSame }
        return StLabeled(label: label) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(list, id: \.self) { item in
                        Button(item) { setSelection(kind, item) }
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
                    StFieldBox(value: selection(kind), placeholder: "")
                }
                StAddButton {
                    dialogKind = kind
                    dialogText = ""
                    showAdd = true
                }
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(MC.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }

    // MARK: vaccination tab

    @ViewBuilder
    private var vaccinationForm: some View {
        infoPill(house: vHouse, date: vDate)

        HStack(alignment: .top, spacing: 12) {
            StDateField(label: AL.t("date"), date: $vDate)
            StLabeled(label: AL.t("select_house")) {
                StPicker(placeholder: "-", value: vHouse, options: houseNumbers) { picked in
                    vHouse = picked
                    autoFillVaccination()
                }
            }
        }

        catalogRow(.disease, label: AL.t("disease")).padding(.top, 12)

        StLabeled(label: AL.t("vaccine_name")) {
            StPicker(placeholder: "", value: vVaccine, options: bundle.vaccineNames) { picked in
                vVaccine = picked
                autoFillVaccination()
            }
        }
        .padding(.top, 12)
        if let item = vItem { hint(MedCalc.dosageLabel(item)) }

        catalogRow(.method, label: AL.t("method_of_vaccination")).padding(.top, 12)

        StLabeled(label: AL.t("vaccine_used_doses")) {
            MedUsedBox(text: $vUsed, unit: unitLabel(vItem), keyboard: .decimalPad)
        }
        .padding(.top, 12)

        if let card = vaccinationSummary { summaryCard(lines: card).padding(.top, 16) }
    }

    // MARK: treatment tab

    @ViewBuilder
    private var treatmentForm: some View {
        infoPill(house: tHouse, date: tDate)

        HStack(alignment: .top, spacing: 12) {
            StDateField(label: AL.t("start_date"), date: $tDate)
            StLabeled(label: AL.t("select_house")) {
                StPicker(placeholder: "-", value: tHouse, options: houseNumbers) { picked in
                    tHouse = picked
                    if !trimmed(tMedicine).isEmpty { autoFillTreatment() }
                }
            }
        }

        catalogRow(.treatDisease, label: AL.t("disease")).padding(.top, 12)

        StLabeled(label: AL.t("medicine_name")) {
            StPicker(placeholder: "", value: tMedicine, options: bundle.treatmentNames) { picked in
                tMedicine = picked
                if trimmed(tHouse).isEmpty { tUsed = "" } else { autoFillTreatment() }
            }
        }
        .padding(.top, 12)
        if let item = tItem { hint(MedCalc.dosageLabel(item)) }

        HStack(alignment: .top, spacing: 12) {
            StLabeled(label: AL.t("treatment_duration_days"), error: daysError) {
                StTextBox(placeholder: "", text: $tDays, keyboard: .numberPad, error: daysError != nil)
            }
            StLabeled(label: AL.t("medicine_used"), error: usedError(tUsedValue, text: tUsed)) {
                MedUsedBox(text: $tUsed, unit: unitLabel(tItem), keyboard: .decimalPad)
            }
        }
        .padding(.top, 12)

        if let card = treatmentSummary { summaryCard(lines: card).padding(.top, 16) }
    }

    private var daysError: String? {
        let text = trimmed(tDays)
        if text.isEmpty { return nil }
        guard let days = Int(text), days > 0 else { return AL.t("treatment_days_invalid") }
        return days > 14 ? AL.t("treatment_days_max_14") : nil
    }

    private func usedError(_ value: Double?, text: String) -> String? {
        if trimmed(text).isEmpty { return nil }
        guard let v = value, v >= 0, v <= 100000 else { return AL.t("value_range_error") }
        return nil
    }

    // MARK: summary cards (Android: updateVaccinationSummary / updateTreatmentSummary / showStockLine)

    private struct SummaryLine: Identifiable {
        let id = UUID()
        let text: String
        let color: Color
        let bold: Bool
        /// A shortage line: tapping it opens the Storage screen to register the missing item.
        var isShortage = false
    }

    private func stockLine(_ item: StPharm, used: Double?) -> SummaryLine {
        let unit = MedCalc.localUnit(MedCalc.unitCode(item.unit))
        guard let used else {
            return SummaryLine(text: AL.f("mx_in_stock", MedCalc.trim(item.quantity), unit), color: MC.sub, bold: false)
        }
        let left = item.quantity - used
        if left >= 0 {
            let rounded = (left * 100).rounded() / 100
            return SummaryLine(text: AL.f("mx_summary_stock_after", MedCalc.trim(rounded), unit),
                               color: Color(hex: 0x2E7D32), bold: false)
        }
        return SummaryLine(text: AL.f("mx_summary_stock_short", MedCalc.trim(item.quantity), unit),
                           color: Color(hex: 0xC62828), bold: false, isShortage: true)
    }

    private var vaccinationSummary: [SummaryLine]? {
        let house = trimmed(vHouse)
        guard !house.isEmpty, let item = vItem else { return nil }
        let day = DLDay.format(vDate, "dd.MM")
        return [SummaryLine(text: AL.f("mx_summary_vaccination", day, house), color: MC.text, bold: false),
                stockLine(item, used: vUsedValue)]
    }

    private var treatmentSummary: [SummaryLine]? {
        guard let days = tDaysValue, days >= 1, days <= 14, let item = tItem else { return nil }
        let startMillis = DLDay.millis(tDate)
        let endMillis = MedRow.addDays(startMillis, days)
        func short(_ millis: Int) -> String {
            DLDay.format(Date(timeIntervalSince1970: Double(millis) / 1000), "dd.MM")
        }
        var lines = [SummaryLine(text: AL.f("mx_summary_treatment", short(startMillis), short(endMillis), days),
                                 color: MC.text, bold: false)]
        if item.withdrawalDays > 0 {
            lines.append(SummaryLine(text: AL.f("mx_summary_withdrawal", short(MedRow.addDays(startMillis, item.withdrawalDays))),
                                     color: Color(hex: 0xC62828), bold: false))
        } else {
            lines.append(SummaryLine(text: AL.t("mx_summary_no_withdrawal"), color: Color(hex: 0x2E7D32), bold: false))
        }
        lines.append(stockLine(item, used: tUsedValue))
        return lines
    }

    private func summaryCard(lines: [SummaryLine]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(AL.t("mx_summary_title"))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MC.summaryTitle)
            ForEach(lines) { line in
                if line.isShortage {
                    Button { goStorage = true } label: {
                        Text(line.text + "  \u{2022}  " + AL.t("stock_alert_open_storage") + " \u{203A}")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(line.color)
                            .underline()
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(line.text)
                        .font(.system(size: 13, weight: line.bold ? .bold : .regular))
                        .foregroundColor(line.color)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.summaryFill))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.summaryStroke, lineWidth: 1))
    }

    // MARK: bottom bar

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Button { openPlan() } label: {
                HStack(spacing: 8) {
                    AIcon(name: "ic_calendar", size: 18)
                    Text(PY.t(isVaccination ? "p18_plan_vaccination" : "p18_plan_treatment"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(MC.save)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MC.teal, lineWidth: 1.5))
            }
            .padding(.bottom, 4)
            NavigationLink(value: isVaccination ? Route.vaccinationRecords : Route.treatmentRecords) {
                Text(AL.t("mx_view_records"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(MC.save)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            StSaveButton(title: AL.t(isVaccination ? "mx_save_vaccination" : "mx_save_treatment"),
                         enabled: isVaccination ? vaccinationValid : treatmentValid, busy: busy) {
                Task { if isVaccination { await saveVaccination() } else { await saveTreatment() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(AT.screenBg)
    }

    // MARK: plan for a later day

    private func openPlan() {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: DLDay.start(Date())) ?? Date()
        let chosen = isVaccination ? vDate : tDate
        var pre = CalFormSheet.Prefill()
        pre.kind = isVaccination ? "VACCINATION" : "TREATMENT"
        pre.house = trimmed(isVaccination ? vHouse : tHouse)
        pre.disease = trimmed(isVaccination ? vDisease : tDisease)
        pre.method = isVaccination ? trimmed(vMethod) : ""
        pre.date = chosen > tomorrow ? chosen : tomorrow
        planPrefill = pre
        if planVM == nil { planVM = CalendarVM(store: store) }
        showPlan = true
    }

    // MARK: loading

    private func start() async {
        if started { return }
        started = true
        if store.houses.isEmpty || store.flocks.isEmpty { await store.load() }
        if vHouse.isEmpty, let first = houseNumbers.first {
            vHouse = first
            tHouse = first
        }
        bundle = await MedBundle.load(store.api)
        await MedCalendarLinks.flush(store.api)
        if let plan = prefill { applyPlan(plan) }
    }

    private func reloadCatalogs() async {
        if let items: [StCatalogItem] = try? await store.api.get("/api/medicine/catalogs") {
            bundle.catalogs = items
        }
    }

    // MARK: auto dose (Android: tryAutoFillVaccination / tryAutoFillTreatment)

    private func autoFillVaccination() {
        let house = trimmed(vHouse)
        if house.isEmpty || trimmed(vVaccine).isEmpty {
            vUsed = ""
            return
        }
        guard let item = vItem, let dose = MedCalc.structured(item),
              let inputs = bundle.doseInputs(house: house, dayMillis: DLDay.millis(vDate)),
              let result = MedCalc.autoUsed(dose, inputs: inputs) else {
            vUsed = ""
            return
        }
        let converted = MedCalc.convert(result.value, from: result.unit, to: item.unit)
        if !converted.isFinite || converted <= 0 {
            vUsed = ""
            return
        }
        vUsed = MedCalc.trim(converted)
    }

    private func autoFillTreatment() {
        let house = trimmed(tHouse)
        guard !house.isEmpty, let item = tItem else { return }
        guard let dose = MedCalc.structured(item) else {
            toastMessage = "Не вдалося прочитати дозування препарату зі складу"
            return
        }
        guard let inputs = bundle.doseInputs(house: house, dayMillis: DLDay.millis(tDate)),
              let result = MedCalc.autoUsed(dose, inputs: inputs) else {
            toastMessage = MedCalc.failureText(dose.target)
            return
        }
        tUsed = MedCalc.trim(MedCalc.convert(result.value, from: result.unit, to: item.unit))
    }

    /// Android: the block "Opened from a planned Medicine calendar event".
    private func applyPlan(_ plan: MedCalendarPrefill) {
        calendarEventId = plan.eventId
        let house = trimmed(plan.house)
        if plan.kind == "TREATMENT" {
            isVaccination = false
            if !house.isEmpty { tHouse = house }
            if !trimmed(plan.disease).isEmpty { tDisease = trimmed(plan.disease) }
            if !trimmed(plan.product).isEmpty { tMedicine = trimmed(plan.product) }
            if (1...14).contains(plan.days) { tDays = String(plan.days) }
            let item = tItem
            if plan.amount > 0 {
                if let item, !trimmed(plan.unit).isEmpty {
                    tUsed = MedCalc.trim(MedCalc.convert(plan.amount, from: plan.unit, to: item.unit))
                } else {
                    tUsed = MedCalc.trim(plan.amount)
                }
            } else if item != nil && !house.isEmpty {
                autoFillTreatment()
            }
        } else {
            isVaccination = true
            if !house.isEmpty { vHouse = house }
            if !trimmed(plan.disease).isEmpty { vDisease = trimmed(plan.disease) }
            if !trimmed(plan.product).isEmpty { vVaccine = trimmed(plan.product) }
            if !trimmed(plan.method).isEmpty { vMethod = trimmed(plan.method) }
            let item = vItem
            if plan.amount > 0 {
                if let item, !trimmed(plan.unit).isEmpty {
                    vUsed = MedCalc.trim(MedCalc.convert(plan.amount, from: plan.unit, to: item.unit))
                } else {
                    vUsed = MedCalc.trim(plan.amount)
                }
            } else if item != nil && !house.isEmpty {
                autoFillVaccination()
            }
        }
    }

    // MARK: catalog actions (Android: showAddItemDialog / edit / delete + MedicineSyncRepository)

    private func catalogAdd() async {
        let kind = dialogKind
        let value = trimmed(dialogText)
        if value.isEmpty { return }
        let exists = options(kind).contains { $0.caseInsensitiveCompare(value) == .orderedSame }
        if !exists {
            do {
                try await MedApi.putCatalog(store.api, kind, value)
                removed[kind.serverType]?.remove(value.lowercased())
                await reloadCatalogs()
            } catch {
                toastMessage = AL.f("error_with_message", StFmt.reason(error))
                return
            }
        }
        setSelection(kind, value)
    }

    private func catalogEdit() async {
        let kind = dialogKind
        let old = trimmed(selection(kind))
        let value = trimmed(dialogText)
        if value.isEmpty {
            toastMessage = AL.t("value_cannot_be_empty")
            return
        }
        let duplicate = options(kind).contains {
            $0.caseInsensitiveCompare(value) == .orderedSame && $0.caseInsensitiveCompare(old) != .orderedSame
        }
        if duplicate {
            toastMessage = AL.t("item_already_exists")
            return
        }
        do {
            await reloadCatalogs()
            for id in MedCat.ids(kind, value: old, in: bundle.catalogs) { await MedApi.deleteCatalog(store.api, id: id) }
            try await MedApi.putCatalog(store.api, kind, value)
            if MedCat.isBuiltIn(kind, old) { removed[kind.serverType, default: []].insert(old.lowercased()) }
            await reloadCatalogs()
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }
        setSelection(kind, value)
        toastMessage = AL.t("dropdown_updated")
    }

    private func catalogDelete() async {
        let kind = dialogKind
        let old = trimmed(selection(kind))
        setSelection(kind, "")
        if MedCat.isBuiltIn(kind, old) { removed[kind.serverType, default: []].insert(old.lowercased()) }
        await reloadCatalogs()
        for id in MedCat.ids(kind, value: old, in: bundle.catalogs) { await MedApi.deleteCatalog(store.api, id: id) }
        await reloadCatalogs()
        toastMessage = AL.t("dropdown_deleted")
    }

    // MARK: save vaccination (Android: btnSaveVacc)

    private func saveVaccination() async {
        if busy { return }
        guard vaccinationValid, let used = vUsedValue else {
            toastMessage = AL.t("save_disabled_fill_all")
            return
        }
        busy = true
        defer { busy = false }

        let house = trimmed(vHouse)
        let name = trimmed(vVaccine)
        let day = DLDay.millis(vDate)

        // Fresh balances and birds: another device may have changed them.
        bundle = await bundle.reloaded(store.api)

        guard let flock = bundle.activeFlock(house) else {
            toastMessage = AL.t("flock_not_found")
            return
        }
        guard let item = bundle.latestVaccine(name) else {
            toastMessage = AL.t("medicine_not_found")
            return
        }
        if item.quantity < used {
            shortage = AL.f("not_enough_vaccine_full", MedCalc.trim(item.quantity), item.unit)
            return
        }
        let dosage = MedCalc.structured(item).map { MedCalc.storageText($0) } ?? item.dosageText

        let recordId: Int
        do {
            recordId = try await MedApi.createVaccination(store.api, house: house, flockNo: flock.flockNo, day: day,
                                                          disease: trimmed(vDisease), vaccine: name, dosage: dosage,
                                                          method: trimmed(vMethod), used: used)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }

        toastMessage = AL.t("vaccination_saved")
        if await closeCalendarEvent(recordId: recordId, day: day) { return }

        vDisease = ""
        vVaccine = ""
        vMethod = ""
        vUsed = ""
        bundle = await bundle.reloaded(store.api)
    }

    // MARK: save treatment (Android: btnSaveTreatment)

    private func saveTreatment() async {
        if busy { return }
        guard treatmentValid, let used = tUsedValue, let days = tDaysValue else {
            toastMessage = AL.t("save_disabled_fill_all")
            return
        }
        busy = true
        defer { busy = false }

        let house = trimmed(tHouse)
        let name = trimmed(tMedicine)
        let start = DLDay.millis(tDate)

        bundle = await bundle.reloaded(store.api)

        guard let flock = bundle.activeFlock(house) else {
            toastMessage = AL.t("flock_not_found")
            return
        }
        guard let item = bundle.latestMedicine(name) else {
            toastMessage = AL.t("medicine_not_found")
            return
        }
        guard let structured = MedCalc.structured(item) else {
            toastMessage = AL.t("fill_treatment_fields")
            return
        }
        if item.quantity < used {
            shortage = AL.f("not_enough_medicine_full", MedCalc.trim(item.quantity), item.unit)
            return
        }
        let end = MedRow.addDays(start, item.withdrawalDays)

        let recordId: Int
        do {
            recordId = try await MedApi.createTreatment(store.api, house: house, flockNo: flock.flockNo, start: start,
                                                        disease: trimmed(tDisease), medicine: name,
                                                        dosage: MedCalc.storageText(structured), used: used,
                                                        unit: item.unit, withdrawalDays: item.withdrawalDays,
                                                        withdrawalEnd: end, days: days)
        } catch {
            toastMessage = AL.f("error_with_message", StFmt.reason(error))
            return
        }

        toastMessage = AL.t("treatment_saved")
        if await closeCalendarEvent(recordId: recordId, day: start) { return }

        tDisease = ""
        tMedicine = ""
        tDays = ""
        tUsed = ""
        bundle = await bundle.reloaded(store.api)
    }

    /// Android: closeCalendarEvent. Closes the planned event with the record and goes back to the calendar.
    private func closeCalendarEvent(recordId: Int, day: Int) async -> Bool {
        let eventId = calendarEventId
        if eventId <= 0 { return false }
        calendarEventId = 0
        let synced = await MedCalendarLinks.link(store.api, eventId: eventId, recordId: recordId, day: day)
        CalendarPlan.shared.markClosed(eventId, api: store.api)
        try? await Task.sleep(nanoseconds: 700_000_000)
        toastMessage = AL.t(synced ? "cal_linked" : "cal_link_pending")
        try? await Task.sleep(nanoseconds: 900_000_000)
        dismiss()
        return true
    }
}
