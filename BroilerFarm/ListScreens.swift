import SwiftUI

// MARK: - Disinfection

struct DisinfectionView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var loader = Loader<DisinfectionResponse>("/api/disinfection")

    var body: some View {
        let records = (loader.value?.records ?? []).sorted { $0.dateMillis > $1.dateMillis }

        ScreenFrame(title: L.t("t_disinfection"), refresh: { await loader.load(store.api) }) {
            StateNote(loading: loader.loading, error: loader.error, empty: records.isEmpty) {
                Task { await loader.load(store.api) }
            }

            ForEach(records) { record in
                RecordCard(
                    title: shortDate(record.dateMillis),
                    subtitle: houseFlock(record.houseNumber, record.flockNo),
                    badge: record.productName.isEmpty ? nil : record.productName,
                    rows: [
                        Pair(key: L.t("area"), value: amount(record.areaM2, "m²")),
                        Pair(key: L.t("dosage"), value: record.dosage),
                        Pair(key: L.t("method"), value: record.method),
                        Pair(key: L.t("used"), value: amount(record.used, record.unit, 1)),
                        Pair(key: L.t("exposure"), value: amount(record.exposureHours, L.t("hours"), 1)),
                        Pair(key: L.t("responsible"), value: record.responsible)
                    ]
                )
            }

            ViewOnlyNote()
        }
        .task { await loader.load(store.api) }
    }
}

// MARK: - Medicine

struct MedicineView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var loader = Loader<MedicineResponse>("/api/medicine")
    @State private var tab = 0

    var body: some View {
        let treatments = (loader.value?.treatments ?? []).sorted { $0.startDateMillis > $1.startDateMillis }
        let vaccinations = (loader.value?.vaccinations ?? []).sorted { $0.dateDayMillis > $1.dateDayMillis }
        let empty = tab == 0 ? treatments.isEmpty : vaccinations.isEmpty

        ScreenFrame(title: L.t("t_medicine"), refresh: { await loader.load(store.api) }) {
            TabSwitch(titles: [L.t("treatments"), L.t("vaccinations")], selection: $tab)

            StateNote(loading: loader.loading, error: loader.error, empty: empty) {
                Task { await loader.load(store.api) }
            }

            if tab == 0 {
                ForEach(treatments) { item in
                    RecordCard(
                        title: item.medicineName.isEmpty ? item.disease : item.medicineName,
                        subtitle: "\(shortDate(item.startDateMillis)) · \(houseFlock(item.houseNumber, item.flockNo))",
                        badge: item.treatmentDays > 0 ? "\(item.treatmentDays) \(L.t("days"))" : nil,
                        accent: Theme.amber,
                        rows: [
                            Pair(key: L.t("disease"), value: item.disease),
                            Pair(key: L.t("dosage"), value: item.dosage),
                            Pair(key: L.t("used"), value: amount(item.usedAmount, item.usedUnit, 1)),
                            Pair(key: L.t("withdrawal"), value: withdrawalText(item.withdrawalDays, item.withdrawalEndMillis))
                        ]
                    )
                }
            } else {
                ForEach(vaccinations) { item in
                    RecordCard(
                        title: item.vaccineName.isEmpty ? item.disease : item.vaccineName,
                        subtitle: "\(shortDate(item.dateDayMillis)) · \(houseFlock(item.houseNumber, item.flockNo))",
                        rows: [
                            Pair(key: L.t("disease"), value: item.disease),
                            Pair(key: L.t("dosage"), value: item.dosage),
                            Pair(key: L.t("method"), value: item.method),
                            Pair(key: L.t("doses"), value: number(item.usedDoses))
                        ]
                    )
                }
            }

            ViewOnlyNote()
        }
        .task { await loader.load(store.api) }
    }
}

// MARK: - Sales

struct SalesView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var loader = Loader<[Sale]>("/api/sells")

    var body: some View {
        let sales = (loader.value ?? []).sorted { $0.dateMillis > $1.dateMillis }
        let total = sales.reduce(0) { $0 + $1.soldCount }

        ScreenFrame(title: L.t("t_sales"), refresh: { await loader.load(store.api) }) {
            if !sales.isEmpty {
                SummaryBanner(title: "\(L.t("total_sold")): \(formatInt(total))", subtitle: "\(sales.count)")
            }

            StateNote(loading: loader.loading, error: loader.error, empty: sales.isEmpty) {
                Task { await loader.load(store.api) }
            }

            ForEach(sales) { sale in
                RecordCard(
                    title: shortDate(sale.dateMillis),
                    subtitle: houseFlock(sale.houseNumber, sale.flockNo),
                    badge: sale.cycleFinished ? L.t("cycle_closed") : nil,
                    rows: [
                        Pair(key: L.t("customer"), value: sale.customerName),
                        Pair(key: L.t("birds_sold"), value: formatInt(sale.soldCount)),
                        Pair(key: L.t("weight_kg"), value: number(sale.totalWeightKg, 1))
                    ]
                )
            }

            ViewOnlyNote()
        }
        .task { await loader.load(store.api) }
    }
}

// MARK: - Storage

struct StorageView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var loader = Loader<StorageResponse>("/api/storage")
    @State private var tab = 0

    var body: some View {
        let feed = (loader.value?.feed ?? []).sorted { $0.dateDayMillis > $1.dateDayMillis }
        let pharmacy = (loader.value?.pharmacy ?? []).sorted { $0.dateDayMillis > $1.dateDayMillis }
        let empty = tab == 0 ? feed.isEmpty : pharmacy.isEmpty
        let feedTotal = feed.reduce(0) { $0 + $1.quantityKg }

        ScreenFrame(title: L.t("t_storage"), refresh: { await loader.load(store.api) }) {
            TabSwitch(titles: [L.t("feed_tab"), L.t("pharmacy_tab")], selection: $tab)

            if tab == 0 && !feed.isEmpty {
                SummaryBanner(title: "\(L.t("total_feed")): \(formatNumber(feedTotal)) kg", subtitle: "\(feed.count)")
            }

            StateNote(loading: loader.loading, error: loader.error, empty: empty) {
                Task { await loader.load(store.api) }
            }

            if tab == 0 {
                ForEach(feed) { item in
                    RecordCard(
                        title: shortDate(item.dateDayMillis),
                        subtitle: "\(L.t("house_l")) \(item.houseNumber)",
                        badge: "\(formatNumber(item.quantityKg)) kg",
                        rows: [
                            Pair(key: L.t("supplier"), value: item.supplierName),
                            Pair(key: L.t("feed_type"), value: item.feedType),
                            Pair(key: L.t("silo"), value: item.siloNo)
                        ]
                    )
                }
            } else {
                ForEach(pharmacy) { item in
                    RecordCard(
                        title: item.medicineName,
                        subtitle: "\(shortDate(item.dateDayMillis)) · \(L.t("house_l")) \(item.houseNumber)",
                        badge: item.quantity > 0 ? amount(item.quantity, item.unit, 1) : nil,
                        accent: Theme.amber,
                        rows: [
                            Pair(key: L.t("category"), value: item.category),
                            Pair(key: L.t("withdrawal"), value: withdrawalText(item.withdrawalDays, 0))
                        ]
                    )
                }
            }

            ViewOnlyNote()
        }
        .task { await loader.load(store.api) }
    }
}

// MARK: - Economy

struct EconomyView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var loader = Loader<EconomyResponse>("/api/economy")

    var body: some View {
        let expenses = (loader.value?.expenses ?? []).sorted { $0.dateMillis > $1.dateMillis }
        let actual = expenses.filter { $0.status.uppercased() != "PLANNED" }
        let planned = expenses.filter { $0.status.uppercased() == "PLANNED" }
        let currency = expenses.first(where: { !$0.currency.isEmpty })?.currency ?? ""
        let spent = actual.reduce(0) { $0 + $1.amount }
        let plannedSum = planned.reduce(0) { $0 + $1.amount }
        let byCategory = Dictionary(grouping: actual, by: { $0.categoryName })
            .map { (name: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.sum > $1.sum }

        ScreenFrame(title: L.t("t_economy"), refresh: { await loader.load(store.api) }) {
            if !expenses.isEmpty {
                SummaryBanner(
                    title: "\(L.t("spent")): \(formatNumber(spent)) \(currency)",
                    subtitle: "\(L.t("planned_total")): \(formatNumber(plannedSum)) \(currency)"
                )

                if !byCategory.isEmpty {
                    RecordCard(
                        title: L.t("by_category"),
                        rows: byCategory.map { categoryRow($0.name, $0.sum, currency) }
                    )
                }
            }

            StateNote(loading: loader.loading, error: loader.error, empty: expenses.isEmpty) {
                Task { await loader.load(store.api) }
            }

            ForEach(expenses.prefix(60)) { item in
                RecordCard(
                    title: item.categoryName.isEmpty ? L.t("expenses") : item.categoryName,
                    subtitle: "\(shortDate(item.dateMillis)) · \(houseFlock(item.houseNumber, item.flockNo))",
                    badge: "\(formatNumber(item.amount)) \(item.currency)",
                    accent: isPlanned(item) ? Theme.amber : Theme.teal,
                    rows: [
                        Pair(key: L.t("vendor"), value: item.vendor),
                        Pair(key: L.t("description"), value: item.description),
                        Pair(key: L.t("status"), value: isPlanned(item) ? L.t("planned") : L.t("actual"))
                    ]
                )
            }

            ViewOnlyNote()
        }
        .task { await loader.load(store.api) }
    }
}

// MARK: - Reports

struct ReportsView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(Theme.teal)
            Text(L.t("reports_note"))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(L.t("t_reports"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func isPlanned(_ item: Expense) -> Bool {
    item.status.uppercased() == "PLANNED"
}

private func categoryRow(_ name: String, _ sum: Double, _ currency: String) -> Pair {
    Pair(key: name.isEmpty ? "-" : name, value: "\(formatNumber(sum)) \(currency)")
}

private func withdrawalText(_ days: Int, _ endMillis: Double) -> String {
    if days <= 0 { return "" }
    if endMillis > 0 { return "\(days) \(L.t("days")) → \(shortDate(endMillis))" }
    return "\(days) \(L.t("days"))"
}
