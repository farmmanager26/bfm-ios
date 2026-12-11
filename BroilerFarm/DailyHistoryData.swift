import Foundation
import SwiftUI

// MARK: - Daily history: filters, table, chart and alert logic
// Android: DailyHistoryActivity, DailyHistoryFilterState, HistoryChartRenderer, HistoryAlertModels, NormsStorage.

enum HShift { case all, morning, evening }

/// Android: HistoryColumn (the order of the cases is the order of the table columns).
enum HCol: Int, CaseIterable, Hashable {
    case date, day, me, chicks, dead, culled, sold, diagnosis, mortality, water, feed
    case avgTemp, avgHumidity, avgCo2, medicineName, medicineUsed

    var titleKey: String {
        switch self {
        case .date: return "date"
        case .day: return "day"
        case .me: return "shift"
        case .chicks: return "chicks"
        case .dead: return "dead"
        case .culled: return "culled"
        case .sold: return "history_sold_column"
        case .diagnosis: return "diagnosis"
        case .mortality: return "mortality"
        case .water: return "total_water"
        case .feed: return "feed"
        case .avgTemp: return "house_temp"
        case .avgHumidity: return "humidity_percent"
        case .avgCo2: return "co2_ppm"
        case .medicineName: return "medicine_name"
        case .medicineUsed: return "medicine_used"
        }
    }

    /// Base width in dp (Android: baseColumnWidthPx).
    var baseWidth: CGFloat {
        switch self {
        case .date: return 66
        case .day: return 36
        case .me: return 36
        case .chicks: return 54
        case .dead: return 46
        case .culled: return 54
        case .sold: return 52
        case .diagnosis: return 130
        case .mortality: return 60
        case .water: return 54
        case .feed: return 50
        case .avgTemp: return 62
        case .avgHumidity: return 62
        case .avgCo2: return 66
        case .medicineName: return 110
        case .medicineUsed: return 80
        }
    }

    static let defaults: Set<HCol> = [.date, .day, .me, .chicks, .dead, .culled, .sold, .mortality, .water, .feed]
    static let climatePreset: Set<HCol> = [.date, .day, .me, .avgTemp, .avgHumidity, .avgCo2]
}

struct HFilter: Equatable {
    var house: String = ""
    var flockNo: Int? = nil
    var shift: HShift = .all
    var from: Int? = nil
    var to: Int? = nil
    var columns: Set<HCol> = HCol.defaults

    var orderedColumns: [HCol] { HCol.allCases.filter { columns.contains($0) } }
}

/// Indicators of the history chart (Android: HistMetric).
enum HMetric: Int, CaseIterable {
    case mortality, temp, humidity, co2, water, feed, weight, sold

    var labelKey: String {
        switch self {
        case .mortality: return "series_mortality"
        case .temp: return "series_temp"
        case .humidity: return "series_humidity"
        case .co2: return "series_co2"
        case .water: return "series_water"
        case .feed: return "series_feed"
        case .weight: return "series_weight"
        case .sold: return "series_sold"
        }
    }

    var unitKey: String {
        switch self {
        case .mortality: return "unit_percent"
        case .temp: return "unit_celsius"
        case .humidity: return "unit_percent"
        case .co2: return "unit_ppm"
        case .water: return "unit_l"
        case .feed: return "unit_kg"
        case .weight: return "unit_g"
        case .sold: return "unit_pcs"
        }
    }

    var icon: String {
        switch self {
        case .mortality: return "ic_mortality"
        case .temp: return "ic_temp"
        case .humidity: return "ic_humidity"
        case .co2: return "ic_co2"
        case .water: return "ic_water"
        case .feed: return "ic_feed"
        case .weight: return "ic_weight"
        case .sold: return "ic_sold"
        }
    }

    var normKey: String {
        switch self {
        case .temp: return "temperature"
        case .humidity: return "humidity"
        case .co2: return "co2"
        case .weight: return "weight"
        case .water: return "water"
        case .feed: return "feed"
        default: return ""
        }
    }

    var label: String { AL.t(labelKey) }
    var unit: String { AL.t(unitKey) }
}

// MARK: - Formatting helpers

enum HF {
    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: AL.t(key), locale: Locale(identifier: AL.code), arguments: args)
    }

    /// Fixed "." decimals, like Android's Locale.US formats.
    static func us(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, locale: Locale(identifier: "en_US"), arguments: args)
    }

    /// Whole numbers without decimals, otherwise one decimal (Android: formatSmart).
    static func smart(_ v: Double) -> String {
        if v.isFinite && abs(v) < 1e12 && v.truncatingRemainder(dividingBy: 1) == 0 { return String(Int(v)) }
        return us("%.1f", v)
    }

    /// Chart number: 0 / 1 / 2 decimals by size, trailing zeros removed (Android: HistoryChartRenderer.num).
    static func num(_ v: Double) -> String {
        let loc = Locale(identifier: AL.code)
        let s: String
        if abs(v) >= 100 { s = String(format: "%.0f", locale: loc, v) }
        else if abs(v) >= 10 { s = String(format: "%.1f", locale: loc, v) }
        else { s = String(format: "%.2f", locale: loc, v) }
        let sep = loc.decimalSeparator ?? "."
        guard s.contains(sep) else { return s }
        var out = s
        while out.hasSuffix("0") { out.removeLast() }
        if out.hasSuffix(sep) { out.removeLast(sep.count) }
        return out
    }

    static func title(_ c: HCol) -> String {
        if c == .mortality {
            let raw = AL.t("history_mortality_column")
            return (raw.components(separatedBy: ",").first ?? raw).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return AL.t(c.titleKey).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func endOfDay(_ millis: Int) -> Int {
        ProdCalc.addDays(FO.dayStart(millis), 1) - 1
    }

    static func withUnit(_ v: Double, _ m: HMetric) -> String { num(v) + " " + m.unit }
}

// MARK: - Legacy local norms (Android: NormsStorage default ranges, used when the cross has no profile)

struct HLegacy {
    let from: Int, to: Int
    let tMin: Double, tMax: Double
    let hMin: Double, hMax: Double
    let mortality: Double

    static let ranges: [HLegacy] = [
        HLegacy(from: 0, to: 3, tMin: 32, tMax: 34, hMin: 60, hMax: 70, mortality: 0.50),
        HLegacy(from: 4, to: 7, tMin: 30, tMax: 32, hMin: 60, hMax: 70, mortality: 0.40),
        HLegacy(from: 8, to: 14, tMin: 28, tMax: 30, hMin: 55, hMax: 70, mortality: 0.30),
        HLegacy(from: 15, to: 21, tMin: 26, tMax: 28, hMin: 55, hMax: 70, mortality: 0.25),
        HLegacy(from: 22, to: 28, tMin: 23, tMax: 26, hMin: 50, hMax: 70, mortality: 0.20),
        HLegacy(from: 29, to: 35, tMin: 21, tMax: 24, hMin: 50, hMax: 70, mortality: 0.20),
        HLegacy(from: 36, to: 60, tMin: 19, tMax: 22, hMin: 50, hMax: 70, mortality: 0.20)
    ]

    static func forDay(_ day: Int) -> HLegacy {
        ranges.first(where: { day >= $0.from && day <= $0.to }) ?? ranges[ranges.count - 1]
    }
}

// MARK: - Chart inputs

struct HNorm {
    var target: Double?
    var lo: Double?
    var hi: Double?
}

struct HTip {
    var title: String
    var line1: String
    var line2: String?
    /// 0 normal, 1 warning, 2 problem
    var level: Int
}

/// One day of an indicator with its norm. Water and feed norms are already scaled to the live birds of that day.
struct HPoint {
    var day: Int
    var value: Double
    var target: Double?
    var lo: Double?
    var hi: Double?
    var perBird: Double? = nil

    var hasBand: Bool { lo != nil || hi != nil }

    func level() -> Int {
        if !hasBand { return 0 }
        let below = lo != nil && value < lo!
        let above = hi != nil && value > hi!
        if !below && !above { return 0 }
        var ref: Double? = target
        if ref == nil { ref = above ? hi : lo }
        guard let r = ref else { return 1 }
        let width: Double
        if let l = lo, let h = hi { width = abs(h - l) } else { width = abs(r) * 0.25 }
        let limit = width > 0 ? width : abs(r) * 0.25
        return abs(value - r) > limit ? 2 : 1
    }
}

struct HDeviation {
    var days: Int
    var total: Int
    var minPct: Double
    var maxPct: Double
}

enum HC {
    static let teal = Color(hex: 0x0F7B6C)
    static let orange = Color(hex: 0xE67E22)
    static let ok = Color(hex: 0x16A34A)
    static let warn = Color(hex: 0xE6A100)
    static let bad = Color(hex: 0xD32F2F)
    static let band = Color(hex: 0xCFEFE6)
    static let axis = Color(hex: 0x8A9A96)
    static let grid = Color(hex: 0xEDF2F0)
    static let axisLine = Color(hex: 0xDCE5E2)
    static let gray = Color(hex: 0x9CA3AF)
    static let dead = Color(hex: 0x0F9D8C)
    static let culled = Color(hex: 0x9ED8CF)
    static let deadOver = Color(hex: 0xD32F2F)
    static let culledOver = Color(hex: 0xEF9A9A)

    static func level(_ l: Int) -> Color {
        switch l {
        case 2: return bad
        case 1: return warn
        default: return ok
        }
    }
}

// MARK: - Chart payloads

struct HTile { let label: String; let value: String }
/// kind: 0 dot, 1 square, 2 dash
struct HLegendItem: Identifiable { let id = UUID(); let color: Color; let text: String; let kind: Int }
struct HPill { let text: String; let level: Int }

struct HHeader {
    var title: String = ""
    var big: String? = nil
    var bigSize: CGFloat = 26
    var sub: String = ""
    var pill: HPill? = nil
    var tiles: [HTile] = []
    var legend: [HLegendItem] = []
}

struct HBandPt: Identifiable {
    var id: Int { p.day }
    let p: HPoint
    let tip: HTip
}

struct HBandData {
    var pts: [HBandPt]
    var fillBand: Bool
    var hasTarget: Bool
    var yMin: Double
    var yMax: Double
    var xMin: Double
    var xMax: Double
}

struct HMortBar: Identifiable {
    var id: Int { day }
    let day: Int
    let dead: Int
    let culled: Int
    let over: Bool
    let limitCount: Double
    let tip: HTip
}

struct HMortData {
    var bars: [HMortBar]
    var yMax: Double
    var xMin: Double
    var xMax: Double
}

struct HSoldBar: Identifiable {
    var id: Int { day }
    let day: Int
    let count: Int
    let tip: HTip
}

struct HSoldData {
    var bars: [HSoldBar]
    var yMax: Double
    var xMin: Double
    var xMax: Double
}

struct HCmpPoint: Identifiable {
    var id: Int { day }
    let day: Int
    let value: Double
    let norm: Double?
    let tip: HTip
}

struct HCmpSeries: Identifiable {
    let id: Int
    /// 0 = left axis, 1 = right axis
    let slot: Int
    let name: String
    let color: Color
    let points: [HCmpPoint]
    let lo: Double
    let hi: Double

    /// Series values are drawn on a common 0...1 scale; each axis shows its own numbers.
    func scaled(_ v: Double) -> Double { hi > lo ? (v - lo) / (hi - lo) : 0.5 }
    func real(_ t: Double) -> Double { lo + t * (hi - lo) }
}

struct HCmpData {
    var series: [HCmpSeries]
    var xMin: Double
    var xMax: Double
}

enum HChartBody {
    case empty(String)
    case band(HBandData)
    case mortality(HMortData)
    case sold(HSoldData)
    case compare(HCmpData)
}

struct HChart {
    var header = HHeader()
    var body: HChartBody = .empty("")
    var hasData: Bool {
        if case .empty = body { return false }
        return true
    }
}

// MARK: - Inputs shared by the chart, the table and the alerts

final class HIn {
    let logs: [DLEntry]
    let allLogs: [DLEntry]
    let sales: [SellRecord]
    let initialBirds: Int
    let deliveryStart: Int
    let profile: NormProfile?

    private var cache: [Int: Int] = [:]
    private var lost: [Int: Int] = [:]
    private var soldPerDay: [Int: Int] = [:]

    init(logs: [DLEntry], allLogs: [DLEntry], sales: [SellRecord], initialBirds: Int, delivery: String, profile: NormProfile?) {
        self.logs = logs
        self.allLogs = allLogs
        self.sales = sales
        self.initialBirds = initialBirds
        self.deliveryStart = ProdCalc.parseMillis(delivery)
        self.profile = profile
        for l in allLogs { lost[dayOf(l.dateDayMillis), default: 0] += l.deadBirds + l.culledBirds }
        for s in sales { soldPerDay[dayOf(s.dateMillis), default: 0] += s.soldCount }
    }

    /// Growing day of a date (Android: calculateGrowingDay).
    func dayOf(_ millis: Int) -> Int {
        if let c = cache[millis] { return c }
        let v: Int
        if deliveryStart == 0 || millis == 0 {
            v = 0
        } else {
            v = max(0, FO.daysBetween(FO.dayStart(deliveryStart), FO.dayStart(millis)))
        }
        cache[millis] = v
        return v
    }

    func liveOn(_ day: Int) -> Int {
        var l = 0
        for (d, n) in lost where d <= day { l += n }
        var s = 0
        for (d, n) in soldPerDay where d <= day { s += n }
        return max(0, initialBirds - l - s)
    }

    /// Same norm profile as the website and the PDF; the old local ranges only when there is no profile.
    func norm(_ metric: String, _ day: Int) -> HNorm? {
        if let dn = NormEngine.interpolate(profile, metric: metric, day: day),
           dn.targetValue != nil || dn.warningMin != nil || dn.warningMax != nil {
            return HNorm(target: dn.targetValue, lo: dn.warningMin, hi: dn.warningMax)
        }
        let l = HLegacy.forDay(day)
        switch metric {
        case "temperature": return HNorm(target: (l.tMin + l.tMax) / 2, lo: l.tMin, hi: l.tMax)
        case "humidity": return HNorm(target: (l.hMin + l.hMax) / 2, lo: l.hMin, hi: l.hMax)
        case "co2": return HNorm(target: nil, lo: 0, hi: 3000)
        default: return nil
        }
    }

    func mortalityLimit(_ day: Int) -> Double { HLegacy.forDay(day).mortality }

    func byDay() -> [(day: Int, rows: [DLEntry])] {
        var map: [Int: [DLEntry]] = [:]
        for l in logs { map[dayOf(l.dateDayMillis), default: []].append(l) }
        return map.keys.sorted().map { (day: $0, rows: map[$0] ?? []) }
    }
}

// MARK: - Chart builder (Android: HistoryChartRenderer)

struct HChartBuilder {
    let i: HIn

    // MARK: series

    private func avgPositive(_ rows: [DLEntry], _ f: (DLEntry) -> Double) -> Double? {
        let vals = rows.map(f).filter { $0 > 0 }
        if vals.isEmpty { return nil }
        return vals.reduce(0, +) / Double(vals.count)
    }

    private func point(_ day: Int, _ value: Double, _ n: HNorm?, absTol: Double?, scale: Double = 1, perBird: Double? = nil) -> HPoint {
        let t = n?.target.map { $0 * scale }
        var lo = n?.lo.map { $0 * scale }
        var hi = n?.hi.map { $0 * scale }
        if let t {
            let tol = absTol ?? (abs(t) * 0.10)
            if lo == nil { lo = t - tol }
            if hi == nil { hi = t + tol }
        }
        return HPoint(day: day, value: value, target: t, lo: lo, hi: hi, perBird: perBird)
    }

    /// Daily values of one indicator that has a norm (everything except losses and sales).
    func series(_ m: HMetric) -> [HPoint] {
        var out: [HPoint] = []
        for (day, rows) in i.byDay() {
            switch m {
            case .temp:
                if let v = avgPositive(rows, { $0.houseTempC }) {
                    out.append(point(day, v, i.norm("temperature", day), absTol: 1.5))
                }
            case .humidity:
                if let v = avgPositive(rows, { $0.humidityPct }) {
                    out.append(point(day, v, i.norm("humidity", day), absTol: 10))
                }
            case .co2:
                if let v = avgPositive(rows, { $0.co2Ppm }) {
                    let n = i.norm("co2", day)
                    let hi: Double? = n?.hi ?? n?.target.map { $0 * 1.25 }
                    out.append(HPoint(day: day, value: v, target: n?.target, lo: hi != nil ? 0 : nil, hi: hi))
                }
            case .weight:
                if let v = avgPositive(rows, { $0.weightG }) {
                    out.append(point(day, v, i.norm("weight", day), absTol: nil))
                }
            case .water:
                let total = rows.reduce(0.0) { $0 + $1.waterL }
                if total > 0 {
                    let live = i.liveOn(day)
                    out.append(point(day, total, i.norm("water", day), absTol: nil, scale: Double(live) / 1000,
                                     perBird: live > 0 ? total * 1000 / Double(live) : nil))
                }
            case .feed:
                let total = rows.reduce(0.0) { $0 + $1.feedKg }
                if total > 0 {
                    let live = i.liveOn(day)
                    out.append(point(day, total, i.norm("feed", day), absTol: nil, scale: Double(live) / 1000,
                                     perBird: live > 0 ? total * 1000 / Double(live) : nil))
                }
            default:
                break
            }
        }
        return out
    }

    /// How many days are outside the norm and by how many percent (nil when none).
    func deviation(_ m: HMetric) -> HDeviation? {
        let pts = series(m).filter { $0.hasBand }
        if pts.isEmpty { return nil }
        let out = pts.filter { $0.level() != 0 && ($0.target ?? 0) > 0 }
        if out.isEmpty { return nil }
        let pcts = out.map { p -> Double in
            let t = p.target ?? p.value
            return (p.value - t) / t * 100
        }
        return HDeviation(days: out.count, total: pts.count, minPct: pcts.min() ?? 0, maxPct: pcts.max() ?? 0)
    }

    private func dayLossPercent() -> [(day: Int, pct: Double, loss: Int)] {
        if i.initialBirds <= 0 { return [] }
        return i.byDay().map { entry in
            let loss = entry.rows.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
            return (day: entry.day, pct: Double(loss) * 100 / Double(i.initialBirds), loss: loss)
        }
    }

    private func soldByDay() -> [(day: Int, count: Int)] {
        var map: [Int: Int] = [:]
        for s in i.sales { map[i.dayOf(s.dateMillis), default: 0] += s.soldCount }
        return map.keys.sorted().map { (day: $0, count: map[$0] ?? 0) }
    }

    // MARK: texts

    /// Temperature and humidity deviations are in their own units, the rest in percent of the target.
    private func devText(_ m: HMetric, _ p: HPoint) -> String? {
        guard let t = p.target else { return nil }
        let loc = Locale(identifier: AL.code)
        switch m {
        case .temp, .humidity:
            return String(format: "%+.1f", locale: loc, p.value - t) + " " + m.unit
        default:
            if t == 0 { return nil }
            return String(format: "%+.0f", locale: loc, (p.value - t) / t * 100) + " %"
        }
    }

    private func tipFor(_ m: HMetric, _ p: HPoint) -> HTip {
        let fact = HF.f("hist_tip_fact", HF.withUnit(p.value, m))
        var line1 = fact
        if let t = p.target { line1 = fact + " \u{00B7} " + HF.f("hist_tip_target", HF.num(t)) }
        var line2: String? = nil
        if p.hasBand, let dev = devText(m, p) { line2 = HF.f("hist_tip_dev", dev) }
        return HTip(title: HF.f("marker_day_format", p.day), line1: line1, line2: line2, level: p.level())
    }

    private func empty(_ m: HMetric?) -> HChart {
        var c = HChart()
        if let m {
            c.body = .empty(HF.f("hist_no_data_metric", m.label))
        } else {
            c.body = .empty(AL.t("hist_no_data"))
        }
        return c
    }

    // MARK: entry point

    func build(_ metrics: [HMetric]) -> HChart {
        if metrics.isEmpty { return empty(nil) }
        if metrics.count >= 2 { return compare(metrics[0], metrics[1]) }
        switch metrics[0] {
        case .mortality: return mortality()
        case .sold: return soldChart()
        default: return band(metrics[0])
        }
    }

    // MARK: single indicator

    private func band(_ m: HMetric) -> HChart {
        let pts = series(m)
        if pts.isEmpty { return empty(m) }

        let hiCount = pts.filter { $0.hi != nil }.count
        let loCount = pts.filter { $0.lo != nil }.count
        let fillBand = hiCount >= 2 && hiCount == loCount
        let tgtCount = pts.filter { $0.target != nil }.count

        var lo = Double.greatestFiniteMagnitude
        var hi = -Double.greatestFiniteMagnitude
        for p in pts {
            lo = min(lo, min(p.value, min(p.lo ?? p.value, p.target ?? p.value)))
            hi = max(hi, max(p.value, max(p.hi ?? p.value, p.target ?? p.value)))
        }
        let span = hi - lo
        let pad = span > 0 ? span * 0.15 : max(abs(hi) * 0.1, 1)
        var yMin = lo - pad
        if m != .temp && yMin < 0 { yMin = 0 }

        let last = pts[pts.count - 1]
        let dev = devText(m, last)

        var h = HHeader()
        h.title = m.label
        h.big = HF.withUnit(last.value, m)
        if let t = last.target {
            h.sub = HF.f("hist_sub_day_norm", last.day, HF.num(t))
        } else {
            h.sub = HF.f("hist_sub_day", last.day)
        }
        if last.hasBand && last.target != nil {
            h.pill = HPill(text: last.level() == 0 ? AL.t("hist_pill_ok") : (dev ?? ""), level: last.level())
        }

        let banded = pts.filter { $0.hasBand }
        let inNorm = banded.filter { $0.level() == 0 }.count
        h.tiles.append(HTile(label: AL.t("hist_tile_in_norm"),
                             value: banded.isEmpty ? "\u{2014}" : HF.f("hist_of", inNorm, banded.count)))
        switch m {
        case .water, .feed:
            let per = pts.compactMap { $0.perBird }
            let unit = AL.t(m == .water ? "unit_ml" : "unit_g")
            h.tiles.append(HTile(label: AL.t("hist_tile_per_bird"),
                                 value: per.isEmpty ? "\u{2014}" : HF.num(per.reduce(0, +) / Double(per.count)) + " " + unit))
        case .weight:
            let first = pts[0]
            let days = last.day - first.day
            h.tiles.append(HTile(label: AL.t("hist_tile_gain"),
                                 value: days > 0 ? HF.num((last.value - first.value) / Double(days)) + " " + AL.t("unit_g") : "\u{2014}"))
        default:
            let avg = pts.reduce(0.0) { $0 + $1.value } / Double(pts.count)
            h.tiles.append(HTile(label: AL.t("hist_tile_avg"), value: HF.withUnit(avg, m)))
        }
        if m == .water {
            let tw = i.logs.reduce(0.0) { $0 + $1.waterL }
            let tf = i.logs.reduce(0.0) { $0 + $1.feedKg }
            h.tiles.append(HTile(label: AL.t("hist_tile_wf"),
                                 value: (tw > 0 && tf > 0) ? String(format: "%.2f", locale: Locale(identifier: AL.code), tw / tf) : "\u{2014}"))
        } else {
            let top = pts.max(by: { $0.value < $1.value }) ?? last
            h.tiles.append(HTile(label: AL.t("hist_tile_max"), value: HF.num(top.value) + " \u{00B7} " + String(top.day)))
        }

        h.legend.append(HLegendItem(color: HC.ok, text: AL.t("hist_leg_ok"), kind: 0))
        h.legend.append(HLegendItem(color: HC.warn, text: AL.t("hist_leg_warn"), kind: 0))
        h.legend.append(HLegendItem(color: HC.bad, text: AL.t("hist_leg_bad"), kind: 0))
        if fillBand { h.legend.append(HLegendItem(color: HC.band, text: AL.t("hist_leg_band"), kind: 1)) }
        if tgtCount >= 2 { h.legend.append(HLegendItem(color: HC.ok, text: AL.t("hist_leg_target"), kind: 2)) }

        let data = HBandData(
            pts: pts.map { HBandPt(p: $0, tip: tipFor(m, $0)) },
            fillBand: fillBand,
            hasTarget: tgtCount >= 2,
            yMin: yMin,
            yMax: hi + pad,
            xMin: Double(pts[0].day) - 0.5,
            xMax: Double(last.day) + 0.5
        )
        var c = HChart()
        c.header = h
        c.body = .band(data)
        return c
    }

    // MARK: losses

    /// Losses per day in birds: dead and culled stacked; the header shows the total and its share of the placed birds.
    private func mortality() -> HChart {
        let days = i.byDay()
        if days.isEmpty || i.initialBirds <= 0 { return empty(.mortality) }

        var bars: [HMortBar] = []
        var overDays = 0
        var peakDay = days[0].day
        var peakCount = -1
        var worstOver = -1
        var worstOverCount = -1
        var totalDead = 0
        var totalCulled = 0
        var topLoss = 0
        var topLimit = 0.0

        for entry in days {
            let day = entry.day
            let dead = entry.rows.reduce(0) { $0 + $1.deadBirds }
            let culled = entry.rows.reduce(0) { $0 + $1.culledBirds }
            let lossCount = dead + culled
            let pct = Double(lossCount) * 100 / Double(i.initialBirds)
            let limitPct = i.mortalityLimit(day)
            let limitCount = limitPct * Double(i.initialBirds) / 100
            let over = pct > limitPct
            totalDead += dead
            totalCulled += culled
            topLoss = max(topLoss, lossCount)
            topLimit = max(topLimit, limitCount)
            if lossCount > peakCount {
                peakCount = lossCount
                peakDay = day
            }
            if over {
                overDays += 1
                if lossCount > worstOverCount {
                    worstOverCount = lossCount
                    worstOver = day
                }
            }
            let tip = HTip(
                title: HF.f("marker_day_format", day),
                line1: HF.f("hist_tip_dead_culled", dead, culled),
                line2: HF.f("hist_tip_total_limit", lossCount, HF.num(pct), HF.num(limitPct)),
                level: over ? 2 : 0
            )
            bars.append(HMortBar(day: day, dead: dead, culled: culled, over: over, limitCount: limitCount, tip: tip))
        }

        let top = max(Double(topLoss), topLimit)
        let yMax = max(top * 1.25, 1)

        let totalLoss = totalDead + totalCulled
        let totalPct = Double(totalLoss) * 100 / Double(i.initialBirds)
        var h = HHeader()
        h.title = AL.t("series_mortality")
        h.big = HF.f("hist_mort_big", totalLoss, HF.num(totalPct))
        h.bigSize = 22
        h.sub = HF.f("hist_mort_days", days.count)
        if overDays > 0 {
            h.pill = HPill(text: HF.f("hist_pill_over_limit", worstOver), level: 2)
        } else {
            h.pill = HPill(text: AL.t("hist_pill_within_limit"), level: 0)
        }
        h.tiles = [
            HTile(label: AL.t("hist_tile_peak"), value: String(peakDay) + " \u{00B7} " + String(peakCount)),
            HTile(label: AL.t("hist_tile_over_limit"), value: HF.f("hist_of", overDays, days.count)),
            HTile(label: AL.t("hist_tile_split"), value: String(totalDead) + " / " + String(totalCulled))
        ]
        h.legend = [
            HLegendItem(color: HC.dead, text: AL.t("hist_leg_dead"), kind: 1),
            HLegendItem(color: HC.culled, text: AL.t("hist_leg_culled"), kind: 1),
            HLegendItem(color: HC.warn, text: AL.t("hist_leg_limit"), kind: 2),
            HLegendItem(color: HC.bad, text: AL.t("hist_leg_over"), kind: 1)
        ]

        var c = HChart()
        c.header = h
        c.body = .mortality(HMortData(bars: bars, yMax: yMax,
                                      xMin: Double(days[0].day) - 0.5, xMax: Double(days[days.count - 1].day) + 0.5))
        return c
    }

    private func soldChart() -> HChart {
        let sold = soldByDay()
        if sold.isEmpty { return empty(.sold) }
        let bars = sold.map { s in
            HSoldBar(day: s.day, count: s.count, tip: HTip(
                title: HF.f("marker_day_format", s.day),
                line1: HF.f("hist_tip_fact", HF.withUnit(Double(s.count), .sold)),
                line2: nil, level: 0))
        }
        let total = sold.reduce(0) { $0 + $1.count }
        let maxCount = sold.map { $0.count }.max() ?? 0
        var h = HHeader()
        h.title = AL.t("series_sold")
        h.big = HF.withUnit(Double(total), .sold)
        h.sub = HF.f("hist_sold_sub", sold.count)
        h.tiles = [
            HTile(label: AL.t("hist_tile_total"), value: HF.withUnit(Double(total), .sold)),
            HTile(label: AL.t("hist_tile_sale_days"), value: String(sold.count))
        ]
        h.legend = [HLegendItem(color: HC.ok, text: AL.t("series_sold"), kind: 1)]
        var c = HChart()
        c.header = h
        c.body = .sold(HSoldData(bars: bars, yMax: maxCount > 0 ? Double(maxCount) * 1.25 : 1,
                                 xMin: Double(sold[0].day) - 0.5, xMax: Double(sold[sold.count - 1].day) + 0.5))
        return c
    }

    // MARK: compare two indicators

    private struct Plain {
        let day: Int
        let value: Double
        let target: Double?
        let tip: HTip
    }

    private func plain(_ m: HMetric) -> [Plain] {
        switch m {
        case .mortality:
            return dayLossPercent().map { entry in
                let limit = i.mortalityLimit(entry.day)
                return Plain(day: entry.day, value: entry.pct, target: limit, tip: HTip(
                    title: HF.f("marker_day_format", entry.day),
                    line1: HF.f("hist_tip_fact", HF.withUnit(entry.pct, m)),
                    line2: HF.f("hist_tip_limit", HF.num(limit) + " %"),
                    level: entry.pct > limit ? 2 : 0))
            }
        case .sold:
            return soldByDay().map { s in
                Plain(day: s.day, value: Double(s.count), target: nil, tip: HTip(
                    title: HF.f("marker_day_format", s.day),
                    line1: HF.f("hist_tip_fact", HF.withUnit(Double(s.count), m)),
                    line2: nil, level: 0))
            }
        default:
            return series(m).map { Plain(day: $0.day, value: $0.value, target: $0.target, tip: tipFor(m, $0)) }
        }
    }

    private func compare(_ a: HMetric, _ b: HMetric) -> HChart {
        let pa = plain(a)
        let pb = plain(b)
        if pa.isEmpty && pb.isEmpty { return empty(nil) }

        var list: [HCmpSeries] = []
        var minDay = Int.max
        var maxDay = Int.min
        for (idx, pair) in [(a, pa), (b, pb)].enumerated() {
            let metric = pair.0
            let pts = pair.1
            if pts.isEmpty { continue }
            minDay = min(minDay, pts[0].day)
            maxDay = max(maxDay, pts[pts.count - 1].day)
            var lo = Double.greatestFiniteMagnitude
            var hi = -Double.greatestFiniteMagnitude
            for p in pts {
                lo = min(lo, min(p.value, p.target ?? p.value))
                hi = max(hi, max(p.value, p.target ?? p.value))
            }
            let span = hi - lo
            let pad = span > 0 ? span * 0.1 : max(abs(hi) * 0.1, 1)
            lo -= pad
            hi += pad
            list.append(HCmpSeries(
                id: idx, slot: idx, name: metric.label,
                color: idx == 0 ? HC.teal : HC.orange,
                points: pts.map { HCmpPoint(day: $0.day, value: $0.value, norm: $0.target, tip: $0.tip) },
                lo: lo, hi: hi))
        }

        var h = HHeader()
        h.title = a.label + " \u{00B7} " + b.label
        h.big = nil
        h.sub = HF.f("hist_compare_sub", a.label, b.label)
        h.legend = [
            HLegendItem(color: HC.teal, text: a.label, kind: 2),
            HLegendItem(color: HC.orange, text: b.label, kind: 2),
            HLegendItem(color: HC.gray, text: AL.t("hist_leg_target"), kind: 2)
        ]
        var c = HChart()
        c.header = h
        c.body = .compare(HCmpData(series: list, xMin: Double(minDay) - 0.5, xMax: Double(maxDay) + 0.5))
        return c
    }
}

// MARK: - Table (Android: buildStyledTable)

struct HCell {
    var text: String
    var fg: Color
    var bg: Color
    var bold: Bool
}

struct HRow: Identifiable {
    let id: Int
    let cells: [HCell]
}

struct HTableData {
    var columns: [HCol] = []
    var titles: [String] = []
    var rows: [HRow] = []
    var footer: [String]? = nil
}

enum HHi { case flat, up, down }

enum HTable {
    private static let rowMorning = Color(hex: 0xF7FCFC)
    private static let rowEvening = Color(hex: 0xEEF5F5)

    private static func intChange(_ prev: Int?, _ cur: Int) -> HHi {
        guard let prev, prev != 0 else { return .flat }
        let ratio = Double(cur) / Double(prev)
        if ratio >= 1.5 { return .up }
        if ratio <= 0.5 { return .down }
        return .flat
    }

    private static func dblChange(_ prev: Double?, _ cur: Double) -> HHi {
        guard let prev, prev != 0, cur > 0 else { return .flat }
        let ratio = cur / prev
        if ratio >= 1.5 { return .up }
        if ratio <= 0.5 { return .down }
        return .flat
    }

    private static func avgOrDash(_ values: [Double]) -> String {
        let positive = values.filter { $0 > 0 }
        if positive.isEmpty { return "\u{2014}" }
        return HF.smart(positive.reduce(0, +) / Double(positive.count))
    }

    static func build(i: HIn, hasDelivery: Bool, initialChicks: Int, columns: [HCol], dateTo: Int?) -> HTableData {
        var out = HTableData()
        out.columns = columns
        out.titles = columns.map { HF.title($0) }

        var cumDead = 0
        var cumCulled = 0
        var prevCumSold = 0
        var lastCumSold = 0
        var lastDay = 0
        var prevDead: Int? = nil
        var prevWater: Double? = nil
        var prevFeed: Double? = nil
        var prevTemp: Double? = nil
        let logs = i.logs

        for (index, log) in logs.enumerated() {
            cumDead += log.deadBirds
            cumCulled += log.culledBirds
            let day = hasDelivery ? i.dayOf(log.dateDayMillis) : 0
            lastDay = day

            let limit = HF.endOfDay(log.dateDayMillis)
            let cumSold = i.sales.filter { $0.dateMillis <= limit }.reduce(0) { $0 + $1.soldCount }
            // Birds sold since the previous row (so the rows add up to the total).
            let soldInRow = max(0, cumSold - prevCumSold)
            prevCumSold = cumSold
            lastCumSold = cumSold

            let chicksLeft = initialChicks > 0 ? max(0, initialChicks - cumDead - cumCulled - cumSold) : 0
            let mortality = initialChicks > 0 ? Double(cumDead + cumCulled) * 100 / Double(initialChicks) : 0

            let diagnosisText: String
            if !log.diagnosis.isEmpty && !log.cullingReason.isEmpty {
                diagnosisText = HF.f("diagnosis_culling_format", log.diagnosis, log.cullingReason)
            } else if !log.diagnosis.isEmpty {
                diagnosisText = log.diagnosis
            } else if !log.cullingReason.isEmpty {
                diagnosisText = log.cullingReason
            } else {
                diagnosisText = AL.t("dash_value")
            }

            let medicineName = (log.actualMedicineUsed > 0 && !log.medicineName.isEmpty) ? log.medicineName : "-"
            var medicineUsed = "-"
            if log.actualMedicineUsed > 0 {
                medicineUsed = (HF.smart(log.actualMedicineUsed) + " " + log.medicineUnit).trimmingCharacters(in: .whitespaces)
            }
            let morning = log.timeOfDay == "morning"
            let meText = AL.t(morning ? "shift_m_short" : "shift_e_short")

            var cells: [HCell] = []
            for column in columns {
                var value: String
                switch column {
                case .date: value = ProdCalc.dmy(log.dateDayMillis)
                case .day: value = hasDelivery ? String(day) : "-"
                case .me: value = meText
                case .chicks: value = String(chicksLeft)
                case .dead: value = String(log.deadBirds)
                case .culled: value = String(log.culledBirds)
                case .sold: value = soldInRow > 0 ? String(soldInRow) : "\u{2014}"
                case .diagnosis: value = diagnosisText
                case .mortality: value = HF.us("%.2f%%", mortality)
                case .water: value = HF.smart(log.waterL)
                case .feed: value = HF.smart(log.feedKg)
                case .avgTemp: value = log.houseTempC > 0 ? HF.smart(log.houseTempC) : "\u{2014}"
                case .avgHumidity: value = log.humidityPct > 0 ? HF.smart(log.humidityPct) : "\u{2014}"
                case .avgCo2: value = log.co2Ppm > 0 ? HF.smart(log.co2Ppm) : "\u{2014}"
                case .medicineName: value = medicineName
                case .medicineUsed: value = medicineUsed
                }

                var hi = HHi.flat
                switch column {
                case .dead: hi = intChange(prevDead, log.deadBirds)
                case .water: hi = dblChange(prevWater, log.waterL)
                case .feed: hi = dblChange(prevFeed, log.feedKg)
                case .avgTemp: hi = dblChange(prevTemp, log.houseTempC)
                default: break
                }

                var cell: HCell
                switch hi {
                case .up: cell = HCell(text: value, fg: Color(hex: 0xA56A00), bg: Color(hex: 0xFFF7E8), bold: false)
                case .down: cell = HCell(text: value, fg: Color(hex: 0x4F6B7A), bg: Color(hex: 0xF3F7FA), bold: false)
                case .flat: cell = HCell(text: value, fg: Color(hex: 0x3B3B3B), bg: morning ? rowMorning : rowEvening, bold: false)
                }

                if column == .sold && soldInRow > 0 {
                    cell.fg = Color(hex: 0x16A34A)
                    cell.bold = true
                }
                applyNorm(&cell, column, log, day, i.profile)
                cells.append(cell)
            }
            out.rows.append(HRow(id: index, cells: cells))

            prevDead = log.deadBirds
            prevWater = log.waterL
            prevFeed = log.feedKg
            prevTemp = log.houseTempC
        }

        if logs.isEmpty { return out }

        // Totals row, pinned below the scrolling rows.
        let soldTotal = dateTo == nil ? i.sales.reduce(0) { $0 + $1.soldCount } : lastCumSold
        let birdsNow = initialChicks > 0 ? max(0, initialChicks - cumDead - cumCulled - soldTotal) : 0
        let mortalityTotal = initialChicks > 0 ? Double(cumDead + cumCulled) * 100 / Double(initialChicks) : 0

        var footer: [String] = []
        for column in columns {
            switch column {
            case .date: footer.append(AL.t("history_total_label"))
            case .day: footer.append(hasDelivery ? String(lastDay) : "-")
            case .me: footer.append("")
            case .chicks: footer.append(initialChicks > 0 ? String(birdsNow) : "\u{2014}")
            case .dead: footer.append(String(cumDead))
            case .culled: footer.append(String(cumCulled))
            case .sold: footer.append(String(soldTotal))
            case .mortality: footer.append(HF.us("%.2f%%", mortalityTotal))
            case .water: footer.append(HF.smart(logs.reduce(0.0) { $0 + $1.waterL }))
            case .feed: footer.append(HF.smart(logs.reduce(0.0) { $0 + $1.feedKg }))
            case .avgTemp: footer.append(avgOrDash(logs.map { $0.houseTempC }))
            case .avgHumidity: footer.append(avgOrDash(logs.map { $0.humidityPct }))
            case .avgCo2: footer.append(avgOrDash(logs.map { $0.co2Ppm }))
            case .diagnosis, .medicineName, .medicineUsed: footer.append("")
            }
        }
        out.footer = footer
        return out
    }

    /// Temperature, humidity and CO2 cells are coloured by the cross norm profile.
    private static func applyNorm(_ cell: inout HCell, _ column: HCol, _ log: DLEntry, _ day: Int, _ profile: NormProfile?) {
        let metric: String
        let value: Double
        switch column {
        case .avgTemp: metric = "temperature"; value = log.houseTempC
        case .avgHumidity: metric = "humidity"; value = log.humidityPct
        case .avgCo2: metric = "co2"; value = log.co2Ppm
        default: return
        }
        if value <= 0 { return }
        guard let profile, let norm = NormEngine.interpolate(profile, metric: metric, day: day) else { return }
        let status = NormEngine.classify(value, norm)
        switch status {
        case .critical: cell.fg = Color(hex: 0xDC2626)
        case .warning: cell.fg = Color(hex: 0xD97706)
        default: return
        }
        cell.bold = true
        let above = (norm.criticalMax != nil && value > norm.criticalMax!) || (norm.warningMax != nil && value > norm.warningMax!)
        let below = (norm.criticalMin != nil && value < norm.criticalMin!) || (norm.warningMin != nil && value < norm.warningMin!)
        if above { cell.text += " \u{25B2}" } else if below { cell.text += " \u{25BC}" }
    }

    /// Column widths in dp: at least the base width and the longest title word; stretched to fill the screen
    /// when the chosen columns are narrower than it.
    static func widths(_ data: HTableData, available: CGFloat) -> [CGFloat] {
        let font = UIFont.boldSystemFont(ofSize: 10.5)
        var raw: [CGFloat] = []
        for (index, column) in data.columns.enumerated() {
            let title = index < data.titles.count ? data.titles[index] : ""
            var widest: CGFloat = 0
            for word in title.split(separator: " ") {
                let w = (String(word) as NSString).size(withAttributes: [.font: font]).width
                widest = max(widest, ceil(w))
            }
            raw.append(max(column.baseWidth, widest + 10))
        }
        let total = raw.reduce(0, +)
        let scale: CGFloat = (total > 0 && total < available) ? available / total : 1
        return raw.map { floor($0 * scale) }
    }
}

// MARK: - Alerts (Android: buildAlerts)

enum HAlertLevel { case info, warning, danger }

struct HAlert: Identifiable {
    let id = UUID()
    let level: HAlertLevel
    let message: String
}

enum HAlerts {
    static func build(i: HIn, builder: HChartBuilder, hasFlock: Bool, checked: Set<HMetric>) -> [HAlert] {
        if !hasFlock { return [] }
        var alerts: [HAlert] = []
        let initial = i.initialBirds
        let days = i.byDay()

        for (day, rows) in days {
            let legacy = HLegacy.forDay(day)
            var tMin = legacy.tMin, tMax = legacy.tMax, hMin = legacy.hMin, hMax = legacy.hMax
            if let p = i.profile {
                let t = NormEngine.interpolate(p, metric: "temperature", day: day)
                let h = NormEngine.interpolate(p, metric: "humidity", day: day)
                tMin = t?.warningMin ?? tMin
                tMax = t?.warningMax ?? tMax
                hMin = h?.warningMin ?? hMin
                hMax = h?.warningMax ?? hMax
            }
            let mortalityMax = legacy.mortality

            if checked.contains(.mortality) {
                let loss = rows.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
                let pct = initial > 0 ? Double(loss) * 100 / Double(initial) : 0
                if pct > mortalityMax {
                    alerts.append(HAlert(
                        level: pct > mortalityMax * 1.5 ? .danger : .warning,
                        message: HF.f("alert_day_mortality", day, HF.us("%.2f", pct), HF.us("%.2f", mortalityMax))))
                }
            }

            if checked.contains(.temp) {
                let vals = rows.map { $0.houseTempC }.filter { $0 > 0 }
                if !vals.isEmpty {
                    let avg = vals.reduce(0, +) / Double(vals.count)
                    if avg < tMin || avg > tMax {
                        alerts.append(HAlert(level: .warning, message: HF.f("alert_day_temp", day, HF.us("%.1f", avg), HF.smart(tMin), HF.smart(tMax))))
                    }
                }
            }

            if checked.contains(.humidity) {
                let vals = rows.map { $0.humidityPct }.filter { $0 > 0 }
                if !vals.isEmpty {
                    let avg = vals.reduce(0, +) / Double(vals.count)
                    if avg < hMin || avg > hMax {
                        alerts.append(HAlert(level: .warning, message: HF.f("alert_day_humidity", day, HF.us("%.1f", avg), HF.smart(hMin), HF.smart(hMax))))
                    }
                }
            }

            if checked.contains(.co2) {
                let vals = rows.map { $0.co2Ppm }.filter { $0 > 0 }
                if !vals.isEmpty {
                    let avg = vals.reduce(0, +) / Double(vals.count)
                    var maxCo2 = 3000.0
                    if let p = i.profile, let w = NormEngine.interpolate(p, metric: "co2", day: day)?.warningMax { maxCo2 = w }
                    if avg > maxCo2 {
                        alerts.append(HAlert(level: .warning, message: HF.f("alert_day_co2", day, HF.us("%.0f", avg))))
                    }
                }
            }

            if checked.contains(.water) {
                if rows.reduce(0.0, { $0 + $1.waterL }) <= 0 {
                    alerts.append(HAlert(level: .info, message: HF.f("alert_day_no_water", day)))
                }
            }

            if checked.contains(.feed) {
                if rows.reduce(0.0, { $0 + $1.feedKg }) <= 0 {
                    alerts.append(HAlert(level: .info, message: HF.f("alert_day_no_feed", day)))
                }
            }

            if checked.contains(.temp) || checked.contains(.humidity) || checked.contains(.co2) {
                let missing = !rows.contains(where: { $0.houseTempC > 0 || $0.humidityPct > 0 || $0.co2Ppm > 0 })
                if missing {
                    alerts.append(HAlert(level: .info, message: HF.f("marker_day_format", day) + ": " + AL.t("alert_missing_climate")))
                }
            }
        }

        // Water, feed and weight: compare with the norm profile (they have no daily limit of their own).
        for m in [HMetric.water, .feed, .weight] {
            if !checked.contains(m) { continue }
            guard let dev = builder.deviation(m) else { continue }
            // Heavier birds than the norm are not a problem.
            if m == .weight && dev.minPct >= 0 { continue }
            let low = HF.us("%+.0f", dev.minPct)
            let high = HF.us("%+.0f", dev.maxPct)
            let range = low == high ? low + " %" : low + "\u{2026}" + high + " %"
            let heavy = dev.days * 2 >= dev.total || max(abs(dev.minPct), abs(dev.maxPct)) >= 25
            alerts.append(HAlert(
                level: heavy ? .danger : .warning,
                message: HF.f("hist_alert_dev", m.label, dev.days, dev.total, range)))
        }

        if checked.contains(.mortality) {
            let recent = Array(days.suffix(3))
            if recent.count == 3 {
                let losses = recent.map { $0.rows.reduce(0) { $0 + $1.deadBirds + $1.culledBirds } }
                if losses[0] < losses[1] && losses[1] < losses[2] {
                    alerts.append(HAlert(level: .danger, message: AL.t("alert_mortality_trend")))
                }
            }
        }
        return alerts
    }
}

// MARK: - Screen model

enum HStatus { case unknown, finished, inProduction }

struct HSummary {
    var title: String
    var dead: String
    var culled: String
    var mortality: String
    var feed: String
    var water: String
    var fcr: String
}

struct HModel {
    var flock: Flock? = nil
    var status: HStatus = .unknown
    var table = HTableData()
    var summary: HSummary? = nil
    var alerts: [HAlert] = []
    var chart = HChart()
}

enum HModelBuilder {
    private static func isFinished(_ status: String) -> Bool {
        let s = status.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.caseInsensitiveCompare("finished") == .orderedSame
            || s.caseInsensitiveCompare(AL.t("status_finished").trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    private static func isInProduction(_ status: String) -> Bool {
        let s = status.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.caseInsensitiveCompare("in_production") == .orderedSame
            || s.caseInsensitiveCompare(AL.t("in_production").trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }

    static func applyFilters(_ logs: [DLEntry], _ f: HFilter) -> [DLEntry] {
        logs.filter { log in
            let okShift: Bool
            switch f.shift {
            case .all: okShift = true
            case .morning: okShift = log.timeOfDay == "morning"
            case .evening: okShift = log.timeOfDay == "evening"
            }
            let okFrom = f.from.map { log.dateDayMillis >= $0 } ?? true
            let okTo = f.to.map { log.dateDayMillis <= $0 } ?? true
            return okShift && okFrom && okTo
        }
        .sorted { a, b in
            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis < b.dateDayMillis }
            let ra = a.timeOfDay == "morning" ? 0 : 1
            let rb = b.timeOfDay == "morning" ? 0 : 1
            return ra < rb
        }
    }

    static func build(bundle: ProdBundle, filter: HFilter, selected: [HMetric]) -> HModel {
        var model = HModel()
        let house = filter.house
        if house.isEmpty { return model }

        // All logs of the flock, or of the whole house when no flock is chosen.
        let allLogs = bundle.logs.filter { sameHouse($0.houseNumber, house) && (filter.flockNo == nil || $0.flockNo == filter.flockNo) }

        var flock: Flock?
        if let n = filter.flockNo {
            flock = bundle.flock(house: house, flockNo: n)
        } else {
            flock = bundle.latestFlocks.filter { sameHouse($0.house, house) }.max(by: { $0.flockNo < $1.flockNo })
        }
        guard let flock else { return model }
        model.flock = flock

        let sales = bundle.sells.filter { sameHouse($0.houseNumber, house) && $0.flockNo == (filter.flockNo ?? flock.flockNo) }
        let profile = NormEngine.effectiveProfile(bundle.profiles, cross: flock.cross)

        if isFinished(flock.status) { model.status = .finished }
        else if isInProduction(flock.status) { model.status = .inProduction }
        else { model.status = .unknown }

        let logs = applyFilters(allLogs, filter)
        let initial = flock.initialBirdCount > 0 ? flock.initialBirdCount : flock.currentBirdCount
        let input = HIn(logs: logs, allLogs: allLogs, sales: sales, initialBirds: initial,
                        delivery: flock.deliveryDate, profile: profile)
        let hasDelivery = !flock.deliveryDate.trimmingCharacters(in: .whitespaces).isEmpty

        model.table = HTable.build(i: input, hasDelivery: hasDelivery, initialChicks: flock.initialBirdCount,
                                   columns: filter.orderedColumns, dateTo: filter.to)

        if model.status == .finished {
            model.summary = summary(flock: flock, logs: logs, sales: sales, input: input, hasDelivery: hasDelivery, initial: initial)
        }

        let builder = HChartBuilder(i: input)
        model.chart = builder.build(selected)
        model.alerts = HAlerts.build(i: input, builder: builder, hasFlock: true, checked: Set(selected))
        return model
    }

    private static func summary(flock: Flock, logs: [DLEntry], sales: [SellRecord], input: HIn, hasDelivery: Bool, initial: Int) -> HSummary {
        let totalDead = logs.reduce(0) { $0 + $1.deadBirds }
        let totalCulled = logs.reduce(0) { $0 + $1.culledBirds }
        let totalFeed = logs.reduce(0.0) { $0 + $1.feedKg }
        let totalWater = logs.reduce(0.0) { $0 + $1.waterL }
        let totalLoss = totalDead + totalCulled
        var totalSold = 0
        if let last = logs.map({ $0.dateDayMillis }).max() {
            let limit = HF.endOfDay(last)
            totalSold = sales.filter { $0.dateMillis <= limit }.reduce(0) { $0 + $1.soldCount }
        }
        let mortality = initial > 0 ? Double(totalLoss) * 100 / Double(initial) : 0
        var maxDay = 0
        if !logs.isEmpty && hasDelivery { maxDay = logs.map { input.dayOf($0.dateDayMillis) }.max() ?? 0 }
        let finalBirds = max(0, initial - totalLoss - totalSold)
        // Same definition as the Productivity screen, the website and Android:
        // FCR = feed / (weight of the birds still alive + weight already sold).
        // flock.avgWeightGram is the weight AT PLACEMENT, not the live weight.
        let latestWeightKg = (logs.filter { $0.weightG > 0 }
            .max(by: { $0.dateDayMillis < $1.dateDayMillis })?.weightG ?? 0) / 1000
        var soldWeightKg = 0.0
        if let last = logs.map({ $0.dateDayMillis }).max() {
            let limit = HF.endOfDay(last)
            soldWeightKg = sales.filter { $0.dateMillis <= limit }.reduce(0.0) { $0 + $1.totalWeightKg }
        }
        let producedKg = Double(finalBirds) * latestWeightKg + soldWeightKg
        // FCR means nothing when feed was logged on only a few days.
        let feedDays = Set(logs.filter { $0.feedKg > 0 }.map { $0.dateDayMillis }).count
        let feedCovered = feedDays * 100 >= (maxDay + 1) * 70
        var fcr = AL.t("fcr_missing")
        if totalFeed > 0 && producedKg > 0 && feedCovered { fcr = HF.f("fcr_value_label", totalFeed / producedKg) }
        return HSummary(
            title: HF.f("summary_day_range", maxDay),
            dead: HF.f("total_dead_value", totalLoss),
            culled: HF.f("total_culled_value", totalCulled),
            mortality: HF.f("mortality_percent_value", mortality),
            feed: HF.f("total_feed_value", totalFeed),
            water: HF.f("total_water_value", totalWater),
            fcr: fcr)
    }
}
