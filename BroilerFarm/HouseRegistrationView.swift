import SwiftUI

/// Android: HouseRegistrationActivity + activity_house_registration.xml (create mode).
struct HouseRegistrationView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    /// clientHouseId of the house being edited (Android: intent extra "editHouseId"); nil = create.
    var editId: Int? = nil
    @State private var loadedEdit = false

    @State private var houseNo = ""
    @State private var address = ""
    @State private var showMap = false
    @State private var area = ""
    @State private var feeders = ""
    @State private var drinkers = ""
    @State private var siloNo = ""
    @State private var siloCap = ""
    @State private var silos: [String: Double] = [:]
    @State private var showAll = false
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var showHelp = false
    @State private var siloToDelete: String?
    @State private var limitMessage: String?
    @State private var showPlans = false

    // MARK: validation (Android: updateRegisterButtonState)

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Another active poultry house already has this number (the server refuses it too).
    private func numberTaken(_ number: String) -> Bool {
        store.houses.contains(where: { !$0.deleted && $0.clientHouseId != editId && sameHouse($0.houseNumber, number) })
    }

    private var houseNoMessage: String? {
        let number = trimmed(houseNo)
        if number.isEmpty { return AL.t("field_required") }
        if numberTaken(number) { return PG.f("pg_house_duplicate", number) }
        return nil
    }
    private var addressMessage: String? { trimmed(address).isEmpty ? AL.t("mx_hr_enter_address") : nil }

    private var areaValue: Double? { DLNum.parseDouble(area) }

    private var areaMessage: String? {
        if trimmed(area).isEmpty { return AL.t("field_required") }
        if let v = areaValue, v > 0 { return nil }
        return AL.t("error_area")
    }

    private var feedersMessage: String? {
        let t = trimmed(feeders)
        if t.isEmpty { return AL.t("field_required") }
        if let v = Int(t), v >= 0 { return nil }
        return AL.t("error_integer")
    }

    private var drinkersMessage: String? {
        let t = trimmed(drinkers)
        if t.isEmpty { return AL.t("field_required") }
        if let v = Int(t), v >= 0 { return nil }
        return AL.t("error_integer")
    }

    private var problems: Int {
        [houseNoMessage, addressMessage, areaMessage, feedersMessage, drinkersMessage].filter { $0 != nil }.count
    }

    private var formValid: Bool { problems == 0 && !silos.isEmpty }

    /// Empty required fields are reported only after the first press of the button.
    private func shown(_ message: String?, blank: Bool) -> String? {
        guard let message else { return nil }
        return (showAll || !blank) ? message : nil
    }

    private var sortedSilos: [(String, Double)] {
        let pairs: [(String, Double)] = silos.map { ($0.key, $0.value) }
        return pairs.sorted { a, b in
            let x = Int(a.0) ?? Int.max
            let y = Int(b.0) ?? Int.max
            return x != y ? x < y : a.0 < b.0
        }
    }

    private var silosInfo: String {
        sortedSilos.map { AL.f("silo_item", $0.0, DLNum.fmt($0.1)) }.joined(separator: "\n")
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("mx_hr_title"), onBack: { dismiss() }, onHelp: { showHelp = true })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    MedSectionLabel(text: AL.t("house")).padding(.top, 4).padding(.bottom, 6)
                    HStack(alignment: .top, spacing: 12) {
                        MedField(label: AL.t("house_no"), placeholder: AL.t("hint_house_number"), text: $houseNo,
                                 keyboard: .numberPad, error: shown(houseNoMessage, blank: trimmed(houseNo).isEmpty))
                            .frame(width: (UIScreen.main.bounds.width - 100) * 0.7 / 2.2)
                        MedField(label: AL.t("address"), placeholder: AL.t("hint_house_address"), text: $address,
                                 error: shown(addressMessage, blank: trimmed(address).isEmpty))
                            .frame(maxWidth: .infinity)
                        Button { showMap = true } label: {
                            AIcon(name: "ic_location", size: 24, tint: AT.tealText)
                                .frame(width: 48, height: 48)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.addStroke, lineWidth: 1))
                        }
                        .padding(.top, 20)
                    }

                    HStack(alignment: .top, spacing: 8) {
                        MedField(label: AL.t("area_m2"), placeholder: "0", text: $area, keyboard: .decimalPad,
                                 error: shown(areaMessage, blank: trimmed(area).isEmpty))
                        MedField(label: AL.t("feeders"), placeholder: "0", text: $feeders, keyboard: .numberPad,
                                 error: shown(feedersMessage, blank: trimmed(feeders).isEmpty))
                        MedField(label: AL.t("drinkers"), placeholder: "0", text: $drinkers, keyboard: .numberPad,
                                 error: shown(drinkersMessage, blank: trimmed(drinkers).isEmpty))
                    }
                    .padding(.top, 12)

                    MedSectionLabel(text: AL.t("silos")).padding(.top, 14).padding(.bottom, 6)
                    ForEach(sortedSilos, id: \.0) { item in
                        siloRow(no: item.0, capacity: item.1)
                    }
                    if silos.isEmpty && (problems == 0 || showAll) {
                        Text(AL.t("add_silo_required"))
                            .font(.system(size: 12))
                            .foregroundColor(AT.error)
                            .padding(.bottom, 6)
                    }

                    HStack(alignment: .top, spacing: 12) {
                        MedField(label: AL.t("silo_no"), placeholder: AL.t("hint_silo_number"), text: $siloNo, keyboard: .numberPad)
                        MedField(label: AL.t("capacity_kg"), placeholder: AL.t("hint_silo_capacity"), text: $siloCap, keyboard: .numberPad)
                    }
                    let canAdd = !trimmed(siloNo).isEmpty && !trimmed(siloCap).isEmpty
                    Button { addSilo() } label: {
                        Text(AL.t("add_silo"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AT.tealText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.addStroke, lineWidth: 1))
                    }
                    .opacity(canAdd ? 1 : 0.5)
                    .padding(.top, 10)

                    if formValid {
                        MedSummaryCard(
                            title: AL.t(editId != nil ? "mx_hr_sum_title_edit" : "mx_hr_sum_title"),
                            line1: AL.f("mx_hr_sum_line1", trimmed(houseNo), DLNum.fmt(areaValue ?? 0),
                                        Int(trimmed(feeders)) ?? 0, Int(trimmed(drinkers)) ?? 0),
                            line2: AL.f("mx_hr_sum_line2", silos.count, DLNum.fmt(silos.values.reduce(0, +))),
                            ok: AL.t("mx_hr_sum_ok"))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()

            MedBottomBar(
                reason: formValid ? nil : (problems > 0 ? AL.f("mx_hr_reason", problems) : AL.t("add_silo_required")),
                title: AL.t(editId != nil ? "update_house" : "register_update"),
                busy: busy,
                action: { Task { await register() } }
            ) {
                NavigationLink(value: Route.houses) {
                    MedLinkLabel(text: store.houses.isEmpty ? AL.t("view_houses_list") : AL.f("mx_hr_list_fmt", store.houses.count))
                }
            }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await loadForEdit() }
        .alert(AL.t("houses_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("houses_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("delete_silo_title"), isPresented: Binding(
            get: { siloToDelete != nil },
            set: { if !$0 { siloToDelete = nil } }
        )) {
            Button(AL.t("delete"), role: .destructive) {
                if let no = siloToDelete { silos.removeValue(forKey: no) }
                siloToDelete = nil
            }
            Button(AL.t("cancel"), role: .cancel) { siloToDelete = nil }
        } message: {
            Text(AL.f("delete_silo_message", siloToDelete ?? ""))
        }
        .alert(PG.t("pg_house_limit_title"), isPresented: Binding(
            get: { limitMessage != nil },
            set: { if !$0 { limitMessage = nil } }
        )) {
            Button(PG.t("pg_view_plans")) { showPlans = true }
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(limitMessage ?? "")
        }
        .sheet(isPresented: $showPlans) {
            SubscriptionView()
        }
        .fullScreenCover(isPresented: $showMap) {
            LocationPickerView { picked in address = picked }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(AL.t("ok")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
    }

    private func siloRow(no: String, capacity: Double) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AL.f("silo_item", no, DLNum.fmt(capacity)))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(MC.text)
                Text(AL.f("silo_current_stock", "0"))
                    .font(.system(size: 12))
                    .foregroundColor(MC.sub)
            }
            Spacer()
            RowActionButton(kind: .delete) { siloToDelete = no }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
        )
        .padding(.bottom, 8)
    }

    // MARK: actions

    private func addSilo() {
        let no = trimmed(siloNo)
        let cap = DLNum.parseDouble(siloCap)
        guard !no.isEmpty, let cap, cap > 0 else {
            toastMessage = AL.t("enter_silo_data")
            return
        }
        if silos[no] != nil {
            toastMessage = AL.f("silo_number_already_exists", no)
            return
        }
        silos[no] = cap
        siloNo = ""
        siloCap = ""
    }

    private func loadForEdit() async {
        guard let editId, !loadedEdit else { return }
        if store.houses.isEmpty { await store.load() }
        guard let house = store.houses.first(where: { $0.clientHouseId == editId }) else { return }
        loadedEdit = true
        houseNo = house.houseNumber
        address = house.address
        area = DLNum.input(house.areaM2)
        feeders = "\(house.feederCount)"
        drinkers = "\(house.drinkerCount)"
        silos = HouseSilos.map(house.silosInfo)
    }

    private func register() async {
        showAll = true
        let number = trimmed(houseNo)
        if number.isEmpty {
            toastMessage = AL.t("enter_house_number")
            return
        }
        if areaMessage != nil || feedersMessage != nil || drinkersMessage != nil {
            toastMessage = AL.t("check_numeric_fields")
            return
        }
        if silos.isEmpty {
            toastMessage = AL.t("add_silo_required")
            return
        }
        if addressMessage != nil { return }

        if numberTaken(number) {
            toastMessage = PG.f("pg_house_duplicate", number)
            return
        }

        busy = true
        defer { busy = false }

        // The plan decides how many houses a farm may have; say so before sending anything.
        if editId == nil, let plan = await PlanGate.load(store), let limit = plan.maxHouses, limit > 0,
           store.houses.filter({ !$0.deleted }).count >= limit {
            limitMessage = PG.f("pg_house_limit", limit)
            return
        }

        let now = Int(Date().timeIntervalSince1970 * 1000)
        if let editId {
            // Android: PUT /api/houses/{id} with the edited fields (clientHouseId is not part of the body)
            let update: [String: Any] = [
                "houseNumber": number,
                "address": trimmed(address),
                "areaM2": areaValue ?? 0,
                "feederCount": Int(trimmed(feeders)) ?? 0,
                "drinkerCount": Int(trimmed(drinkers)) ?? 0,
                "silosInfo": silosInfo,
                "clientUpdatedAtMillis": now
            ]
            do {
                try await store.api.sendJSON("PUT", "/api/houses/\(editId)", update)
            } catch {
                if let api = error as? ApiError, api.status == 409 {
                    toastMessage = PG.f("pg_house_duplicate", number)
                } else {
                    toastMessage = AL.f("error_with_message", error.localizedDescription)
                }
                return
            }
            await store.load()
            app.notice = AL.f("house_updated", number)
            dismiss()
            return
        }
        let body: [String: Any] = [
            "clientHouseId": now,
            "houseNumber": number,
            "address": trimmed(address),
            "areaM2": areaValue ?? 0,
            "feederCount": Int(trimmed(feeders)) ?? 0,
            "drinkerCount": Int(trimmed(drinkers)) ?? 0,
            "silosInfo": silosInfo,
            "clientUpdatedAtMillis": now
        ]
        do {
            try await store.api.sendJSON("POST", "/api/houses/web", body)
        } catch {
            if let api = error as? ApiError, api.status == 409 {
                toastMessage = PG.f("pg_house_duplicate", number)
            } else if let api = error as? ApiError, api.status == 403 {
                limitMessage = PG.t("pg_house_limit_generic")
            } else {
                toastMessage = AL.f("error_with_message", error.localizedDescription)
            }
            return
        }
        await store.load()
        app.notice = AL.f("house_created", number)
        dismiss()
    }
}
