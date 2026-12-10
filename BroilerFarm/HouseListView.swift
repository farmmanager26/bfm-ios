import SwiftUI

/// Android: HouseListActivity + item_house_card.xml + HouseCardAdapter.
struct HouseListView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    private enum Filter { case all, occupied, empty }

    @State private var filter: Filter = .all
    @State private var showHelp = false
    @State private var actionsFor: House?
    @State private var deleteTarget: House?
    @State private var blockedHouse: House?
    @State private var editId: Int?
    @State private var toastMessage: String?
    @State private var deleting = false

    private var allHouses: [House] { store.houses.filter { !$0.deleted } }

    private func occupied(_ house: House) -> Bool {
        store.flocks.contains { isActive($0) && sameHouse($0.house, house.houseNumber) }
    }

    private var shown: [House] {
        switch filter {
        case .all: return allHouses
        case .occupied: return allHouses.filter { occupied($0) }
        case .empty: return allHouses.filter { !occupied($0) }
        }
    }

    var body: some View {
        let occupiedCount = allHouses.filter { occupied($0) }.count
        let emptyCount = allHouses.count - occupiedCount
        let totalArea = shown.reduce(0) { $0 + $1.areaM2 }

        VStack(spacing: 0) {
            MedTopBar(title: AL.t("mx_hs_title"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    tab(AL.t("mx_hs_tab_all") + " \(allHouses.count)", on: filter == .all) { filter = .all }
                    tab(AL.t("mx_hs_tab_occupied") + " \(occupiedCount)", on: filter == .occupied) { filter = .occupied }
                    tab(AL.t("mx_hs_tab_empty") + " \(emptyCount)", on: filter == .empty) { filter = .empty }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 4)

            HStack {
                Text(AL.f("mx_hs_total", shown.count, DLNum.fmt(totalArea)))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(MC.teal))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .opacity(store.loading && allHouses.isEmpty ? 0 : 1)

            ZStack {
                if shown.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(shown) { house in card(house) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                    .refreshable { await store.load() }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await store.load() }
        .navigationDestination(item: $editId) { id in
            HouseRegistrationView(editId: id)
        }
        .alert(AL.t("house_overview_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("house_overview_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .confirmationDialog(
            actionsFor.map { AL.f("house_no_card", $0.houseNumber) } ?? "",
            isPresented: Binding(get: { actionsFor != nil }, set: { if !$0 { actionsFor = nil } }),
            titleVisibility: .visible
        ) {
            Button(AL.t("edit_house")) {
                if let house = actionsFor { editId = house.clientHouseId }
                actionsFor = nil
            }
            Button(AL.t("delete_house"), role: .destructive) {
                // A house with an active flock cannot be deleted.
                if let house = actionsFor {
                    if occupied(house) { blockedHouse = house } else { deleteTarget = house }
                }
                actionsFor = nil
            }
            Button(AL.t("cancel"), role: .cancel) { actionsFor = nil }
        }
        .alert(AL.t("delete_house_title"), isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button(AL.t("yes"), role: .destructive) {
                if let house = deleteTarget { Task { await delete(house) } }
                deleteTarget = nil
            }
            Button(AL.t("cancel"), role: .cancel) { deleteTarget = nil }
        } message: {
            Text(PX.f("p16_house_delete_confirm", deleteTarget?.houseNumber ?? ""))
        }
        .alert(PX.t("p16_house_delete_blocked_title"), isPresented: Binding(get: { blockedHouse != nil }, set: { if !$0 { blockedHouse = nil } })) {
            Button(AL.t("ok"), role: .cancel) { blockedHouse = nil }
        } message: {
            Text(PX.f("p16_house_delete_blocked", blockedHouse?.houseNumber ?? ""))
        }
    }

    // MARK: pieces

    private func tab(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(on ? .white : MC.sub)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(on ? MC.teal : Color.white))
                .overlay(Capsule().stroke(on ? MC.teal : MC.stroke, lineWidth: 1))
        }
    }

    private var emptyState: some View {
        let none = allHouses.isEmpty
        return VStack(spacing: 0) {
            Text(AL.t(none ? "mx_hs_empty_title" : "mx_hs_empty_tab"))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(MC.text)
            if none {
                Text(AL.t("mx_hs_empty_hint"))
                    .font(.system(size: 13))
                    .foregroundColor(MC.sub)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
                NavigationLink(value: Route.houseRegistration) {
                    Text(AL.t("mx_hs_empty_add"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(Capsule().fill(MC.teal))
                }
                .padding(.top, 14)
            }
        }
        .padding(.horizontal, 32)
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 10)).foregroundColor(MC.sub).lineLimit(1)
            Text(value).font(.system(size: 14, weight: .bold)).foregroundColor(MC.text).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF3F6F6)))
    }

    private func card(_ house: House) -> some View {
        let busy = occupied(house)
        let silos = HouseSilos.parse(house.silosInfo)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AL.t(busy ? "house_status_occupied" : "house_status_empty"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(busy ? AT.amber : AT.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(busy ? Color(hex: 0xFEF3C7) : Color(hex: 0xDDF3E4)))
                Spacer()
                Button { actionsFor = house } label: {
                    Text("⋯")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(MC.sub)
                        .frame(width: 48, height: 40)
                }
            }
            Text(AL.f("house_no_card", house.houseNumber))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.trailing, 8)
            if !house.address.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(house.address)
                    .font(.system(size: 13))
                    .foregroundColor(MC.sub)
                    .padding(.top, 2)
                    .padding(.trailing, 8)
            }
            HStack(spacing: 6) {
                cell(AL.t("area_m2"), AL.f("mx_hs_area_val", HouseSilos.fmt1(house.areaM2)))
                cell(AL.t("feeders"), "\(house.feederCount)")
                cell(AL.t("drinkers"), "\(house.drinkerCount)")
            }
            .padding(.top, 10)
            .padding(.trailing, 8)

            if !silos.isEmpty {
                siloTitle
                HouseChipFlow(spacing: 6) {
                    ForEach(silos, id: \.no) { s in
                        Text(AL.f("mx_hs_silo_chip", s.no, HouseSilos.fmt1(s.cap)))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(hex: 0x374151))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xEEF0F1)))
                    }
                }
                .padding(.top, 2)
                .padding(.trailing, 8)
            } else if !house.silosInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                siloTitle
                Text(house.silosInfo)
                    .font(.system(size: 13))
                    .foregroundColor(MC.text)
                    .padding(.top, 2)
            }
        }
        .padding(.leading, 14)
        .padding(.top, 6)
        .padding(.trailing, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
    }

    private var siloTitle: some View {
        Text(AL.t("silos").uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.9)
            .foregroundColor(MC.sub)
            .padding(.top, 10)
    }

    // MARK: delete (Android: deleteHouseEverywhere -> DELETE /api/houses/{id})

    private func delete(_ house: House) async {
        guard !deleting else { return }
        if occupied(house) {
            blockedHouse = house
            return
        }
        deleting = true
        defer { deleting = false }

        // All data of the house goes with it: its (finished) flocks are deleted first, so nothing stays active
        // or visible in the daily log, sales and statistics.
        let leftovers = store.flocks.filter { !$0.deleted && sameHouse($0.house, house.houseNumber) }
        for flock in leftovers {
            let body: [String: Any] = [
                "source": "ANDROID",
                "clientUpdatedAtMillis": Int(Date().timeIntervalSince1970 * 1000)
            ]
            if let data = try? JSONSerialization.data(withJSONObject: body) {
                try? await store.api.send("DELETE", "/api/v1/flock-states/\(flock.syncId)", body: data)
            }
        }

        do {
            try await store.api.send("DELETE", "/api/houses/\(house.clientHouseId)")
        } catch let error as ApiError where error.status == 404 {
            // already gone on the server
        } catch {
            toastMessage = error.localizedDescription
            return
        }
        await store.load()
        toastMessage = AL.t("house_deleted")
    }
}

// MARK: - Silo text parsing (same rule as Android parseSilos)

enum HouseSilos {
    struct Item { let no: String; let cap: Double }

    private static let regex = try? NSRegularExpression(
        pattern: #"(?:silo\s*(?:no\.?)?\s*)?(?:№\s*)?(\d+)\D+(\d+(?:[.,]\d+)?)\s*(?:kg)?"#,
        options: [.caseInsensitive]
    )

    private static func match(_ line: String) -> Item? {
        guard let regex else { return nil }
        let range = NSRange(line.startIndex..., in: line)
        guard let m = regex.firstMatch(in: line, range: range),
              let r1 = Range(m.range(at: 1), in: line),
              let r2 = Range(m.range(at: 2), in: line),
              let cap = Double(line[r2].replacingOccurrences(of: ",", with: ".")) else { return nil }
        return Item(no: String(line[r1]), cap: cap)
    }

    /// Card chips: if any line cannot be parsed the original text is shown instead.
    static func parse(_ info: String) -> [Item] {
        var result: [Item] = []
        let lines = info.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for line in lines {
            guard let item = match(line) else { return [] }
            result.append(item)
        }
        return result.sorted { (Int($0.no) ?? Int.max) < (Int($1.no) ?? Int.max) }
    }

    /// Edit form: unparsable lines are skipped (Android: parseSilosCapacityToMap).
    static func map(_ info: String) -> [String: Double] {
        var out: [String: Double] = [:]
        let lines = info.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for line in lines {
            if let item = match(line) { out[item.no] = item.cap }
        }
        return out
    }

    static func groupedInt(_ v: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    static func fmt1(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
}

// MARK: - Wrapping row of chips (Android: ChipGroup)

struct HouseChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, width: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + 4
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + 4
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
