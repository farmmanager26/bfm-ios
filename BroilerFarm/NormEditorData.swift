import Foundation

// MARK: - Norm editor logic (Android: NormProfileEditorDialog + NormProfileRepository.saveEditableProfile)

struct NormTolerance {
    var warningMinPct: Double
    var warningMaxPct: Double
    var criticalMinPct: Double
    var criticalMaxPct: Double
}

struct NormRange {
    var from: Int
    var to: Int
    var min: Double?
    var max: Double?
}

enum NormEd {
    static let metrics = ["weight", "feed", "water", "fcr", "mortality", "temperature", "humidity", "co2"]
    static let rangeMetrics: Set<String> = ["temperature", "humidity", "co2"]

    static func norm(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "co\u{2082}", with: "co2")
    }

    static func isRange(_ metric: String) -> Bool { rangeMetrics.contains(norm(metric)) }

    static func crossKey(_ raw: String) -> String { NormEngine.normalizeCross(raw) }

    static func isCustom(_ p: NormProfile) -> Bool {
        p.editable || p.sourceType.uppercased() == "CUSTOM"
    }

    /// Kotlin round(): half to even.
    static func rnd(_ value: Double, _ factor: Double) -> Double {
        (value * factor).rounded(.toNearestOrEven) / factor
    }

    static func format(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 { return String(Int(value)) }
        var s = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    static func parse(_ raw: String) -> Double? {
        let t = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if t.isEmpty { return nil }
        return Double(t)
    }

    static func title(_ metric: String) -> String {
        switch metric {
        case "temperature": return AL.t("norm_metric_temperature")
        case "humidity": return AL.t("norm_metric_humidity")
        case "co2": return AL.t("norm_metric_co2")
        case "mortality": return AL.t("norm_metric_mortality")
        case "feed": return AL.t("norm_metric_feed")
        case "water": return AL.t("norm_metric_water")
        case "weight": return AL.t("norm_metric_weight")
        case "fcr": return AL.t("norm_metric_fcr")
        default: return metric
        }
    }

    static func icon(_ metric: String) -> String {
        switch metric {
        case "weight": return "\u{2696} "
        case "feed": return "\u{1F33E} "
        case "water": return "\u{1F4A7} "
        case "mortality": return "\u{2620} "
        case "temperature": return "\u{1F321} "
        case "humidity": return "\u{1F4A6} "
        default: return ""
        }
    }

    static func unit(_ metric: String) -> String {
        switch norm(metric) {
        case "temperature": return "\u{00B0}C"
        case "humidity": return "%"
        default: return "ppm"
        }
    }

    static func bounds(_ metric: String) -> (Double, Double) {
        switch norm(metric) {
        case "temperature": return (-20, 60)
        case "humidity": return (0, 100)
        default: return (0, 100000)
        }
    }

    // MARK: tolerance (weight, feed, water, FCR, mortality)

    static func usesUpperOnly(_ metric: String) -> Bool {
        let m = norm(metric)
        return m == "fcr" || m == "mortality"
    }

    static func defaultTolerance(_ metric: String) -> NormTolerance {
        switch norm(metric) {
        case "weight": return NormTolerance(warningMinPct: 5, warningMaxPct: 5, criticalMinPct: 10, criticalMaxPct: 10)
        case "fcr": return NormTolerance(warningMinPct: 0, warningMaxPct: 5, criticalMinPct: 0, criticalMaxPct: 10)
        case "water": return NormTolerance(warningMinPct: 6, warningMaxPct: 6, criticalMinPct: 18, criticalMaxPct: 24)
        case "mortality": return NormTolerance(warningMinPct: 0, warningMaxPct: 20, criticalMinPct: 0, criticalMaxPct: 40)
        default: return NormTolerance(warningMinPct: 10, warningMaxPct: 10, criticalMinPct: 20, criticalMaxPct: 20)
        }
    }

    static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        if sorted.isEmpty { return nil }
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    private static func clean(_ value: Double?, _ fallback: Double) -> Double {
        var chosen = fallback
        if let value, value.isFinite { chosen = value }
        return rnd(max(0, chosen), 10)
    }

    private static func below(_ rows: [NormPoint], _ pick: (NormPoint) -> Double?) -> Double? {
        var list: [Double] = []
        for p in rows {
            guard let t = p.targetValue, let v = pick(p), t > 0 else { continue }
            list.append((t - v) / t * 100)
        }
        return median(list)
    }

    private static func above(_ rows: [NormPoint], _ pick: (NormPoint) -> Double?) -> Double? {
        var list: [Double] = []
        for p in rows {
            guard let t = p.targetValue, let v = pick(p), t > 0 else { continue }
            list.append((v - t) / t * 100)
        }
        return median(list)
    }

    static func inferTolerance(_ points: [NormPoint], _ metric: String) -> NormTolerance {
        let m = norm(metric)
        let fallback = defaultTolerance(m)
        let rows = points.filter { norm($0.metric) == m && ($0.targetValue ?? 0) > 0 }
        if usesUpperOnly(m) {
            return NormTolerance(
                warningMinPct: 0,
                warningMaxPct: clean(above(rows) { $0.warningMax }, fallback.warningMaxPct),
                criticalMinPct: 0,
                criticalMaxPct: clean(above(rows) { $0.criticalMax }, fallback.criticalMaxPct))
        }
        return NormTolerance(
            warningMinPct: clean(below(rows) { $0.warningMin }, fallback.warningMinPct),
            warningMaxPct: clean(above(rows) { $0.warningMax }, fallback.warningMaxPct),
            criticalMinPct: clean(below(rows) { $0.criticalMin }, fallback.criticalMinPct),
            criticalMaxPct: clean(above(rows) { $0.criticalMax }, fallback.criticalMaxPct))
    }

    static func applyTolerance(_ point: NormPoint, _ metric: String, _ tol: NormTolerance) -> NormPoint {
        let m = norm(metric)
        var r = point
        guard let target = point.targetValue else {
            r.warningMin = nil; r.warningMax = nil; r.criticalMin = nil; r.criticalMax = nil
            return r
        }
        let factor: Double = (m == "mortality" || m == "fcr") ? 1000 : 10
        func round(_ v: Double) -> Double { rnd(v, factor) }

        if m == "mortality" {
            if target <= 0 {
                r.warningMin = nil
                r.criticalMin = nil
                if let w = point.warningMax, w > 0 { r.warningMax = w } else { r.warningMax = 0.30 }
                if let c = point.criticalMax, c > 0 { r.criticalMax = c } else { r.criticalMax = 0.60 }
                return r
            }
            r.warningMin = nil
            r.criticalMin = nil
            r.warningMax = round(target * (1 + tol.warningMaxPct / 100))
            r.criticalMax = round(target * (1 + tol.criticalMaxPct / 100))
            return r
        }
        if m == "fcr" {
            r.warningMin = nil
            r.criticalMin = nil
            r.warningMax = round(target * (1 + tol.warningMaxPct / 100))
            r.criticalMax = round(target * (1 + tol.criticalMaxPct / 100))
            return r
        }
        r.warningMin = round(target * (1 - tol.warningMinPct / 100))
        r.warningMax = round(target * (1 + tol.warningMaxPct / 100))
        r.criticalMin = round(target * (1 - tol.criticalMinPct / 100))
        r.criticalMax = round(target * (1 + tol.criticalMaxPct / 100))
        return r
    }

    static func validateTolerance(_ metric: String, _ t: NormTolerance) -> String? {
        let values = [t.warningMinPct, t.warningMaxPct, t.criticalMinPct, t.criticalMaxPct]
        if values.contains(where: { !$0.isFinite || $0 < 0 || $0 > 500 }) {
            return AL.t("norm_global_tolerance_invalid")
        }
        if !usesUpperOnly(metric) {
            if t.warningMinPct > 100 || t.criticalMinPct > 100 { return AL.t("norm_global_tolerance_invalid") }
            if t.criticalMinPct < t.warningMinPct { return AL.t("norm_global_tolerance_order_invalid") }
        }
        if t.criticalMaxPct < t.warningMaxPct { return AL.t("norm_global_tolerance_order_invalid") }
        return nil
    }

    static func normalizeAll(_ points: [NormPoint]) -> [NormPoint] {
        var result = points
        for metric in ["weight", "feed", "water", "fcr", "mortality"] {
            let tol = inferTolerance(result, metric)
            result = result.map { p in
                norm(p.metric) == metric ? applyTolerance(p, metric, tol) : p
            }
        }
        return result
    }

    // MARK: validation of a checkpoint

    static func validatePoint(_ p: NormPoint) -> String? {
        if p.day < 0 || p.day > 70 { return AL.f("norm_profile_day_out_of_range", p.day) }
        let range: ClosedRange<Double>
        switch norm(p.metric) {
        case "temperature": range = -20...60
        case "humidity": range = 0...100
        case "co2": range = 0...100000
        case "mortality": range = 0...100
        case "feed": range = 0...1000
        case "water": range = 0...3000
        case "weight": range = 0...10000
        case "fcr": range = 0...10
        default: return AL.t("norm_profile_invalid_metric")
        }
        let values = [p.targetValue, p.warningMin, p.warningMax, p.criticalMin, p.criticalMax].compactMap { $0 }
        if values.contains(where: { !$0.isFinite || !range.contains($0) }) {
            return AL.f("norm_profile_value_out_of_range", p.day)
        }
        let bad = AL.f("norm_profile_invalid_bounds", p.day)
        if let a = p.warningMin, let b = p.warningMax, a > b { return bad }
        if let a = p.criticalMin, let b = p.criticalMax, a > b { return bad }
        if let c = p.criticalMin, let w = p.warningMin, c > w { return bad }
        if let c = p.criticalMax, let w = p.warningMax, c < w { return bad }
        if let t = p.targetValue {
            let badTarget = AL.f("norm_profile_invalid_target", p.day)
            if let w = p.warningMin, t < w { return badTarget }
            if let w = p.warningMax, t > w { return badTarget }
            if let c = p.criticalMin, t < c { return badTarget }
            if let c = p.criticalMax, t > c { return badTarget }
        }
        return nil
    }

    // MARK: ranges (temperature, humidity, CO2)

    private static func sameBand(_ a: NormPoint, _ b: NormPoint) -> Bool {
        a.warningMin == b.warningMin && a.warningMax == b.warningMax
            && a.criticalMin == b.criticalMin && a.criticalMax == b.criticalMax
    }

    /// Consecutive points with the same limits are shown as one day range.
    static func pointsToRanges(_ points: [NormPoint]) -> [NormRange] {
        let sorted = points.sorted { $0.day < $1.day }
        var result: [NormRange] = []
        var index = 0
        while index < sorted.count {
            let first = sorted[index]
            var last = index
            while last + 1 < sorted.count && sameBand(sorted[last + 1], first) { last += 1 }
            result.append(NormRange(from: first.day, to: sorted[last].day, min: first.warningMin, max: first.warningMax))
            index = last + 1
        }
        return result
    }

    static func inferMargin(_ points: [NormPoint], _ metric: String) -> Double {
        var gaps: [Double] = []
        for p in points {
            if let w = p.warningMin, let c = p.criticalMin, w - c > 0 { gaps.append(w - c) }
            if let w = p.warningMax, let c = p.criticalMax, c - w > 0 { gaps.append(c - w) }
        }
        let fallback: Double
        switch norm(metric) {
        case "temperature": fallback = 2
        case "humidity": fallback = 10
        default: fallback = 1000
        }
        return rnd(median(gaps) ?? fallback, 10)
    }

    static func rangePoint(_ metric: String, _ day: Int, _ range: NormRange, _ margin: Double) -> NormPoint {
        let b = bounds(metric)
        let low = range.min
        let high = range.max
        let target: Double?
        if let l = low, let h = high { target = rnd((l + h) / 2, 10) }
        else if let l = low { target = l }
        else { target = high }
        return NormPoint(
            metric: metric, day: day, targetValue: target,
            warningMin: low, warningMax: high,
            criticalMin: low.map { rnd(Swift.max($0 - margin, b.0), 10) },
            criticalMax: high.map { rnd(Swift.min($0 + margin, b.1), 10) })
    }

    static func rangeText(_ profile: NormProfile?, _ metric: String, _ day: Int) -> String {
        guard let n = NormEngine.interpolate(profile, metric: metric, day: day) else { return "" }
        let u = unit(metric)
        if let l = n.warningMin, let h = n.warningMax { return format(l) + "\u{2013}" + format(h) + " " + u }
        if let l = n.warningMin { return "\u{2265} " + format(l) + " " + u }
        if let h = n.warningMax { return "\u{2264} " + format(h) + " " + u }
        return ""
    }

    static func targetText(_ profile: NormProfile?, _ metric: String, _ day: Int) -> String {
        guard let v = NormEngine.interpolate(profile, metric: metric, day: day)?.targetValue else { return "" }
        return format(v)
    }
}

// MARK: - Editable rows

struct EdPointRow: Identifiable {
    let id = UUID()
    var day: String
    var target: String
    var wMin: String
    var wMax: String
    var cMin: String
    var cMax: String
}

struct EdRangeRow: Identifiable {
    let id = UUID()
    var from: String
    var to: String
    var min: String
    var max: String
}

struct EdTol {
    var wMin = ""
    var wMax = ""
    var cMin = ""
    var cMax = ""
}

// MARK: - Model

@MainActor
final class NormEditorModel: ObservableObject {
    let api: ApiClient
    let canEdit: Bool
    let crossName: String

    @Published var loading = true
    @Published var saving = false
    @Published var message: String?
    @Published var failed = false

    @Published var allProfiles: [NormProfile]
    @Published var available: [NormProfile] = []
    @Published var base: NormProfile?
    @Published var standard: NormProfile?
    @Published var working: [NormPoint] = []

    @Published var metric = "weight"
    @Published var pointRows: [EdPointRow] = []
    @Published var rangeRows: [EdRangeRow] = []
    @Published var tol = EdTol()
    @Published var margin = ""

    @Published var pendingCross: NormProfile?
    @Published var showDiscard = false

    private var baseline = ""

    init(api: ApiClient, crossName: String, profiles: [NormProfile], canEdit: Bool) {
        self.api = api
        self.crossName = crossName
        self.canEdit = canEdit
        self.allProfiles = profiles
    }

    // MARK: loading

    func load() async {
        message = AL.t("norm_profile_syncing")
        let fresh: [NormProfile]? = try? await api.get("/api/norm-profiles")
        if let fresh { allProfiles = fresh }

        let list = availableProfiles()
        let requested = NormEngine.effectiveProfile(allProfiles, cross: crossName)
        guard let initial = requested ?? list.first else {
            message = AL.f("norm_profile_not_found_for_cross", crossName)
            failed = true
            loading = false
            return
        }
        if requested == nil && !crossName.trimmingCharacters(in: .whitespaces).isEmpty {
            message = AL.f("norm_profile_not_found_for_cross", crossName)
        } else {
            message = nil
        }
        let key = NormEd.crossKey(initial.crossName)
        if list.contains(where: { NormEd.crossKey($0.crossName) == key }) {
            available = list
        } else {
            available = [initial] + list
        }
        loadProfile(initial)
        loading = false
    }

    /// One effective profile (the custom copy if it exists, else the standard) per cross.
    private func availableProfiles() -> [NormProfile] {
        var seen = Set<String>()
        var crosses: [String] = []
        for p in allProfiles where p.active && !p.crossName.trimmingCharacters(in: .whitespaces).isEmpty {
            if seen.insert(NormEd.crossKey(p.crossName)).inserted { crosses.append(p.crossName) }
        }
        var result: [NormProfile] = []
        var seen2 = Set<String>()
        for c in crosses {
            if let e = NormEngine.effectiveProfile(allProfiles, cross: c),
               seen2.insert(NormEd.crossKey(e.crossName)).inserted {
                result.append(e)
            }
        }
        return result.sorted { $0.crossName.lowercased() < $1.crossName.lowercased() }
    }

    /// The manufacturer profile a custom profile is based on.
    private func standardFor(_ p: NormProfile) -> NormProfile? {
        if !p.editable { return p }
        if let key = p.basedOnKey,
           let byKey = allProfiles.first(where: { $0.profileKey == key && !$0.editable }) {
            return byKey
        }
        let k = NormEd.crossKey(p.crossName)
        return allProfiles.first(where: { !$0.editable && NormEd.crossKey($0.crossName) == k })
    }

    func loadProfile(_ p: NormProfile) {
        base = p
        standard = standardFor(p)
        working = p.points
        renderMetric()
    }

    // MARK: rendering the selected metric

    var isRange: Bool { NormEd.isRange(metric) }
    var upperOnly: Bool { NormEd.usesUpperOnly(metric) }

    func renderMetric() {
        let rows = working.filter { NormEd.norm($0.metric) == metric }.sorted { $0.day < $1.day }
        pointRows = []
        rangeRows = []
        tol = EdTol()
        margin = ""
        if isRange {
            margin = NormEd.format(NormEd.inferMargin(rows, metric))
            rangeRows = NormEd.pointsToRanges(rows).map { r in
                EdRangeRow(from: String(r.from), to: String(r.to),
                           min: r.min.map { NormEd.format($0) } ?? "",
                           max: r.max.map { NormEd.format($0) } ?? "")
            }
        } else {
            let t = NormEd.inferTolerance(working, metric)
            tol = EdTol(wMin: NormEd.format(t.warningMinPct), wMax: NormEd.format(t.warningMaxPct),
                        cMin: NormEd.format(t.criticalMinPct), cMax: NormEd.format(t.criticalMaxPct))
            pointRows = rows.map { p in
                EdPointRow(day: String(p.day),
                           target: p.targetValue.map { NormEd.format($0) } ?? "",
                           wMin: p.warningMin.map { NormEd.format($0) } ?? "",
                           wMax: p.warningMax.map { NormEd.format($0) } ?? "",
                           cMin: p.criticalMin.map { NormEd.format($0) } ?? "",
                           cMax: p.criticalMax.map { NormEd.format($0) } ?? "")
            }
        }
        baseline = signature()
    }

    private func signature() -> String {
        var s = ""
        for r in pointRows { s += r.day.trimmingCharacters(in: .whitespaces) + ":" + r.target.trimmingCharacters(in: .whitespaces) + "|" }
        for r in rangeRows {
            s += [r.from, r.to, r.min, r.max].map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: ",") + "|"
        }
        if !isRange {
            let parts = upperOnly ? ["", tol.wMax, "", tol.cMax] : [tol.wMin, tol.wMax, tol.cMin, tol.cMax]
            s += parts.joined(separator: ",")
        }
        s += margin
        return s
    }

    // MARK: commit of the visible metric

    private func pointFrom(_ row: EdPointRow) -> NormPoint? {
        guard let day = Int(row.day.trimmingCharacters(in: .whitespaces)) else { return nil }
        func opt(_ raw: String) -> (ok: Bool, value: Double?) {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return (true, nil) }
            guard let v = NormEd.parse(t) else { return (false, nil) }
            return (true, v)
        }
        let t = opt(row.target), a = opt(row.wMin), b = opt(row.wMax), c = opt(row.cMin), d = opt(row.cMax)
        if !(t.ok && a.ok && b.ok && c.ok && d.ok) { return nil }
        return NormPoint(metric: metric, day: day, targetValue: t.value, warningMin: a.value,
                         warningMax: b.value, criticalMin: c.value, criticalMax: d.value)
    }

    private func parsedTolerance() -> NormTolerance? {
        func p(_ raw: String) -> Double? {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return nil }
            return NormEd.parse(t)
        }
        guard let wMax = p(tol.wMax), let cMax = p(tol.cMax) else { return nil }
        if upperOnly {
            return NormTolerance(warningMinPct: 0, warningMaxPct: wMax, criticalMinPct: 0, criticalMaxPct: cMax)
        }
        guard let wMin = p(tol.wMin), let cMin = p(tol.cMin) else { return nil }
        return NormTolerance(warningMinPct: wMin, warningMaxPct: wMax, criticalMinPct: cMin, criticalMaxPct: cMax)
    }

    private func commitPrecise() -> String? {
        guard let t = parsedTolerance() else { return AL.t("norm_global_tolerance_invalid") }
        if let e = NormEd.validateTolerance(metric, t) { return e }
        var parsed: [NormPoint] = []
        for row in pointRows {
            guard let raw = pointFrom(row) else { return AL.t("norm_profile_invalid_number") }
            let p = NormEd.applyTolerance(raw, metric, t)
            if let e = NormEd.validatePoint(p) { return e }
            parsed.append(p)
        }
        var order: [Int] = []
        var counts: [Int: Int] = [:]
        for p in parsed {
            if counts[p.day] == nil { order.append(p.day) }
            counts[p.day, default: 0] += 1
        }
        if let dup = order.first(where: { (counts[$0] ?? 0) > 1 }) {
            return AL.f("norm_profile_duplicate_day", dup)
        }
        working.removeAll { NormEd.norm($0.metric) == metric }
        working.append(contentsOf: parsed.sorted { $0.day < $1.day })
        return nil
    }

    private func rangeFrom(_ row: EdRangeRow) -> NormRange? {
        guard let from = Int(row.from.trimmingCharacters(in: .whitespaces)) else { return nil }
        let toRaw = row.to.trimmingCharacters(in: .whitespaces)
        var to = from
        if !toRaw.isEmpty {
            guard let v = Int(toRaw) else { return nil }
            to = v
        }
        let minRaw = row.min.trimmingCharacters(in: .whitespaces)
        let maxRaw = row.max.trimmingCharacters(in: .whitespaces)
        var lo: Double?
        var hi: Double?
        if !minRaw.isEmpty {
            guard let v = NormEd.parse(minRaw) else { return nil }
            lo = v
        }
        if !maxRaw.isEmpty {
            guard let v = NormEd.parse(maxRaw) else { return nil }
            hi = v
        }
        if lo == nil && hi == nil { return nil }
        return NormRange(from: from, to: to, min: lo, max: hi)
    }

    private func commitRanges() -> String? {
        guard let m = NormEd.parse(margin), m.isFinite, m >= 0 else { return AL.t("norm_global_tolerance_invalid") }
        var parsed: [NormRange] = []
        for row in rangeRows {
            guard let r = rangeFrom(row) else { return AL.t("norm_profile_invalid_number") }
            parsed.append(r)
        }
        let sorted = parsed.sorted { $0.from < $1.from }
        for (index, r) in sorted.enumerated() {
            if r.to < r.from { return AL.f("norm_hub_range_order", r.from) }
            if let a = r.min, let b = r.max, a > b { return AL.f("norm_profile_invalid_bounds", r.from) }
            if index > 0 && r.from <= sorted[index - 1].to { return AL.f("norm_hub_range_overlap", r.from) }
        }
        var built: [NormPoint] = []
        for r in sorted {
            built.append(NormEd.rangePoint(metric, r.from, r, m))
            if r.to != r.from { built.append(NormEd.rangePoint(metric, r.to, r, m)) }
        }
        for p in built {
            if let e = NormEd.validatePoint(p) { return e }
        }
        working.removeAll { NormEd.norm($0.metric) == metric }
        working.append(contentsOf: built)
        return nil
    }

    /// Untouched indicators are never rewritten, so opening and saving changes nothing.
    func commitVisible() -> String? {
        if signature() == baseline { return nil }
        let error = isRange ? commitRanges() : commitPrecise()
        if error == nil { baseline = signature() }
        return error
    }

    var isDirty: Bool {
        guard let base else { return false }
        return Set(working) != Set(base.points)
    }

    // MARK: user actions

    func select(_ m: String) {
        if let e = commitVisible() { message = e; return }
        metric = m
        renderMetric()
    }

    func requestCross(_ target: NormProfile) {
        guard let base else { return }
        if NormEd.crossKey(target.crossName) == NormEd.crossKey(base.crossName) { return }
        if let e = commitVisible() { message = e; return }
        if isDirty {
            pendingCross = target
            showDiscard = true
        } else {
            loadProfile(target)
        }
    }

    func discardAndOpenPending() {
        if let p = pendingCross { loadProfile(p) }
        pendingCross = nil
    }

    func addPoint() {
        if isRange {
            var lastDay: Int?
            for row in rangeRows {
                if let r = rangeFrom(row) { lastDay = Swift.max(lastDay ?? r.to, r.to) }
            }
            let from = lastDay == nil ? 0 : Swift.min(lastDay! + 1, 70)
            let to = Swift.min(from + 6, 70)
            rangeRows.append(EdRangeRow(from: String(from), to: String(to), min: "", max: ""))
            return
        }
        if let e = commitVisible() { message = e; return }
        let existing = working.filter { NormEd.norm($0.metric) == metric }.map { $0.day }
        let daily = metric == "feed" || metric == "water"
        let suggested: Int
        if let mx = existing.max() {
            suggested = Swift.min(mx + (daily ? 1 : 7), 70)
        } else {
            suggested = daily ? 1 : 0
        }
        let firstAllowed = daily ? 1 : 0
        var free: Int?
        if suggested <= 70 { free = (suggested...70).first(where: { !existing.contains($0) }) }
        if free == nil { free = (firstAllowed...70).first(where: { !existing.contains($0) }) }
        guard let day = free else { message = AL.t("norm_profile_no_free_day"); return }
        working.append(NormPoint(metric: metric, day: day))
        renderMetric()
    }

    func resetToStandard() {
        guard let standard else { return }
        working.removeAll { NormEd.norm($0.metric) == metric }
        working.append(contentsOf: standard.points.filter { NormEd.norm($0.metric) == metric })
        renderMetric()
    }

    func deletePointRow(_ id: UUID) { pointRows.removeAll { $0.id == id } }
    func deleteRangeRow(_ id: UUID) { rangeRows.removeAll { $0.id == id } }

    func standardTarget(day: String) -> String {
        guard let d = Int(day.trimmingCharacters(in: .whitespaces)) else { return "" }
        return NormEd.targetText(standard, metric, d)
    }

    func standardRange(day: String) -> String {
        guard let d = Int(day.trimmingCharacters(in: .whitespaces)) else { return "" }
        return NormEd.rangeText(standard, metric, d)
    }

    // MARK: save (Android: NormProfileRepository.saveEditableProfile)

    func save() async -> NormProfile? {
        if let e = commitVisible() { message = e; return nil }
        guard let base else { return nil }
        saving = true
        defer { saving = false }
        do {
            let normalized = NormEd.normalizeAll(working).sorted { a, b in
                let ia = NormEd.metrics.firstIndex(of: NormEd.norm(a.metric)) ?? -1
                let ib = NormEd.metrics.firstIndex(of: NormEd.norm(b.metric)) ?? -1
                if ia != ib { return ia < ib }
                return a.day < b.day
            }
            let saved = try await persist(base, normalized)
            await mirrorTargets(saved)
            var effective = saved
            if let fresh: [NormProfile] = try? await api.get("/api/norm-profiles") {
                allProfiles = fresh
                if let e = NormEngine.effectiveProfile(fresh, cross: saved.crossName) { effective = e }
            }
            message = AL.f("norm_profile_save_success", saved.name)
            return effective
        } catch {
            message = AL.f("norm_profile_save_error", error.localizedDescription)
            return nil
        }
    }

    private func nowMillis() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    private func persist(_ base: NormProfile, _ points: [NormPoint]) async throws -> NormProfile {
        let pointsJson = points.map { $0.json }
        let data: Data
        if base.editable, let id = base.id {
            let body: [String: Any] = [
                "name": base.name, "active": true,
                "clientUpdatedAtMillis": nowMillis(), "points": pointsJson
            ]
            data = try await api.sendJSON("PUT", "/api/norm-profiles/\(id)", body)
        } else {
            let name = base.name.lowercased().hasPrefix("my ") ? base.name : "My " + base.name
            var body: [String: Any] = [
                "name": name, "crossName": base.crossName, "active": true,
                "clientUpdatedAtMillis": nowMillis(), "points": pointsJson
            ]
            body["basedOnKey"] = base.profileKey
            data = try await api.sendJSON("POST", "/api/norm-profiles", body)
        }
        return try JSONDecoder().decode(NormProfile.self, from: data)
    }

    /// Target values for days 0...42 are also mirrored to /api/production-norms (the website dashboard line).
    private func mirrorTargets(_ profile: NormProfile) async {
        let now = nowMillis()
        var rows: [[String: Any]] = []
        for m in ["temperature", "humidity", "co2", "mortality", "feed", "water"] {
            for day in 0...42 {
                guard let t = NormEngine.interpolate(profile, metric: m, day: day)?.targetValue else { continue }
                rows.append(["metric": m, "crossName": profile.crossName, "day": day,
                             "value": t, "clientUpdatedAtMillis": now + rows.count])
            }
        }
        if rows.isEmpty { return }
        _ = try? await api.sendJSON("PUT", "/api/production-norms", ["norms": rows])
    }
}
