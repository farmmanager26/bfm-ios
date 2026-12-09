import SwiftUI

/// Android: DisinfectionRecordsActivity + activity_disinfection_records.xml + item_disinfection_record.xml.
struct DisinfectionRecordsView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = DisBundle()
    @State private var search = ""
    @State private var houseFilter: String?
    @State private var flockFilter: Int?
    @State private var from: Date?
    @State private var to: Date?

    @State private var showFilters = false
    @State private var showHelp = false
    @State private var editRecord: DisRecord?

    // draft values of the filter dialog
    @State private var draftHouse: String?
    @State private var draftFlock: Int?
    @State private var draftFrom: Date?
    @State private var draftTo: Date?

    // MARK: derived

    private var activeFilters: Int {
        [houseFilter != nil, flockFilter != nil, from != nil, to != nil].filter { $0 }.count
    }

    private var filtered: [DisRecord] {
        bundle.records
            .filter { r in
                if let houseFilter, !sameHouse(r.houseNumber, houseFilter) { return false }
                if let flockFilter, r.flockNo != flockFilter { return false }
                if let from, r.dateMillis < DLDay.millis(from) { return false }
                if let to, r.dateMillis > DLDay.millis(to) { return false }
                return true
            }
            .sorted { a, b in
                if a.dateMillis != b.dateMillis { return a.dateMillis > b.dateMillis }
                return a.clientDisinfectionId > b.clientDisinfectionId
            }
    }

    private var visible: [DisRecord] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return filtered }
        return filtered.filter {
            $0.productName.lowercased().contains(q) || $0.method.lowercased().contains(q)
                || $0.responsiblePerson.lowercased().contains(q) || $0.houseNumber.lowercased().contains(q)
                || $0.dosage.lowercased().contains(q)
        }
    }

    private var houseOptions: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for f in store.flocks where !f.deleted {
            let n = f.house.replacingOccurrences(of: "House", with: "").trimmingCharacters(in: .whitespaces)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { list.append(n) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max
            let y = Int(b) ?? Int.max
            if x != y { return x < y }
            return a < b
        }
    }

    private func flockOptions(for house: String?) -> [Int] {
        let pool = store.flocks.filter { f in
            if f.deleted { return false }
            if let house { return sameHouse(f.house, house) }
            return true
        }
        return Array(Set(pool.map { $0.flockNo })).sorted(by: >)
    }

    // MARK: body

    var body: some View {
        let items = visible
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("disinfection"), onBack: { dismiss() }, onHelp: { showHelp = true })

            HStack(spacing: 10) {
                TextField(AL.t("mx_ds_search"), text: $search)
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
                draftFlock = flockFilter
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
                Text(AL.f("mx_ds_total", items.count))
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
                .refreshable { bundle = await DisBundle.load(store.api) }
            }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .keyboardOKToolbar()
        .onAppear {
            Task {
                if store.flocks.isEmpty { await store.load() }
                bundle = await DisBundle.load(store.api)
            }
        }
        .sheet(isPresented: $showFilters) { filterSheet }
        .navigationDestination(item: $editRecord) { record in
            DisinfectionRegistrationView(edit: record)
        }
        .alert(AL.t("disinfection_records_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("disinfection_records_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    // MARK: pieces

    private var emptyState: some View {
        let isFiltered = !search.trimmingCharacters(in: .whitespaces).isEmpty || activeFilters > 0
        return VStack(spacing: 8) {
            Spacer(minLength: 30)
            Text(AL.t(isFiltered ? "mx_empty_filtered_title" : "mx_ds_empty_title"))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(MC.text)
            Text(AL.t(isFiltered ? "mx_empty_filtered_sub" : "mx_ds_empty_sub"))
                .font(.system(size: 13))
                .foregroundColor(MC.sub)
                .multilineTextAlignment(.center)
            if isFiltered {
                Button {
                    search = ""
                    houseFilter = nil
                    flockFilter = nil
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

    private func cell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(MC.sub)
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MC.text)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF3F6F6)))
    }

    private func card(_ r: DisRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if r.method.isEmpty {
                    Color.clear.frame(width: 1, height: 20)
                } else {
                    Text(r.method)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(MC.save)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xE3F6F3)))
                }
                Spacer()
                Button { editRecord = r } label: {
                    AIcon(name: "ic_edit", size: 22, tint: MC.save).frame(width: 44, height: 44)
                }
            }
            Text(r.productName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.trailing, 8)
            if !r.dosage.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(r.dosage)
                    .font(.system(size: 12))
                    .foregroundColor(MC.sub)
                    .padding(.top, 2)
                    .padding(.trailing, 8)
            }
            Text(AL.f("mx_ds_date_line", StFmt.day(r.dateMillis), r.houseNumber, String(r.flockNo)))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.top, 8)
            HStack(spacing: 6) {
                cell(AL.t("mx_ds_area"), "\(DisCalc.smart(r.areaM2)) \(AL.t("unit_m2"))")
                cell(AL.t("mx_ds_used"), "\(DisCalc.smart(r.disinfectantUsed)) \(r.disinfectantUnit)")
                cell(AL.t("mx_ds_exposure_short"),
                     r.exposureHours.map { AL.f("mx_ds_hours", DisCalc.smart($0)) } ?? "\u{2014}")
            }
            .padding(.top, 8)
            .padding(.trailing, 8)
            HStack(spacing: 0) {
                cell(AL.t("responsible_person"), r.responsiblePerson.isEmpty ? "\u{2014}" : r.responsiblePerson)
            }
            .padding(.top, 6)
            .padding(.trailing, 8)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { editRecord = r }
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
                    draftFlock = nil
                }
            }
            StLabeled(label: AL.t("flock_no").trimmingCharacters(in: .whitespaces)) {
                Menu {
                    Button(AL.t("all")) { draftFlock = nil }
                    ForEach(flockOptions(for: draftHouse), id: \.self) { n in
                        Button(String(n)) { draftFlock = n }
                    }
                } label: {
                    StFieldBox(value: draftFlock.map { String($0) } ?? AL.t("all"), placeholder: AL.t("all"))
                }
            }
            StOptionalDate(label: AL.t("date_from"), date: $draftFrom)
            StOptionalDate(label: AL.t("date_to"), date: $draftTo)
            HStack(spacing: 12) {
                Button {
                    houseFilter = nil
                    flockFilter = nil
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
                    flockFilter = draftFlock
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
}
