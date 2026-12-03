import SwiftUI

struct HousesView: View {
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        let houses = store.houses.filter { !$0.deleted }.sorted { $0.houseNumber < $1.houseNumber }
        let busy = houses.filter { house in
            store.activeFlocks.contains(where: { sameHouse($0.house, house.houseNumber) })
        }.count

        ScreenFrame(title: L.t("t_houses"), refresh: { await store.load() }) {
            if !houses.isEmpty {
                SummaryBanner(
                    title: String(format: L.t("houses_count"), houses.count),
                    subtitle: "\(L.t("in_prod")): \(busy) · \(L.t("free")): \(houses.count - busy)"
                )
            }

            StateNote(loading: store.loading, error: store.error, empty: houses.isEmpty) {
                Task { await store.load() }
            }

            ForEach(houses) { house in
                houseCard(house)
            }

            ViewOnlyNote()
        }
    }

    private func houseCard(_ house: House) -> some View {
        let flock = store.activeFlocks.first(where: { sameHouse($0.house, house.houseNumber) })
        let birds = flock?.currentBirdCount ?? 0
        let density = house.areaM2 > 0 ? Double(birds) / house.areaM2 : 0
        let flockText = flock.map { "\(L.t("flock_l")) \($0.flockNo)" } ?? L.t("free")
        let birdsText = birds > 0 ? formatInt(birds) : ""
        let densityText = density > 0 ? "\(formatNumber(density, digits: 1)) \(L.t("per_m2"))" : ""

        return RecordCard(
            title: "\(L.t("house_l")) \(house.houseNumber)",
            subtitle: house.address,
            badge: flockText,
            accent: flock == nil ? Theme.muted : Theme.teal,
            rows: [
                Pair(key: L.t("area"), value: amount(house.areaM2, "m²")),
                Pair(key: L.t("birds_l"), value: birdsText),
                Pair(key: L.t("per_m2"), value: densityText),
                Pair(key: L.t("feeders"), value: house.feederCount > 0 ? "\(house.feederCount)" : ""),
                Pair(key: L.t("drinkers"), value: house.drinkerCount > 0 ? "\(house.drinkerCount)" : ""),
                Pair(key: L.t("silos"), value: house.silosInfo),
                Pair(key: L.t("fans"), value: house.fanCount > 0 ? "\(house.fanCount)" : "")
            ]
        )
    }
}
