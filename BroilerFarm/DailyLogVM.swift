import SwiftUI

struct DLDev {
    let text: String
    /// 0 = good (green), 1 = warning (amber), 2 = critical (red)
    let level: Int

    var color: Color {
        switch level {
        case 0: return AT.green
        case 1: return AT.amber
        default: return AT.red
        }
    }
}

struct DLConfirmLine: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let warn: Bool
}

enum DLField: Hashable { case weight, feed, silo, water, dead, culled, temp, humidity, co2 }
enum DLDayState { case ok, part, miss, none }
enum DLListKind { case diagnosis, culling }

/// Android: DailyLogActivity (state + rules). Everything is read from and written to the server.
@MainActor
final class DailyLogVM: ObservableObject {
    let store: FarmStore

    // server data
    @Published var logs: [DLEntry] = []
    @Published var catalogs: [DLCatalogItem] = []
    @Published var deliveries: [DLFeedDelivery] = []
    @Published var feedUsage: [DLFeedUsage] = []
    @Published var pharmacy: [DLPharmacyItem] = []
    @Published var treatments: [DLTreatment] = []
    @Published var sales: [DLSale] = []
    @Published var profiles: [NormProfile] = []
    @Published var loaded = false

    // selection
    @Published var date = Date()
    @Published var weekEnd = Date()
    @Published var house = ""
    @Published var timeOfDay = "morning"
    @Published var climateShown = false
    @Published var eveningExpanded = false

    // inputs
    @Published var weight = ""
    @Published var feed = ""
    @Published var silo = ""
    @Published var water = ""
    @Published var dead = ""
    @Published var diagnosis = ""
    @Published var culled = ""
    @Published var reason = ""
    @Published var temp = ""
    @Published var humidity = ""
    @Published var co2 = ""
    @Published var actualUsed = ""

    @Published var errors: [DLField: String] = [:]
    @Published var silos: [String] = []
    @Published var existing: DLEntry?
    @Published var busy = false
    @Published var toast: String?
    @Published var feedDialog: String?
    @Published var showConfirm = false
    @Published var confirmLines: [DLConfirmLine] = []
    @Published var confirmContext = ""

    private var formReady = false
    private var confirmCont: CheckedContinuation<Bool, Never>?
    private let defaults = UserDefaults.standard

    private let startHouse: String?

    init(store: FarmStore, startHouse: String? = nil) {
        self.store = store
        self.startHouse = startHouse
    }

    // MARK: - Start / data

    func start() async {
        // Coming back from the storage screen (Add feed): keep what the user has typed, only refresh the data.
        if loaded {
            await refreshData()
            refreshSilos()
            return
        }
        if store.flocks.isEmpty && store.houses.isEmpty {
            await store.load()
            // Still nothing: the server may have been asleep. Try again twice before showing an empty screen.
            var attempt = 0
            while store.flocks.isEmpty && store.houses.isEmpty && attempt < 2 {
                attempt += 1
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                await store.load()
            }
        }
        let list = houses
        if !list.isEmpty {
            let last = defaults.string(forKey: "dl.last_house")
            house = (last != nil && list.contains(last!)) ? last! : list[0]
            // The house that was tapped in the main menu wins over the last used one.
            if let wanted = startHouse?.trimmingCharacters(in: .whitespacesAndNewlines), !wanted.isEmpty,
               let match = list.first(where: { $0.caseInsensitiveCompare(wanted) == .orderedSame }) {
                house = match
            }
        }
        applySelection()
        await refreshData()
        applySelection()
        loaded = true
    }

    private func fetch<T: Decodable>(_ path: String) async -> T? {
        try? await store.api.get(path)
    }

    private var lastLoadError: Error?

    /// The server can be slow to answer right after a pause: two more attempts before an error is shown.
    private func fetchWithRetry<T: Decodable>(_ path: String) async -> T? {
        for attempt in 0..<3 {
            do {
                let value: T = try await store.api.get(path)
                lastLoadError = nil
                return value
            } catch {
                lastLoadError = error
                if let api = error as? ApiError, api.status == 401 || api.status == 403 { return nil }
                if attempt < 2 { try? await Task.sleep(nanoseconds: UInt64(1_500_000_000) * UInt64(attempt + 1)) }
            }
        }
        return nil
    }

    func refreshData() async {
        async let snap: DLSnapshot? = fetchWithRetry("/api/daily-log")
        async let storage: DLStorageSnapshot? = fetch("/api/storage")
        async let treat: [DLTreatment]? = fetch("/api/medicine/treatments")
        async let sold: [DLSale]? = fetch("/api/sells")
        async let norms: [NormProfile]? = fetch("/api/norm-profiles")

        if let s = await snap {
            logs = s.logs
            catalogs = s.catalogItems
        } else if !loaded {
            toast = PX.loadFailure(lastLoadError)
        }
        if let s = await storage {
            deliveries = s.feed
            feedUsage = s.feedUsage
            pharmacy = s.pharmacy
        }
        if let t = await treat { treatments = t }
        if let s = await sold { sales = s }
        if let n = await norms { profiles = n }
    }

    // MARK: - Derived context

    var houses: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for f in store.flocks where isActive(f) && houseExists(f.house, in: store.houses) {
            let key = f.house.trimmingCharacters(in: .whitespaces)
            if key.isEmpty || seen.contains(key.lowercased()) { continue }
            seen.insert(key.lowercased())
            result.append(key)
        }
        return result.sorted { a, b in
            switch (Int(a), Int(b)) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.localizedStandardCompare(b) == .orderedAscending
            }
        }
    }

    var flock: Flock? {
        if house.isEmpty { return nil }
        return store.flocks
            .filter { isActive($0) && sameHouse($0.house, house) && houseExists($0.house, in: store.houses) }
            .max(by: { $0.flockNo < $1.flockNo })
    }

    var flockLogs: [DLEntry] {
        guard let flock else { return [] }
        return logs.filter { sameHouse($0.houseNumber, house) && $0.flockNo == flock.flockNo }
    }

    var flockStart: Date? {
        guard let flock else { return nil }
        return Days.parseDelivery(flock.deliveryDate)
    }

    var topDay: Int {
        guard let start = flockStart else { return 0 }
        return Days.between(start, date)
    }

    /// The chosen day is before the flock was placed in the house: only climate may be recorded
    /// (there are no birds yet, so nothing can die, eat or be weighed).
    var isBeforePlacement: Bool {
        guard flock != nil, let start = flockStart else { return false }
        return DLDay.start(date) < DLDay.start(start)
    }

    var growDay: Int { max(0, topDay) }

    private func entry(_ list: [DLEntry], day: Date, tod: String) -> DLEntry? {
        let key = DLDay.start(day)
        return list.first { DLDay.start($0.date) == key && $0.timeOfDay == tod }
    }

    var lossesBefore: Int {
        let day = DLDay.start(date)
        return flockLogs.filter { e in
            let ed = DLDay.start(e.date)
            return ed < day || (ed == day && e.timeOfDay == "morning" && timeOfDay == "evening")
        }.reduce(0) { $0 + $1.losses }
    }

    var soldUntilDay: Int {
        guard let flock else { return 0 }
        let day = DLDay.start(date)
        return sales.filter { s in
            sameHouse(s.houseNumber, house) && s.flockNo == flock.flockNo
                && DLDay.start(Date(timeIntervalSince1970: Double(s.dateMillis) / 1000)) <= day
        }.reduce(0) { $0 + $1.soldCount }
    }

    var initialBirds: Int { flock?.initialBirdCount ?? 0 }

    var birdsBefore: Int {
        guard let flock else { return 0 }
        if flock.initialBirdCount > 0 {
            return max(0, flock.initialBirdCount - lossesBefore - soldUntilDay)
        }
        return max(0, flock.currentBirdCount - lossesBefore)
    }

    var liveBirds: Int {
        max(0, birdsBefore - (DLNum.parseInt(dead) ?? 0) - (DLNum.parseInt(culled) ?? 0))
    }

    var isEvening: Bool { timeOfDay == "evening" }
    var isCompact: Bool { isEvening && !eveningExpanded }

    var climateFilled: Bool {
        !temp.trimmingCharacters(in: .whitespaces).isEmpty
            || !humidity.trimmingCharacters(in: .whitespaces).isEmpty
            || !co2.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func timeLabel(_ tod: String) -> String {
        tod.lowercased() == "morning" ? AL.t("morning") : AL.t("evening")
    }

    var datePillText: String {
        let short = DLDay.format(date, "dd.MM")
        let diff = Calendar.current.dateComponents([.day], from: DLDay.start(Date()), to: DLDay.start(date)).day ?? 0
        switch diff {
        case 0: return AL.f("dl_today", short)
        case -1: return AL.f("dl_yesterday", short)
        default: return DLDay.format(date, "dd.MM.yy")
        }
    }

    var bannerText: String? {
        guard let existing else { return nil }
        return AL.f("dl_banner_saved", DLDay.format(date, "dd.MM.yy"), timeLabel(existing.timeOfDay))
    }

    // MARK: - Treatment

    /// Card in the form (Android: getCurrentTreatmentForDailyLog).
    var cardTreatment: DLTreatment? {
        let day = DLDay.millis(date)
        return treatments
            .filter { sameHouse($0.houseNumber, house) && day > $0.startDateMillis
                && day <= $0.startDateMillis + (max($0.treatmentDays, 1) - 1) * 86_400_000 }
            .max(by: { $0.startDateMillis < $1.startDateMillis })
    }

    /// Treatment written into the record (Android: getCurrentTreatmentForDay).
    private func saveTreatment(day: Int) -> DLTreatment? {
        treatments
            .filter { sameHouse($0.houseNumber, house) && $0.startDateMillis <= day
                && (day - $0.startDateMillis) / 86_400_000 < $0.treatmentDays }
            .max(by: { $0.startDateMillis < $1.startDateMillis })
    }

    var treatmentStatus: String {
        guard let t = cardTreatment else { return "" }
        let n = (DLDay.millis(date) - t.startDateMillis) / 86_400_000 + 1
        return AL.f("treatment_day_of_total", n, t.treatmentDays)
    }

    // MARK: - Silos

    private func parseSilos(_ info: String) -> [String] {
        if info.trimmingCharacters(in: .whitespaces).isEmpty { return [] }
        var result: [String] = []
        let lines = info.components(separatedBy: CharacterSet(charactersIn: "\n;"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for line in lines {
            if let n = firstGroup("№\\s*(\\d+)", in: line, group: 1) { result.append(n); continue }
            if let n = firstGroup("\\d+", in: line, group: 0) { result.append(n) }
        }
        var seen = Set<String>()
        let unique = result.filter { seen.insert($0).inserted }
        return unique.sorted { (Int($0) ?? 999_999) < (Int($1) ?? 999_999) }
    }

    private func firstGroup(_ pattern: String, in text: String, group: Int) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, range: range), let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }

    private func refreshSilos() {
        let info = store.houses.first(where: { sameHouse($0.houseNumber, house) })?.silosInfo ?? ""
        silos = parseSilos(info)
        if silos.isEmpty {
            silo = ""
        } else if silo.isEmpty || !silos.contains(silo) {
            let last = defaults.string(forKey: "dl.last_silo_\(house)")
            silo = (last != nil && silos.contains(last!)) ? last! : silos[0]
        }
    }

    func pickSilo(_ value: String) {
        silo = value
        defaults.set(value, forKey: "dl.last_silo_\(house)")
        errors[.silo] = nil
    }

    // MARK: - Selection

    func select(house value: String) {
        house = value
        applySelection()
    }

    func select(day value: Date) {
        date = value
        applySelection()
    }

    func select(time value: String) {
        if timeOfDay == value { return }
        timeOfDay = value
        applySelection()
    }

    func applySelection() {
        formReady = false
        eveningExpanded = false
        errors = [:]
        defer { if isBeforePlacement { climateShown = true } }
        if !house.isEmpty { defaults.set(house, forKey: "dl.last_house") }
        ensureSelectedVisible()
        refreshSilos()
        loadCurrent()
    }

    private func clearInputs() {
        weight = ""; water = ""; feed = ""; dead = ""; diagnosis = ""; culled = ""; reason = ""
        temp = ""; humidity = ""; co2 = ""; actualUsed = ""
    }

    private func loadCurrent() {
        if house.isEmpty || flock == nil {
            clearInputs()
            existing = nil
            formReady = true
            return
        }
        guard let log = entry(flockLogs, day: date, tod: timeOfDay) else {
            clearInputs()
            existing = nil
            formReady = true
            return
        }
        if isBeforePlacement {
            clearInputs()
            humidity = log.humidityPct != 0 ? DLNum.input(log.humidityPct) : ""
            temp = log.houseTempC != 0 ? DLNum.input(log.houseTempC) : ""
            co2 = log.co2Ppm != 0 ? DLNum.input(log.co2Ppm) : ""
            climateShown = true
            existing = log
            formReady = true
            return
        }
        weight = log.weightG != 0 ? DLNum.input(log.weightG) : ""
        water = log.waterL != 0 ? DLNum.input(log.waterL) : ""
        feed = log.feedKg != 0 ? DLNum.input(log.feedKg) : ""
        if !log.siloNo.isEmpty { silo = log.siloNo }
        dead = log.deadBirds != 0 ? String(log.deadBirds) : ""
        diagnosis = log.diagnosis
        culled = log.culledBirds != 0 ? String(log.culledBirds) : ""
        reason = log.cullingReason
        humidity = log.humidityPct != 0 ? DLNum.input(log.humidityPct) : ""
        temp = log.houseTempC != 0 ? DLNum.input(log.houseTempC) : ""
        co2 = log.co2Ppm != 0 ? DLNum.input(log.co2Ppm) : ""
        actualUsed = log.actualMedicineUsed != 0 ? DLNum.input(log.actualMedicineUsed) : ""
        if isEvening && (log.weightG != 0 || log.waterL != 0 || log.feedKg != 0 || log.actualMedicineUsed != 0) {
            eveningExpanded = true
        }
        existing = log
        formReady = true
    }

    // MARK: - Week strip

    var weekDays: [Date] { (0..<7).map { DLDay.add(weekEnd, days: $0 - 6) } }
    var canGoNextWeek: Bool { DLDay.start(weekEnd) < DLDay.start(Date()) }

    func weekPrev() { weekEnd = DLDay.add(weekEnd, days: -7) }

    func weekNext() {
        let today = DLDay.start(Date())
        guard DLDay.start(weekEnd) < today else { return }
        weekEnd = DLDay.add(weekEnd, days: 7)
        if DLDay.start(weekEnd) > today { weekEnd = Date() }
    }

    private func ensureSelectedVisible() {
        let sel = DLDay.start(date)
        let end = DLDay.start(weekEnd)
        let start = DLDay.add(end, days: -6)
        if sel >= start && sel <= end { return }
        let today = DLDay.start(Date())
        if sel > end {
            weekEnd = date
        } else {
            let candidate = DLDay.add(date, days: 3)
            weekEnd = DLDay.start(candidate) > today ? Date() : candidate
        }
    }

    func dayState(_ day: Date) -> DLDayState {
        let today = DLDay.start(Date())
        let key = DLDay.start(day)
        guard flock != nil, key <= today else { return .none }
        let m = entry(flockLogs, day: key, tod: "morning") != nil
        let e = entry(flockLogs, day: key, tod: "evening") != nil
        if key == today { return (m || e) ? .ok : .none }
        if m && e { return .ok }
        if m || e { return .part }
        if let start = flockStart, key < DLDay.start(start) { return .none }
        return .miss
    }

    // MARK: - Norms and deviations

    var profile: NormProfile? {
        guard let flock else { return nil }
        return NormEngine.effectiveProfile(profiles, cross: flock.cross)
    }

    func dayNorm(_ metric: String) -> DayNorm? {
        NormEngine.interpolate(profile, metric: metric, day: growDay)
    }

    func normText(_ n: DayNorm?, unit: String, scale: Double = 1) -> String? {
        guard let n else { return nil }
        let lo = n.warningMin.map { $0 * scale }
        let hi = n.warningMax.map { $0 * scale }
        let t = n.targetValue.map { $0 * scale }
        let core: String
        if let lo, let hi { core = "\(DLNum.fmt(lo))–\(DLNum.fmt(hi))" }
        else if let t { core = DLNum.fmt(t) }
        else { return nil }
        return unit.isEmpty ? core : "\(core) \(unit)"
    }

    private var birdsK: Double { Double(birdsBefore) / 1000 }

    var hintWeight: String? {
        normText(dayNorm("weight"), unit: AL.t("dl_unit_g")).map { AL.f("dl_norm", $0) }
    }

    var hintFeed: String? {
        guard birdsK > 0 else { return nil }
        return normText(dayNorm("feed"), unit: AL.t("dl_unit_kg"), scale: birdsK).map { AL.f("dl_norm_day", $0) }
    }

    var hintWater: String? {
        guard birdsK > 0 else { return nil }
        return normText(dayNorm("water"), unit: AL.t("dl_unit_l"), scale: birdsK).map { AL.f("dl_norm_day", $0) }
    }

    var hintDead: String? {
        let m = dayNorm("mortality")
        guard let limit = m?.warningMax ?? m?.targetValue else { return nil }
        return AL.f("dl_norm_mort", DLNum.fmt(limit))
    }

    var hintTemp: String? { normText(dayNorm("temperature"), unit: "°C").map { AL.f("dl_norm", $0) } }
    var hintHumidity: String? { normText(dayNorm("humidity"), unit: "%").map { AL.f("dl_norm", $0) } }
    var hintCo2: String? { normText(dayNorm("co2"), unit: "ppm").map { AL.f("dl_norm", $0) } }

    private func otherPeriodValue(_ pick: (DLEntry) -> Double) -> Double? {
        let other = timeOfDay == "morning" ? "evening" : "morning"
        guard let record = entry(flockLogs, day: date, tod: other) else { return nil }
        return pick(record)
    }

    private func devFor(_ value: Double?, _ n: DayNorm?, scale: Double, warnPct: Double, critPct: Double,
                        percent: Bool, higherIsGood: Bool = false) -> DLDev? {
        guard let value, value > 0, let n else { return nil }
        let s = n.scaled(scale)
        let hasBounds = s.warningMin != nil || s.warningMax != nil || s.criticalMin != nil || s.criticalMax != nil
        let target = s.targetValue
        let status: NormStatus
        if hasBounds {
            status = NormEngine.classify(value, s)
        } else if let target, target > 0 {
            let pct = abs(value - target) / target * 100
            status = pct <= warnPct ? .normal : (pct <= critPct ? .warning : .critical)
        } else {
            status = .unknown
        }
        if status == .unknown { return nil }

        let aboveTarget = higherIsGood && (target ?? 0) > 0 && value > (target ?? 0)
        let level: Int
        if aboveTarget || status == .normal { level = 0 }
        else if status == .warning { level = 1 }
        else { level = 2 }

        if status == .normal { return DLDev(text: "✓", level: level) }

        let mid = ((s.warningMin ?? s.criticalMin ?? value) + (s.warningMax ?? s.criticalMax ?? value)) / 2
        let reference = target ?? mid
        let text: String
        if percent, let target, target > 0 {
            let pct = Int(((value - target) / target * 100).rounded())
            text = String(format: "%+ld %%", pct)
        } else if value > reference {
            text = "▲"
        } else {
            text = "▼"
        }
        return DLDev(text: text, level: level)
    }

    var devWeight: DLDev? {
        devFor(DLNum.parseDouble(weight), dayNorm("weight"), scale: 1, warnPct: 5, critPct: 10, percent: true, higherIsGood: true)
    }

    var devFeed: DLDev? {
        guard let now = DLNum.parseDouble(feed), let other = otherPeriodValue({ $0.feedKg }), birdsK > 0 else { return nil }
        return devFor(now + other, dayNorm("feed"), scale: birdsK, warnPct: 10, critPct: 20, percent: true, higherIsGood: true)
    }

    var devWater: DLDev? {
        guard let now = DLNum.parseDouble(water), let other = otherPeriodValue({ $0.waterL }), birdsK > 0 else { return nil }
        return devFor(now + other, dayNorm("water"), scale: birdsK, warnPct: 10, critPct: 20, percent: true)
    }

    var devDead: DLDev? {
        let d = DLNum.parseInt(dead)
        let c = DLNum.parseInt(culled)
        guard initialBirds > 0, d != nil || c != nil else { return nil }
        let cumulative = Double(lossesBefore + (d ?? 0) + (c ?? 0)) * 100 / Double(initialBirds)
        guard let n = dayNorm("mortality"), let limit = n.warningMax ?? n.targetValue else { return nil }
        if let crit = n.criticalMax, cumulative > crit { return DLDev(text: "▲", level: 2) }
        if cumulative > limit { return DLDev(text: "▲", level: 1) }
        return DLDev(text: "✓", level: 0)
    }

    var devTemp: DLDev? { devFor(DLNum.parseDouble(temp), dayNorm("temperature"), scale: 1, warnPct: 10, critPct: 20, percent: false) }
    var devHumidity: DLDev? { devFor(DLNum.parseDouble(humidity), dayNorm("humidity"), scale: 1, warnPct: 10, critPct: 20, percent: false) }
    var devCo2: DLDev? { devFor(DLNum.parseDouble(co2), dayNorm("co2"), scale: 1, warnPct: 10, critPct: 20, percent: false) }

    // MARK: - Steppers

    func bump(_ field: ReferenceWritableKeyPath<DailyLogVM, String>, by delta: Int) {
        let current = DLNum.parseInt(self[keyPath: field]) ?? 0
        self[keyPath: field] = String(max(0, current + delta))
    }

    // MARK: - Diagnosis / culling lists

    private func customKey(_ kind: DLListKind) -> String { kind == .diagnosis ? "dl.diagnosis.custom" : "dl.culling.custom" }
    private func catalogType(_ kind: DLListKind) -> String { kind == .diagnosis ? "DIAGNOSIS" : "CULLING_REASON" }
    private func defaultsList(_ kind: DLListKind) -> [String] {
        AL.list(kind == .diagnosis ? "diagnosis_list_default" : "culling_reason_list_default")
    }

    func isDefaultItem(_ value: String, _ kind: DLListKind) -> Bool {
        defaultsList(kind).contains { $0.lowercased() == value.lowercased() }
    }

    func items(_ kind: DLListKind) -> [String] {
        let custom = defaults.stringArray(forKey: customKey(kind)) ?? []
        let server = catalogs.filter { $0.catalogType.uppercased() == catalogType(kind) }.map { $0.value }
        var seen = Set<String>()
        var result: [String] = []
        for raw in defaultsList(kind) + custom + server {
            let v = raw.trimmingCharacters(in: .whitespaces)
            if v.isEmpty || !seen.insert(v.lowercased()).inserted { continue }
            result.append(v)
        }
        return result.sorted { $0.lowercased() < $1.lowercased() }
    }

    func counts(_ kind: DLListKind) -> [String: Int] {
        var map: [String: Int] = [:]
        for e in logs {
            let v = (kind == .diagnosis ? e.diagnosis : e.cullingReason).trimmingCharacters(in: .whitespaces).lowercased()
            if !v.isEmpty { map[v, default: 0] += 1 }
        }
        return map
    }

    func ranked(_ kind: DLListKind) -> [String] {
        let c = counts(kind)
        return items(kind).sorted { a, b in
            let ca = c[a.lowercased()] ?? 0
            let cb = c[b.lowercased()] ?? 0
            if ca != cb { return ca > cb }
            return a.lowercased() < b.lowercased()
        }
    }

    /// Chips shown in the form: the selected value first, then the 3 most used.
    func chips(_ kind: DLListKind) -> [String] {
        let selected = (kind == .diagnosis ? diagnosis : reason).trimmingCharacters(in: .whitespaces)
        let top = Array(ranked(kind).prefix(3))
        var shown: [String] = []
        if !selected.isEmpty && !top.contains(where: { $0.lowercased() == selected.lowercased() }) { shown.append(selected) }
        shown.append(contentsOf: top)
        return shown
    }

    func toggleChip(_ name: String, _ kind: DLListKind) {
        let current = kind == .diagnosis ? diagnosis : reason
        let value = current.lowercased() == name.lowercased() ? "" : name
        if kind == .diagnosis { diagnosis = value } else { reason = value }
    }

    func choose(_ name: String, _ kind: DLListKind) {
        if kind == .diagnosis { diagnosis = name } else { reason = name }
    }

    func addItem(_ raw: String, _ kind: DLListKind) async {
        let value = raw.trimmingCharacters(in: .whitespaces)
        if value.isEmpty {
            toast = AL.t("value_cannot_be_empty")
            return
        }
        if !items(kind).contains(where: { $0.lowercased() == value.lowercased() }) {
            var custom = defaults.stringArray(forKey: customKey(kind)) ?? []
            custom.append(value)
            defaults.set(custom, forKey: customKey(kind))
            let body: [String: Any] = [
                "catalogType": catalogType(kind),
                "value": value,
                "clientUpdatedAtMillis": Int(Date().timeIntervalSince1970 * 1000)
            ]
            _ = try? await store.api.sendJSON("PUT", "/api/daily-log/catalogs", body)
            if let snap: DLSnapshot = await fetch("/api/daily-log") { catalogs = snap.catalogItems }
        }
        choose(value, kind)
    }

    func deleteItem(_ value: String, _ kind: DLListKind) async {
        var custom = defaults.stringArray(forKey: customKey(kind)) ?? []
        custom.removeAll { $0.lowercased() == value.lowercased() }
        defaults.set(custom, forKey: customKey(kind))
        if let item = catalogs.first(where: { $0.catalogType.uppercased() == catalogType(kind) && $0.value.lowercased() == value.lowercased() }) {
            _ = try? await store.api.send("DELETE", "/api/daily-log/catalogs/\(item.id)")
            catalogs.removeAll { $0.id == item.id }
        }
        objectWillChange.send()
    }

    // MARK: - Validation

    /// Daily total (both periods) must not go above `DLLimits.dailyMax` x norm for the current number of birds.
    private func dailyCap(_ metric: String) -> Double? {
        guard birdsK > 0, let n = dayNorm(metric) else { return nil }
        let ref = n.targetValue ?? n.warningMax
        guard let ref, ref > 0 else { return nil }
        return ref * birdsK * DLLimits.dailyMax
    }

    private func validateDaily(_ value: Double, other: Double, metric: String, unit: String, key: String) -> String? {
        guard value > 0, let cap = dailyCap(metric) else { return nil }
        if value + other > cap {
            return PX.f(key, DLNum.fmt(value + other), DLNum.fmt(cap.rounded()), unit)
        }
        return nil
    }

    private func validateWeight(_ value: Double?, dayMillis: Int) -> String? {
        guard let value, value > 0 else { return nil }
        let shown = DLNum.fmt(value)
        if value < 20 || value > 6000 { return AL.f("dl_err_weight_range", shown) }

        let n = dayNorm("weight")
        let lo = n?.warningMin
        let hi = n?.warningMax
        var target = n?.targetValue
        if target == nil, let lo, let hi { target = (lo + hi) / 2 }
        if let target, target > 0 {
            let allowedLo = target * DLLimits.weightMin
            let allowedHi = target * DLLimits.weightMax
            if value < allowedLo || value > allowedHi {
                return PX.f("p16_dl_weight_limit", shown, "\(DLNum.fmt(allowedLo.rounded()))–\(DLNum.fmt(allowedHi.rounded()))", DLNum.fmt(target.rounded()))
            }
        }

        let prev = flockLogs.filter { $0.weightG > 0 && $0.dateDayMillis < dayMillis }.max(by: { $0.dateDayMillis < $1.dateDayMillis })
        if let prev {
            let gap = max(1, Int((Double(dayMillis - prev.dateDayMillis) / 86_400_000).rounded()))
            let prevShown = DLNum.fmt(prev.weightG)
            let prevDate = DLDay.format(prev.date, "dd.MM")
            if value < prev.weightG * 0.8 { return AL.f("dl_err_weight_drop", shown, prevShown, prevDate) }
            let rate = prev.weightG < 300 ? 0.5 : 0.3
            if value > prev.weightG * (1 + rate * Double(gap)) { return AL.f("dl_err_weight_jump", shown, prevShown, prevDate) }
        }
        return nil
    }

    func validateHumidity(_ v: Double?) -> String? {
        guard let v else { return nil }
        return (v < 10 || v > 100) ? AL.t("dl_err_humidity") : nil
    }

    func validateTemperature(_ v: Double?) -> String? {
        guard let v else { return nil }
        return (v < 10 || v > 40) ? AL.t("dl_err_temp") : nil
    }

    func validateCo2(_ v: Double?) -> String? {
        guard let v else { return nil }
        return (v < 100 || v > 10000) ? AL.t("dl_err_co2") : nil
    }

    /// Immediate check when the user leaves a climate field.
    func checkClimate() {
        errors[.humidity] = validateHumidity(DLNum.parseDouble(humidity))
        errors[.temp] = validateTemperature(DLNum.parseDouble(temp))
        errors[.co2] = validateCo2(DLNum.parseDouble(co2))
    }

    private func fail(_ field: DLField, _ message: String, climate: Bool) {
        climateShown = climate
        errors = [field: message]
    }

    // MARK: - Confirm dialog

    var confirmEnabled: Bool {
        get { defaults.object(forKey: "dl.confirm_save") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "dl.confirm_save"); objectWillChange.send() }
    }

    private func askConfirm(lines: [DLConfirmLine], context: String) async -> Bool {
        confirmLines = lines
        confirmContext = context
        return await withCheckedContinuation { cont in
            confirmCont = cont
            showConfirm = true
        }
    }

    func answerConfirm(save: Bool, dontAsk: Bool) {
        showConfirm = false
        if save && dontAsk { confirmEnabled = false }
        confirmCont?.resume(returning: save)
        confirmCont = nil
    }

    // MARK: - Save (Android: onSaveClicked)

    func save() async {
        if busy { return }
        errors = [:]
        if DLDay.start(date) > DLDay.start(Date()) {
            toast = AL.t("dl_future_date_blocked")
            return
        }
        if house.isEmpty {
            toast = AL.t("select_house_number")
            return
        }
        guard let flock else {
            toast = AL.t("no_active_flock_for_this_house")
            return
        }
        if !isActive(flock) {
            toast = AL.t("daily_log_not_allowed_finished_flock")
            return
        }

        let tod = timeOfDay
        let dayMillis = DLDay.millis(date)
        let old = entry(flockLogs, day: date, tod: tod)
        let beforePlacement = isBeforePlacement
        let treatment = beforePlacement ? nil : saveTreatment(day: dayMillis)

        // Before the flock is placed only the climate is recorded.
        let weightV = beforePlacement ? 0 : (DLNum.parseDouble(weight) ?? old?.weightG ?? 0)
        let waterV = beforePlacement ? 0 : (DLNum.parseDouble(water) ?? old?.waterL ?? 0)
        let feedV = beforePlacement ? 0 : (DLNum.parseDouble(feed) ?? old?.feedKg ?? 0)
        let deadV = beforePlacement ? 0 : (DLNum.parseInt(dead) ?? old?.deadBirds ?? 0)
        let culledV = beforePlacement ? 0 : (DLNum.parseInt(culled) ?? old?.culledBirds ?? 0)
        let oldLosses = old?.losses ?? 0
        let delta = oldLosses - (deadV + culledV)
        let humidityIn = DLNum.parseDouble(humidity)
        let tempIn = DLNum.parseDouble(temp)
        let co2In = DLNum.parseDouble(co2)
        let usedV = beforePlacement ? 0 : (DLNum.parseDouble(actualUsed) ?? old?.actualMedicineUsed ?? 0)
        let diagnosisV = beforePlacement ? "" : diagnosis.trimmingCharacters(in: .whitespaces)
        let reasonV = beforePlacement ? "" : reason.trimmingCharacters(in: .whitespaces)
        let siloV = silo.trimmingCharacters(in: .whitespaces)

        if !isCompact, !beforePlacement, let message = validateWeight(DLNum.parseDouble(weight), dayMillis: dayMillis) {
            fail(.weight, message, climate: false)
            return
        }
        if feedV > 0 && siloV.isEmpty {
            fail(.silo, AL.t("select_silo_number_for_feed_consumption"), climate: false)
            return
        }
        if !isCompact || feedV > 0 {
            let otherFeed = otherPeriodValue({ $0.feedKg }) ?? 0
            if let m = validateDaily(DLNum.parseDouble(feed) ?? 0, other: otherFeed, metric: "feed", unit: AL.t("dl_unit_kg"), key: "p16_dl_feed_limit") {
                fail(.feed, m, climate: false)
                return
            }
        }
        let otherWater = otherPeriodValue({ $0.waterL }) ?? 0
        if let m = validateDaily(DLNum.parseDouble(water) ?? 0, other: otherWater, metric: "water", unit: AL.t("dl_unit_l"), key: "p16_dl_water_limit") {
            fail(.water, m, climate: false)
            return
        }
        if deadV < 0 || culledV < 0 {
            toast = AL.t("dead_culled_exceed_birds")
            return
        }
        if deadV > birdsBefore { fail(.dead, AL.t("dead_birds_exceed_birds"), climate: false); return }
        if culledV > birdsBefore { fail(.culled, AL.t("culled_birds_exceed_birds"), climate: false); return }
        if deadV + culledV > birdsBefore { fail(.culled, AL.t("dead_culled_exceed_birds"), climate: false); return }
        if let m = validateHumidity(humidityIn) { fail(.humidity, m, climate: true); return }
        if let m = validateTemperature(tempIn) { fail(.temp, m, climate: true); return }
        if let m = validateCo2(co2In) { fail(.co2, m, climate: true); return }

        // Feed must be available in the silo.
        if feedV > 0 {
            let inSilo = deliveries
                .filter { sameHouse($0.houseNumber, house) && $0.siloNo == siloV && $0.dateDayMillis <= dayMillis }
                .reduce(0) { $0 + $1.quantityKg }
            let consumed = logs
                .filter { sameHouse($0.houseNumber, house) && $0.siloNo == siloV && $0.dateDayMillis <= dayMillis }
                .reduce(0) { $0 + $1.feedKg }
            let available = max(0, inSilo - consumed + (old?.feedKg ?? 0))
            if available < feedV {
                let message = inSilo > 0
                    ? AL.f("feed_insufficient_with_available", available)
                    : AL.t("feed_not_registered_in_silo_new")
                errors = [.feed: message]
                feedDialog = message
                return
            }
        }

        // Review the entry before anything is written.
        if confirmEnabled {
            let ok = await askConfirm(
                lines: buildConfirmLines(weight: weightV, water: waterV, feed: feedV, silo: siloV, dead: deadV,
                                         diagnosis: diagnosisV, culled: culledV, reason: reasonV,
                                         humidity: humidityIn, temp: tempIn, co2: co2In,
                                         medicine: treatment?.medicineName ?? "", unit: treatment?.usedUnit ?? "", used: usedV),
                context: "\(AL.t("house")) \(house) · \(timeLabel(tod)) · \(DLDay.format(date, "dd.MM.yy"))")
            if !ok { return }
        }

        busy = true
        defer { busy = false }

        // Medicine stock (Android: pharmacy adjustment before the record is written).
        var pharmacyUpdate: (DLPharmacyItem, Double)?
        if let treatment, usedV > 0 {
            let candidates = pharmacy.filter { $0.medicineName == treatment.medicineName }
            guard let item = candidates.max(by: { ($0.dateDayMillis, $0.clientPharmacyId) < ($1.dateDayMillis, $1.clientPharmacyId) }) else {
                toast = AL.t("medicine_storage_error")
                return
            }
            let diff = usedV - (old?.actualMedicineUsed ?? 0)
            if diff > 0 && item.quantity < diff {
                toast = AL.t("medicine_storage_error")
                return
            }
            pharmacyUpdate = (item, item.quantity - diff)
        }

        let now = Int(Date().timeIntervalSince1970 * 1000)
        let logId = old?.clientLogId ?? now
        var record: [String: Any] = [
            "clientLogId": logId,
            "houseNumber": house,
            "flockNo": flock.flockNo,
            "dateDayMillis": old?.dateDayMillis ?? dayMillis,
            "timeOfDay": tod,
            "weightG": weightV,
            "waterL": waterV,
            "feedKg": feedV,
            "siloNo": siloV,
            "deadBirds": deadV,
            "diagnosis": diagnosisV,
            "culledBirds": culledV,
            "cullingReason": reasonV,
            "humidityPct": humidityIn ?? 0,
            "houseTempC": tempIn ?? 0,
            "co2Ppm": co2In ?? 0,
            "medicineName": treatment?.medicineName ?? "",
            "medicineUnit": treatment?.usedUnit ?? "",
            "actualMedicineUsed": usedV,
            "clientUpdatedAtMillis": max(now, (old?.clientUpdatedAtMillis ?? 0) + 1)
        ]
        if let treatment { record["activeTreatmentId"] = treatment.clientTreatmentId }

        do {
            try await store.api.sendJSON("PUT", "/api/daily-log/records", record)
        } catch {
            toast = AL.f("error_with_message", error.localizedDescription)
            return
        }

        var allSynced = true

        if delta != 0 {
            let body: [String: Any] = [
                "operationId": UUID().uuidString,
                "delta": delta,
                "reason": "DAILY_LOG",
                "source": "ANDROID"
            ]
            do {
                try await store.api.sendJSON("POST", "/api/v1/flock-states/\(flock.syncId)/adjustments", body)
            } catch { allSynced = false }
        }

        if !beforePlacement {
            let usage = feedUsage.first { sameHouse($0.houseNumber, house) && $0.dateDayMillis == (old?.dateDayMillis ?? dayMillis) && $0.timeOfDay == tod }
            let usageBody: [String: Any] = [
                "clientUsageId": usage?.clientUsageId ?? now,
                "houseNumber": house,
                "dateDayMillis": old?.dateDayMillis ?? dayMillis,
                "timeOfDay": tod,
                "usedKg": feedV,
                "clientUpdatedAtMillis": now
            ]
            do {
                try await store.api.sendJSON("PUT", "/api/storage/feed-usage", usageBody)
            } catch { allSynced = false }
        }

        if let (item, newQty) = pharmacyUpdate {
            do {
                try await store.api.sendJSON("PUT", "/api/storage/pharmacy", item.body(quantity: newQty, updatedAt: now))
            } catch { allSynced = false }
        }

        await refreshData()
        applySelection()
        toast = allSynced ? AL.f("saved_time_of_day", timeLabel(tod)) : AL.f("saved_time_of_day_sync_pending", timeLabel(tod))

        // The menu and the other screens read the same store.
        Task { await store.load() }
    }

    private func valueOrDash(_ v: Double) -> String { v > 0 ? DLNum.fmt(v) : "—" }

    private func buildConfirmLines(weight: Double, water: Double, feed: Double, silo: String, dead: Int,
                                   diagnosis: String, culled: Int, reason: String, humidity: Double?,
                                   temp: Double?, co2: Double?, medicine: String, unit: String, used: Double) -> [DLConfirmLine] {
        func suffix(_ d: DLDev?) -> String { d.map { "  \($0.text)" } ?? "" }
        func warn(_ d: DLDev?) -> Bool { d != nil && d!.text != "✓" && d!.level != 0 }

        var lines: [DLConfirmLine] = []
        let compact = isCompact
        if !compact {
            lines.append(DLConfirmLine(label: AL.t("weight_g"), value: valueOrDash(weight) + (weight > 0 ? suffix(devWeight) : ""), warn: weight > 0 && warn(devWeight)))
            lines.append(DLConfirmLine(label: AL.t("feed_kg"), value: valueOrDash(feed) + (feed > 0 ? suffix(devFeed) : ""), warn: feed > 0 && warn(devFeed)))
            lines.append(DLConfirmLine(label: AL.t("water_l"), value: valueOrDash(water) + (water > 0 ? suffix(devWater) : ""), warn: water > 0 && warn(devWater)))
            if feed > 0 && !silo.isEmpty {
                lines.append(DLConfirmLine(label: AL.t("silo_no"), value: silo, warn: false))
            }
        }
        lines.append(DLConfirmLine(label: AL.t("dead").trimmingCharacters(in: .whitespaces),
                                   value: String(dead) + (diagnosis.isEmpty ? "" : " · \(diagnosis)"),
                                   warn: dead > 0 && warn(devDead)))
        lines.append(DLConfirmLine(label: AL.t("culled").trimmingCharacters(in: .whitespaces),
                                   value: String(culled) + (reason.isEmpty ? "" : " · \(reason)"), warn: false))
        if temp != nil || humidity != nil || co2 != nil {
            lines.append(DLConfirmLine(label: AL.t("house_temp"), value: temp.map { DLNum.fmt($0) } ?? "—", warn: temp != nil && warn(devTemp)))
            lines.append(DLConfirmLine(label: AL.t("humidity_percent"), value: humidity.map { DLNum.fmt($0) } ?? "—", warn: humidity != nil && warn(devHumidity)))
            lines.append(DLConfirmLine(label: AL.t("co2_ppm"), value: co2.map { DLNum.fmt($0) } ?? "—", warn: co2 != nil && warn(devCo2)))
        }
        if !compact && !medicine.isEmpty && used > 0 {
            lines.append(DLConfirmLine(label: medicine, value: "\(DLNum.fmt(used)) \(unit)".trimmingCharacters(in: .whitespaces), warn: false))
        }
        return lines
    }
}


/// Hard limits of the daily log (the Android app allows up to +100 % of the norm; here +50 %).
enum DLLimits {
    static let weightMin = 0.6
    static let weightMax = 1.5
    static let dailyMax = 1.5
}
