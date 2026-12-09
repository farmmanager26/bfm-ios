import SwiftUI

/// Android: FlockListActivity + item_flock_card.xml + FlockCardAdapter.
struct FlockListView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    private enum Filter { case all, active, finished }

    @State private var filter: Filter = .all
    @State private var showHelp = false
    @State private var actionsFor: Flock?
    @State private var deleteTarget: Flock?
    @State private var editSyncId: String?
    @State private var toastMessage: String?
    @State private var sales: [DLSale] = []
    @State private var deleting = false

    /// Android: flock.status == "in_production"
    private func inProduction(_ flock: Flock) -> Bool {
        flock.status.trimmingCharacters(in: .whitespaces).lowercased() == "in_production"
    }

    private var allFlocks: [Flock] {
        store.flocks.filter { !$0.deleted }.sorted { a, b in
            if a.house != b.house {
                let x = Int(a.house) ?? Int.max, y = Int(b.house) ?? Int.max
                return x != y ? x < y : a.house < b.house
            }
            return a.flockNo > b.flockNo
        }
    }

    /// Android: initial birds minus dead, culled and sold (current count minus losses when there is no initial).
    private func birds(_ flock: Flock) -> Int {
        var dead = 0, culled = 0
        for log in store.logs where sameHouse(log.houseNumber, flock.house) && log.flockNo == flock.flockNo {
            dead += log.deadBirds
            culled += log.culledBirds
        }
        let sold = sales.filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo }
            .reduce(0) { $0 + $1.soldCount }
        let value = flock.initialBirdCount > 0
            ? flock.initialBirdCount - dead - culled - sold
            : flock.currentBirdCount - dead - culled
        return max(0, value)
    }

    private var shown: [Flock] {
        switch filter {
        case .all: return allFlocks
        case .active: return allFlocks.filter { inProduction($0) }
        case .finished: return allFlocks.filter { !inProduction($0) }
        }
    }

    var body: some View {
        let activeCount = allFlocks.filter { inProduction($0) }.count
        let finishedCount = allFlocks.count - activeCount
        let totalBirds = shown.reduce(0) { $0 + birds($1) }

        VStack(spacing: 0) {
            MedTopBar(title: AL.t("mx_fl_title"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    tab(AL.t("mx_fl_tab_all") + " \(allFlocks.count)", on: filter == .all) { filter = .all }
                    tab(AL.t("in_production_small") + " \(activeCount)", on: filter == .active) { filter = .active }
                    tab(AL.t("status_finished") + " \(finishedCount)", on: filter == .finished) { filter = .finished }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 4)

            HStack {
                Text(AL.f("mx_fl_total", HouseSilos.groupedInt(totalBirds)))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Capsule().fill(MC.teal))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .opacity(store.loading && allFlocks.isEmpty ? 0 : 1)

            ZStack {
                if shown.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(shown) { flock in card(flock) }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                    .refreshable { await reload() }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await reload() }
        .navigationDestination(item: $editSyncId) { id in
            FlockRegistrationView(editSyncId: id)
        }
        .alert(AL.t("flock_list_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("flock_list_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .confirmationDialog(
            actionsFor.map { AL.f("mx_fl_card_title", $0.house, $0.flockNo) } ?? "",
            isPresented: Binding(get: { actionsFor != nil }, set: { if !$0 { actionsFor = nil } }),
            titleVisibility: .visible
        ) {
            Button(AL.t("edit_button")) {
                if let flock = actionsFor { editSyncId = flock.syncId }
                actionsFor = nil
            }
            Button(AL.t("delete_button"), role: .destructive) {
                deleteTarget = actionsFor
                actionsFor = nil
            }
            Button(AL.t("cancel_button"), role: .cancel) { actionsFor = nil }
        }
        .alert(AL.t("delete_flock_title"), isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button(AL.t("delete_button"), role: .destructive) {
                if let flock = deleteTarget { Task { await delete(flock) } }
                deleteTarget = nil
            }
            Button(AL.t("cancel_button"), role: .cancel) { deleteTarget = nil }
        } message: {
            Text(AL.f("delete_flock_message", deleteTarget?.flockNo ?? 0, deleteTarget?.house ?? ""))
        }
    }

    // MARK: data

    private func reload() async {
        await store.load()
        if let list: [DLSale] = try? await store.api.get("/api/sells") { sales = list }
    }

    // Android: FlockSyncRepository.deleteFlockEverywhere -> DELETE /api/v1/flock-states/{syncId}
    private func delete(_ flock: Flock) async {
        guard !deleting else { return }
        deleting = true
        defer { deleting = false }
        let body: [String: Any] = [
            "source": "ANDROID",
            "clientUpdatedAtMillis": Int(Date().timeIntervalSince1970 * 1000)
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: body)
            try await store.api.send("DELETE", "/api/v1/flock-states/\(flock.syncId)", body: data)
        } catch {
            toastMessage = AL.f("error_prefix", error.localizedDescription)
            return
        }
        await reload()
        toastMessage = AL.t("flock_deleted")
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
        let none = allFlocks.isEmpty
        return VStack(spacing: 0) {
            Text(AL.t(none ? "mx_fl_empty_title" : "mx_fl_empty_tab"))
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(MC.text)
            if none {
                Text(AL.t("mx_fl_empty_hint"))
                    .font(.system(size: 13))
                    .foregroundColor(MC.sub)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
                NavigationLink(value: Route.registration) {
                    Text(AL.t("mx_fl_empty_add"))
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

    private func growthDay(_ flock: Flock) -> Int? {
        guard let start = Days.parseDelivery(flock.deliveryDate) else { return nil }
        return max(0, Days.between(start, Date()))
    }

    private func card(_ flock: Flock) -> some View {
        let active = inProduction(flock)
        let day = active ? growthDay(flock) : nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(AL.t(active ? "in_production_small" : "status_finished"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(active ? Color(hex: 0x4CAF50) : MC.sub)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(active ? Color(hex: 0xDDF3E4) : Color(hex: 0xEEF0F1)))
                if let day {
                    Text(AL.f("mx_fl_day", day))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(AT.tealText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xE3F6F3)))
                }
                Spacer()
                Button { actionsFor = flock } label: {
                    Text("\u{22EF}")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(MC.sub)
                        .frame(width: 48, height: 40)
                }
            }
            Text(AL.f("mx_fl_card_title", flock.house, flock.flockNo))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(MC.text)
                .padding(.trailing, 8)
            HStack(spacing: 6) {
                cell(AL.t("delivery_date"), flock.deliveryDate)
                cell(AL.t("mx_fl_birds"), HouseSilos.groupedInt(birds(flock)))
            }
            .padding(.top, 10)
            .padding(.trailing, 8)
            HStack(spacing: 6) {
                cell(AL.t("cross"), flock.cross)
                cell(AL.t("mx_fl_supplier"), flock.supplier)
            }
            .padding(.top, 6)
            .padding(.trailing, 8)
        }
        .padding(.leading, 14)
        .padding(.top, 6)
        .padding(.trailing, 6)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
    }
}
