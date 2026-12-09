import Foundation
import SwiftUI

// MARK: - Flock overview calculations (Android: FlockOverviewActivity.refreshOverview / buildFleetItem)

enum FO {
    static let dayMs = 86_400_000

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: AL.t(key), locale: Locale(identifier: AL.code), arguments: args)
    }

    static func num(_ value: Double?, _ digits: Int) -> String {
        guard let value else { return "\u{2014}" }
        return ProdCalc.fmt(value, digits)
    }

    static func grouped(_ n: Int) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.locale = Locale(identifier: AL.code)
        return nf.string(from: NSNumber(value: n)) ?? String(n)
    }

    static func isActive(_ status: String) -> Bool {
        status.caseInsensitiveCompare("in_production") == .orderedSame
    }

    static func todayStart() -> Int { DLDay.millis(Date()) }

    static func dayStart(_ millis: Int) -> Int { DLDay.millis(ProdCalc.date(millis)) }

    /// Whole days from `a` to `b` (both are day starts); may be negative.
    static func daysBetween(_ a: Int, _ b: Int) -> Int {
        Int((Double(b - a) / Double(dayMs)).rounded())
    }

    static func stageText(_ day: Int, _ status: String) -> String {
        let key: String
        if !isActive(status) { key = "stage_completion" }
        else if day <= 0 { key = "stage_unknown" }
        else if day <= 7 { key = "stage_start" }
        else if day <= 21 { key = "stage_growth" }
        else if day <= 35 { key = "stage_finish" }
        else { key = "stage_completion" }
        return f("stage_value", AL.t(key))
    }

    static func timeOfDay(_ raw: String) -> String {
        switch raw.lowercased() {
        case "morning": return AL.t("morning")
        case "evening": return AL.t("evening")
        default: return raw
        }
    }

    static func latestLog(_ logs: [DLEntry]) -> DLEntry? {
        func rank(_ l: DLEntry) -> Int { l.timeOfDay == "evening" ? 1 : 0 }
        return logs.max { a, b in
            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis < b.dateDayMillis }
            return rank(a) < rank(b)
        }
    }

    static func lastMedicineLog(_ logs: [DLEntry]) -> DLEntry? {
        latestLog(logs.filter { $0.actualMedicineUsed > 0 && !$0.medicineName.isEmpty })
    }

    static func finishedSell(_ sells: [SellRecord]) -> SellRecord? {
        sells.filter { $0.cycleFinished }.max { $0.dateMillis < $1.dateMillis }
    }

    static func isOut(_ s: NormStatus) -> Bool { s == .warning || s == .critical }

    /// "31.0-32.0 C", "<= 0.30 %", "~ 80.0" depending on which bounds the profile has.
    static func rangeText(_ norm: DayNorm?, _ digits: Int, _ unit: String, scale: Double = 1) -> String? {
        guard let norm else { return nil }
        func fm(_ v: Double) -> String { ProdCalc.fmt(v * scale, digits) }
        if let lo = norm.warningMin, let hi = norm.warningMax { return fm(lo) + "\u{2013}" + fm(hi) + unit }
        if let hi = norm.warningMax { return "\u{2264} " + fm(hi) + unit }
        if let lo = norm.warningMin { return "\u{2265} " + fm(lo) + unit }
        if let t = norm.targetValue { return "\u{2248} " + fm(t) + unit }
        return nil
    }

    static func normLine(_ range: String?) -> String {
        guard let range else { return AL.t("overview_norm_none") }
        return f("overview_norm_value", range)
    }

    static func dailyNorm(_ norm: DayNorm?, birds: Double, key: String) -> String {
        guard let range = rangeText(norm, 1, "", scale: birds / 1000) else { return AL.t("overview_norm_none") }
        return f(key, range)
    }

    /// Colour comes from the norm status; out-of-norm values also get an arrow (above / below).
    static func value(_ text: String, _ value: Double?, _ norm: DayNorm?) -> FOVal {
        let status = NormEngine.classify(value, norm)
        var shown = text
        if let v = value, let n = norm, isOut(status) {
            let above = (n.criticalMax != nil && v > n.criticalMax!) || (n.warningMax != nil && v > n.warningMax!)
            let below = (n.criticalMin != nil && v < n.criticalMin!) || (n.warningMin != nil && v < n.warningMin!)
            let mark = above ? " \u{25B2}" : (below ? " \u{25BC}" : "")
            if !mark.isEmpty && !shown.hasSuffix(mark) { shown += mark }
        }
        return FOVal(text: shown, status: status)
    }
}

struct FOVal {
    var text: String
    var status: NormStatus

    var color: Color {
        switch status {
        case .critical: return Color(hex: 0xF44336)
        case .warning: return Color(hex: 0xD97706)
        default: return Color.black
        }
    }
}

// MARK: - Data

struct FOData {
    var prod = ProdBundle()
    var treatments: [MedTreatment] = []

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> FOData {
        async let p = ProdBundle.load(api)
        async let t: [MedTreatment]? = fetch(api, "/api/medicine/treatments")
        var data = FOData()
        data.prod = await p
        data.treatments = (await t) ?? []
        return data
    }

    var houses: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for f in prod.latestFlocks {
            let key = f.house.lowercased()
            if seen.insert(key).inserted { list.append(f.house) }
        }
        return list.sorted { a, b in
            let x = Int(a) ?? Int.max, y = Int(b) ?? Int.max
            return x != y ? x < y : a < b
        }
    }

    func flockNumbers(house: String) -> [Int] {
        prod.latestFlocks.filter { sameHouse($0.house, house) }.map { $0.flockNo }.sorted()
    }

    func logs(_ f: Flock) -> [DLEntry] {
        prod.logs.filter { sameHouse($0.houseNumber, f.house) && $0.flockNo == f.flockNo }
    }

    func sells(_ f: Flock) -> [SellRecord] {
        prod.sells.filter { sameHouse($0.houseNumber, f.house) && $0.flockNo == f.flockNo }
    }

    /// Withdrawal end of the last medicine given to the flock (day start), if it is still running.
    func withdrawalUntil(_ f: Flock, today: Int) -> (until: Int, medicine: String)? {
        guard let med = FO.lastMedicineLog(logs(f)), let id = med.activeTreatmentId,
              let treatment = treatments.first(where: { $0.clientTreatmentId == id }) else { return nil }
        let until = ProdCalc.addDays(FO.dayStart(med.dateDayMillis), treatment.withdrawalDays)
        if today <= until { return (until, med.medicineName) }
        return nil
    }
}

// MARK: - Fleet (all flocks)

struct FOFleetItem: Identifiable {
    var id: String { house.lowercased() + "#" + String(flockNo) }
    let house: String
    let flockNo: Int
    let active: Bool
    let day: Int
    let stageText: String
    let startMillis: Int
    let endMillis: Int?
    let initial: Int
    let alive: Int
    let sold: Int
    let mortalityPct: Double
    let mortalityStatus: NormStatus
    let waterL: Double?
    let feedKg: Double?
    let ratio: Double?
    let noLogToday: Bool
    let lastLogText: String
    let withdrawalUntil: Int?
    let avgWeightKg: Double?
}

enum FOFleet {
    static func item(_ f: Flock, _ data: FOData, today: Int) -> FOFleetItem {
        let active = FO.isActive(f.status)
        let start = ProdCalc.parseMillis(f.deliveryDate)
        let logs = data.logs(f)
        let sells = data.sells(f)
        let latest = FO.latestLog(logs)
        let dead = logs.reduce(0) { $0 + $1.deadBirds }
        let culled = logs.reduce(0) { $0 + $1.culledBirds }
        let totalFeed = logs.reduce(0.0) { $0 + $1.feedKg }
        let totalWater = logs.reduce(0.0) { $0 + $1.waterL }
        let sold = sells.reduce(0) { $0 + $1.soldCount }
        let soldKg = sells.reduce(0.0) { $0 + $1.totalWeightKg }

        var endMillis: Int?
        if !active { endMillis = FO.finishedSell(sells)?.dateMillis ?? latest?.dateDayMillis }

        let day: Int
        if active {
            day = max(0, ProdCalc.cycleDay(f.deliveryDate))
        } else if start > 0, let end = endMillis {
            day = max(0, FO.daysBetween(FO.dayStart(start), FO.dayStart(end)))
        } else {
            day = 0
        }

        let initial = f.initialBirdCount
        let alive = max(0, initial - dead - culled - sold)
        let mortalityPct = initial > 0 ? Double(dead + culled) * 100.0 / Double(initial) : 0
        let profile = NormEngine.effectiveProfile(data.prod.profiles, cross: f.cross)
        let mortalityStatus = NormEngine.classify(mortalityPct, NormEngine.interpolate(profile, metric: "mortality", day: day))

        var ratio: Double?
        if active {
            if let l = latest, l.feedKg > 0 { ratio = l.waterL / l.feedKg }
        } else if totalFeed > 0 {
            ratio = totalWater / totalFeed
        }

        let noLogToday = active && (latest == nil || FO.dayStart(latest!.dateDayMillis) < today)
        let lastText: String
        if let l = latest {
            lastText = FO.f("last_update_value", FO.timeOfDay(l.timeOfDay), ProdCalc.dmy(l.dateDayMillis))
        } else {
            lastText = AL.t("flock_ov_nolog_yet")
        }

        var wd: Int?
        if active, let w = data.withdrawalUntil(f, today: today) { wd = w.until }

        return FOFleetItem(
            house: f.house, flockNo: f.flockNo, active: active, day: day,
            stageText: FO.stageText(day, f.status), startMillis: start, endMillis: endMillis,
            initial: initial, alive: alive, sold: sold, mortalityPct: mortalityPct,
            mortalityStatus: mortalityStatus, waterL: latest?.waterL, feedKg: latest?.feedKg,
            ratio: ratio, noLogToday: noLogToday, lastLogText: lastText, withdrawalUntil: wd,
            avgWeightKg: (sold > 0 && soldKg > 0) ? soldKg / Double(sold) : nil)
    }

    static func items(_ data: FOData, house: String?) -> [FOFleetItem] {
        let today = FO.todayStart()
        var flocks = data.prod.latestFlocks
        if let house, !house.isEmpty { flocks = flocks.filter { sameHouse($0.house, house) } }
        return flocks.map { item($0, data, today: today) }
    }

    static func activeSorted(_ items: [FOFleetItem]) -> [FOFleetItem] {
        items.filter { $0.active }.sorted { a, b in
            let x = Int(a.house) ?? Int.max, y = Int(b.house) ?? Int.max
            if x != y { return x < y }
            if a.house != b.house { return a.house < b.house }
            return a.flockNo > b.flockNo
        }
    }

    static func finishedSorted(_ items: [FOFleetItem]) -> [FOFleetItem] {
        items.filter { !$0.active }.sorted { ($0.endMillis ?? $0.startMillis) > ($1.endMillis ?? $1.startMillis) }
    }
}

// MARK: - Detail of one flock

struct FODetail {
    let flock: Flock
    let inProduction: Bool
    let dayText: String
    let stageText: String
    let birdsText: String
    let birdsNumber: String
    let initialText: String
    let progress: Double

    let startDate: String
    let finishDate: String
    let initialChicks: String
    let supplier: String
    let cross: String
    let customer: String

    // TODAY
    let lastUpdate: String
    let stale: String?
    let water: String
    let feed: String
    let dead: String
    let culled: String
    let ratio: String
    let sold: String
    let waterNorm: String
    let feedNorm: String
    let temp: FOVal
    let humidity: FOVal
    let co2: FOVal
    let tempNorm: String
    let humidityNorm: String
    let co2Norm: String

    // TOTAL
    let summaryTitle: String
    let totalFeed: String
    let totalDead: String
    let totalWater: String
    let totalCulled: String
    let totalRatio: String
    let totalSold: String
    let mortality: FOVal
    let mortalityNorm: String

    let attention: String?
    let treatment: String?
    let hasLog: Bool

    static func build(_ f: Flock, _ data: FOData) -> FODetail {
        let inProd = FO.isActive(f.status)
        let logs = data.logs(f)
        let sells = data.sells(f)
        let latest = FO.latestLog(logs)
        let today = FO.todayStart()

        let totalDead = logs.reduce(0) { $0 + $1.deadBirds }
        let totalCulled = logs.reduce(0) { $0 + $1.culledBirds }
        let totalFeed = logs.reduce(0.0) { $0 + $1.feedKg }
        let totalWater = logs.reduce(0.0) { $0 + $1.waterL }
        let sold = sells.reduce(0) { $0 + $1.soldCount }
        let initial = f.initialBirdCount
        let totalLoss = totalDead + totalCulled
        let actual = max(0, initial - totalDead - totalCulled - sold)

        let currentDay = max(0, ProdCalc.cycleDay(f.deliveryDate))
        let profile = NormEngine.effectiveProfile(data.prod.profiles, cross: f.cross)
        func norm(_ metric: String) -> DayNorm? { NormEngine.interpolate(profile, metric: metric, day: currentDay) }

        var flagged: [String] = []

        let finished = FO.finishedSell(sells)
        let finishDate = finished.map { FO.f("finish_date_value", ProdCalc.dmy($0.dateMillis)) } ?? AL.t("finish_date_dash")
        let customer = finished.map { FO.f("customer_value", $0.customerName) } ?? AL.t("customer_dash")

        let mortalityPct = initial > 0 ? Double(totalLoss) * 100.0 / Double(initial) : 0
        let mortNorm = norm("mortality")
        let mortality = FO.value(FO.f("mortality_value", mortalityPct, totalLoss), mortalityPct, mortNorm)
        if FO.isOut(mortality.status) { flagged.append(AL.t("overview_metric_mortality")) }

        let cumulativeRatio: String = totalFeed > 0
            ? FO.f("water_feed_ratio_short_value", totalWater / totalFeed)
            : AL.t("water_feed_ratio_short")

        var lastUpdate = AL.t("last_update_dash")
        var stale: String?
        var water = AL.t("water_dash"), feed = AL.t("feed_dash")
        var dead = AL.t("dead_dash"), culled = AL.t("culled_dash")
        var ratio = AL.t("water_feed_ratio_short"), soldToday = AL.t("overview_sold_dash")
        var temp = FOVal(text: AL.t("unit_celsius"), status: .unknown)
        var hum = FOVal(text: AL.t("unit_percent"), status: .unknown)
        var co2 = FOVal(text: AL.t("unit_ppm"), status: .unknown)

        if let l = latest {
            feed = FO.f("feed_value_double", l.feedKg)
            water = FO.f("water_value_double", l.waterL)
            dead = FO.f("dead_value_int", l.deadBirds)
            culled = FO.f("culled_value_int", l.culledBirds)
            if l.feedKg > 0 { ratio = FO.f("water_feed_ratio_short_value", l.waterL / l.feedKg) }

            if l.houseTempC > 0 {
                temp = FO.value(FO.f("temperature_value", l.houseTempC), l.houseTempC, norm("temperature"))
                if FO.isOut(temp.status) { flagged.append(AL.t("overview_metric_temperature")) }
            }
            if l.humidityPct > 0 {
                hum = FO.value(FO.f("humidity_value", l.humidityPct), l.humidityPct, norm("humidity"))
                if FO.isOut(hum.status) { flagged.append(AL.t("overview_metric_humidity")) }
            }
            if l.co2Ppm > 0 {
                co2 = FO.value(FO.f("co2_value", l.co2Ppm), l.co2Ppm, norm("co2"))
                if FO.isOut(co2.status) { flagged.append(AL.t("overview_metric_co2")) }
            }

            let logDay = FO.dayStart(l.dateDayMillis)
            let nextDay = FO.dayStart(logDay + 25 * 3_600_000)
            let soldOnDay = sells.filter { $0.dateMillis >= logDay && $0.dateMillis < nextDay }.reduce(0) { $0 + $1.soldCount }
            soldToday = FO.f("overview_sold_value", soldOnDay)

            let staleDays = FO.daysBetween(logDay, today)
            if staleDays >= 2 { stale = FO.f("overview_stale_data", staleDays) }
            lastUpdate = FO.f("last_update_value", FO.timeOfDay(l.timeOfDay), ProdCalc.dmy(l.dateDayMillis))
        }

        let attention: String? = (inProd && !flagged.isEmpty)
            ? FO.f("overview_attention", flagged.joined(separator: ", "))
            : nil

        var treatment: String?
        if inProd, let w = data.withdrawalUntil(f, today: today) {
            treatment = FO.f("active_medicine_withdrawal", w.medicine, ProdCalc.dmy(w.until))
        }

        let number = String(actual)
        return FODetail(
            flock: f, inProduction: inProd,
            dayText: currentDay > 0 ? FO.f("day_value_int", currentDay) : AL.t("day_dash"),
            stageText: FO.stageText(currentDay, f.status),
            birdsText: FO.f("actual_birds_value", actual), birdsNumber: number,
            initialText: FO.f("overview_of_initial", initial),
            progress: initial > 0 ? Double(min(100, max(0, actual * 100 / initial))) / 100 : 0,
            startDate: FO.f("start_date_value", f.deliveryDate),
            finishDate: finishDate,
            initialChicks: FO.f("initial_chicks_value", initial),
            supplier: FO.f("supplier_value", f.supplier),
            cross: FO.f("cross_value", f.cross),
            customer: customer,
            lastUpdate: lastUpdate, stale: stale,
            water: water, feed: feed, dead: dead, culled: culled, ratio: ratio, sold: soldToday,
            waterNorm: FO.dailyNorm(norm("water"), birds: Double(actual), key: "overview_norm_day_water"),
            feedNorm: FO.dailyNorm(norm("feed"), birds: Double(actual), key: "overview_norm_day_feed"),
            temp: temp, humidity: hum, co2: co2,
            tempNorm: FO.normLine(FO.rangeText(norm("temperature"), 1, " \u{00B0}C")),
            humidityNorm: FO.normLine(FO.rangeText(norm("humidity"), 0, " %")),
            co2Norm: FO.normLine(FO.rangeText(norm("co2"), 0, " ppm")),
            summaryTitle: currentDay > 0 ? FO.f("cumulative_summary_to_day", currentDay) : AL.t("cumulative_summary"),
            totalFeed: FO.f("total_feed_value", totalFeed),
            totalDead: FO.f("total_dead_value", totalLoss),
            totalWater: FO.f("total_water_value", totalWater),
            totalCulled: FO.f("total_culled_value", totalCulled),
            totalRatio: cumulativeRatio,
            totalSold: FO.f("overview_total_sold_value", sold),
            mortality: mortality,
            mortalityNorm: FO.normLine(FO.rangeText(mortNorm, 2, " %")),
            attention: attention, treatment: treatment,
            hasLog: latest != nil)
    }
}
