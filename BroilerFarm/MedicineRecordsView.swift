import SwiftUI

/// Android: MedicineRecordsActivity + activity_medicine_records.xml + item_medicine_record.xml.
/// `initialType` is the filter_type extra: "vaccination", "treatment" or "".
struct MedicineRecordsView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    var initialType: String = ""

    @State private var bundle = MedBundle()
    @State private var search = ""
    @State private var statusTab = 0          // 0 all, 1 active, 2 done
    @State private var houseFilter: String?
    @State private var flockFilter: String?
    @State private var categoryFilter: String?
    @State private var dateFilter: Date?
    @State private var started = false

    @State private var showFilters = false
    @State private var showHelp = false
    @State private var toastMessage: String?
    @State private var deleteTarget: MedRow?
    @State private var busy = false

    // draft values of the filter dialog
    @State private var draftHouse: String?
    @State private var draftFlock: String?
    @State private var draftCategory: String?
    @State private var draftDate: Date?

    // MARK: derived

    private var vaccinationText: String { AL.t("medicine_record_type_vaccination") }
    private var treatmentText: String { AL.t("medicine_record_type_treatment") }

    private var allRows: [MedRow] { MedRow.build(bundle) }

    private var filterCount: Int {
        [houseFilter != nil, flockFilter != nil, categoryFilter != nil, dateFilter != nil].filter { $0 }.count
    }

    private var dateFilterText: String? {
        dateFilter.map { DLDay.format($0, "dd.MM.yy") }
    }

    /// Everything except the status tab (the tab counters follow the other filters).
    private var filtered: [MedRow] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allRows.filter { r in
            if let houseFilter, r.house != houseFilter { return false }
            if let flockFilter, r.flockNo.map({ String($0) }) != flockFilter { return false }
            if let categoryFilter, r.type != categoryFilter { return false }
            if let text = dateFilterText, r.startText != text && r.finishText != text { return false }
            if !q.isEmpty {
                let hit = r.name.lowercased().contains(q) || r.diagnosis.lowercased().contains(q)
                    || r.type.lowercased().contains(q) || r.house.lowercased().contains(q)
                    || (r.flockNo.map { String($0).contains(q) } ?? false)
                if !hit { return false }
            }
            return true
        }
    }

    private var houseOptions: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for f in bundle.flocks {
            let n = f.house.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { list.append(n) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max
            let y = Int(b) ?? Int.max
            if x != y { return x < y }
            return a < b
        }
    }

    private var flockOptions: [String] {
        Array(Set(bundle.flocks.map { String($0.flockNo) })).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    private func groupedNumber(_ value: Int) -> String {
        String(value).reversed().enumerated().map { ($0.offset > 0 && $0.offset % 3 == 0) ? "\($0.element) " : "\($0.element)" }
            .reversed().joined().trimmingCharacters(in: .whitespaces)
    }

    // MARK: body

    var body: some View {
        let list = filtered
        let activeCount = list.filter { $0.isActive }.count
        let doneCount = list.count - activeCount
        let shown: [MedRow] = statusTab == 1 ? list.filter { $0.isActive }
            : (statusTab == 2 ? list.filter { !$0.isActive } : list)

        VStack(spacing: 0) {
            MedTopBar(title: AL.t("mx_journal_title"), onBack: { dismiss() }, onHelp: { showHelp = true })

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField(AL.t("search_medicine"), text: $search)
                        .font(.system(size: 14))
                        .foregroundColor(.black)
                        .autocorrectionDisabled()
                    AIcon(name: "ic_search", size: 24, tint: MC.teal)
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .frame(maxWidth: .infinity)
                .layoutPriority(1.5)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().stroke(MC.stroke, lineWidth: 1))

                Button {
                    draftHouse = houseFilter
                    draftFlock = flockFilter
                    draftCategory = categoryFilter
                    draftDate = dateFilter
                    showFilters = true
                } label: {
                    HStack(spacing: 8) {
                        Text(AL.t("filters"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(MC.text)
                            .lineLimit(1)
                        if filterCount > 0 {
                            Text("\(filterCount)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(MC.teal))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .frame(width: 118)
                    .background(Capsule().fill(Color.white))
                    .overlay(Capsule().stroke(MC.stroke, lineWidth: 1))
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    tab(AL.t("mx_tab_all"), selected: statusTab == 0) { statusTab = 0 }
                    tab(AL.f("mx_tab_active", activeCount), selected: statusTab == 1) { statusTab = 1 }
                    tab(AL.f("mx_tab_done", doneCount), selected: statusTab == 2) { statusTab = 2 }
                    NavigationLink(value: Route.medicineCalendar) {
                        Text(AL.t("cal_title"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(MC.teal)
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(Capsule().fill(Color.white))
                            .overlay(Capsule().stroke(MC.stroke, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(.top, 10)

            if shown.isEmpty && bundle.loaded {
                emptyState(hasRecords: !allRows.isEmpty)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        let active = shown.filter { $0.isActive }
                        let done = shown.filter { !$0.isActive }
                        if !active.isEmpty {
                            sectionTitle(AL.t("mx_section_active"))
                            ForEach(active) { card($0) }
                        }
                        if !done.isEmpty {
                            sectionTitle(AL.t("mx_section_done"))
                            ForEach(done) { card($0) }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }
                .refreshable { bundle = await bundle.reloaded(store.api) }
            }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .keyboardOKToolbar()
        .task {
            if !started {
                started = true
                switch initialType {
                case "vaccination": categoryFilter = vaccinationText
                case "treatment": categoryFilter = treatmentText
                default: break
                }
            }
        }
        .onAppear { Task { await reload() } }
        .sheet(isPresented: $showFilters) { filterSheet }
        .alert(helpTitle, isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(helpText)
        }
        .alert(deleteTitle, isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button(AL.t("yes"), role: .destructive) {
                if let row = deleteTarget { Task { await delete(row) } }
            }
            Button(AL.t("cancel"), role: .cancel) { deleteTarget = nil }
        } message: {
            Text(deleteMessage)
        }
    }

    // MARK: texts

    private var isVaccinationScreen: Bool {
        categoryFilter == vaccinationText || initialType == "vaccination"
    }

    private var helpTitle: String {
        AL.t(isVaccinationScreen ? "vaccination_records_help_title" : "treatment_records_help_title")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var helpText: String {
        AL.t(isVaccinationScreen ? "vaccination_records_help_text" : "treatment_records_help_text")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var deleteTitle: String {
        AL.t((deleteTarget?.isTreatment ?? false) ? "delete_treatment_title" : "delete_vaccination_title")
    }

    private var deleteMessage: String {
        AL.t((deleteTarget?.isTreatment ?? false) ? "delete_treatment_message" : "delete_vaccination_message")
    }

    // MARK: pieces

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(selected ? .white : MC.sub)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(selected ? MC.teal : Color.white))
                .overlay(Capsule().stroke(selected ? MC.teal : MC.stroke, lineWidth: 1))
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(MC.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.top, 8)
            .padding(.bottom, 6)
    }

    private func emptyState(hasRecords: Bool) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 60)
            Text(AL.t(hasRecords ? "mx_empty_filtered_title" : "mx_empty_title"))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(MC.text)
            Text(AL.t(hasRecords ? "mx_empty_filtered_sub" : "mx_empty_sub"))
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
                .multilineTextAlignment(.center)
            Button {
                if hasRecords {
                    search = ""
                    statusTab = 0
                    houseFilter = nil
                    flockFilter = nil
                    categoryFilter = nil
                    dateFilter = nil
                } else {
                    dismiss()
                }
            } label: {
                Text(AL.t(hasRecords ? "mx_reset_filters" : "mx_add_record"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 40)
                    .background(Capsule().fill(MC.teal))
            }
            .padding(.top, 10)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private func chip(_ text: String, fill: Color, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
    }

    private func card(_ r: MedRow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                chip(r.type, fill: Color(hex: 0xE3F6F3), color: Color(hex: 0x0E7C6E))
                if !r.statusText.isEmpty {
                    chip(r.statusText,
                         fill: r.statusOngoing ? Color(hex: 0xDDF3E4) : Color(hex: 0xEEF0F1),
                         color: r.statusOngoing ? Color(hex: 0x2E7D32) : MC.sub)
                }
                Spacer()
                Menu {
                    Button(AL.t("delete_button"), role: .destructive) { deleteTarget = r }
                } label: {
                    Text("\u{22EF}")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(MC.sub)
                        .frame(width: 48, height: 40)
                }
            }

            Text(r.name)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.trailing, 8)

            if !r.doseLine.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(r.doseLine)
                    .font(.system(size: 12))
                    .foregroundColor(MC.sub)
                    .padding(.top, 2)
                    .padding(.trailing, 8)
            }

            if r.isTreatment {
                VStack(spacing: 3) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(hex: 0xD1D5DB))
                            Capsule().fill(MC.teal)
                                .frame(width: geo.size.width * CGFloat(min(100, max(0, r.percent))) / 100)
                        }
                    }
                    .frame(height: 6)
                    HStack {
                        Text(r.startText).font(.system(size: 11)).foregroundColor(MC.sub)
                        Spacer()
                        Text(r.finishText).font(.system(size: 11)).foregroundColor(MC.sub)
                    }
                }
                .padding(.top, 10)
                .padding(.trailing, 8)
            } else {
                Text(r.startText)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(MC.text)
                    .padding(.top, 8)
            }

            Text(AL.f("mx_record_info", r.house, r.flockNo.map { String($0) } ?? AL.t("dash"), groupedNumber(r.birds)))
                .font(.system(size: 13))
                .foregroundColor(MC.text)
                .padding(.top, 8)
                .padding(.trailing, 8)
            Text(AL.f("record_diagnosis_label", r.diagnosis))
                .font(.system(size: 13))
                .foregroundColor(MC.text)
                .padding(.top, 4)
                .padding(.trailing, 8)
            Text(AL.f("record_used_label", r.usedText))
                .font(.system(size: 13))
                .foregroundColor(MC.text)
                .padding(.top, 4)
                .padding(.trailing, 8)

            if !r.withdrawalChip.isEmpty {
                chip(r.withdrawalChip,
                     fill: r.withdrawalChipActive ? Color(hex: 0xFEF3C7) : Color(hex: 0xDDF3E4),
                     color: r.withdrawalChipActive ? Color(hex: 0xB45309) : Color(hex: 0x2E7D32))
                    .padding(.top, 10)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
        .padding(.bottom, 10)
    }

    private var filterSheet: some View {
        let all = AL.t("medicine_filter_all")
        return VStack(alignment: .leading, spacing: 12) {
            Text(AL.t("filters"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
            HStack(alignment: .top, spacing: 12) {
                StLabeled(label: AL.t("house_no").trimmingCharacters(in: .whitespaces)) {
                    StPicker(placeholder: all, value: draftHouse ?? all, options: [all] + houseOptions) { picked in
                        draftHouse = picked == all ? nil : picked
                    }
                }
                StLabeled(label: AL.t("flock_no").trimmingCharacters(in: .whitespaces)) {
                    StPicker(placeholder: all, value: draftFlock ?? all, options: [all] + flockOptions) { picked in
                        draftFlock = picked == all ? nil : picked
                    }
                }
            }
            StLabeled(label: AL.t("category")) {
                StPicker(placeholder: all, value: draftCategory ?? all,
                         options: [all, vaccinationText, treatmentText]) { picked in
                    draftCategory = picked == all ? nil : picked
                }
            }
            StOptionalDate(label: AL.t("date"), date: $draftDate)
            HStack(spacing: 12) {
                Button {
                    houseFilter = nil
                    flockFilter = nil
                    categoryFilter = nil
                    dateFilter = nil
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
                    flockFilter = draftFlock
                    categoryFilter = draftCategory
                    dateFilter = draftDate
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

    // MARK: loading and deleting

    private func reload() async {
        if store.houses.isEmpty { await store.load() }
        bundle = await MedBundle.load(store.api)
    }

    /// Android: deleteTreatment / deleteVaccination. The server returns the used amount to the stock itself.
    private func delete(_ row: MedRow) async {
        if busy { return }
        busy = true
        defer { busy = false }
        deleteTarget = nil
        do {
            if row.isTreatment {
                try await MedApi.deleteTreatment(store.api, id: row.recordId)
            } else {
                try await MedApi.deleteVaccination(store.api, id: row.recordId)
            }
        } catch {
            toastMessage = "Не вдалося синхронізувати видалення. Перевірте інтернет і спробуйте ще раз."
            return
        }
        toastMessage = AL.t(row.isTreatment ? "treatment_deleted" : "vaccination_deleted")
        bundle = await bundle.reloaded(store.api)
    }
}
