import Foundation

// MARK: - Models (Android: ProductivityRow, WeightForecast, WeightUiAlert, OvRow, OvGoal, ChartPoint, CompareSnap)

enum ProdLevel { case good, warn, bad, neutral }

enum ProdMetric { case weight, gain, fcr, mortality, feed, water, waterFeed, density, pef }

enum ProdChartMetric: CaseIterable { case weight, gain, fcr, mortality, feed, water, waterFeed }

enum ProdSeverity { case normal, smallLag, lagging, critical }

struct ProdRow {
    let dateMillis: Int
    let day: Int
    let normWeight: Int
    let factWeight: Int

    var diff: Int { factWeight - normWeight }
    var date: String { ProdCalc.dmy(dateMillis) }
}

struct ProdForecast {
    let currentDay: Int
    let currentWeight: Int
    let avgDailyGain: Double
    let currentDeviation: Int
    let forecastAfter7Days: Int
    let normAfter7Days: Int?
}

struct ProdAlert {
    let severity: ProdSeverity
    let title: String
    let message: String
}

struct ProdOvRow: Identifiable {
    let metric: ProdMetric
    let fact: String
    let norm: String
    let diff: String
    let level: ProdLevel
    let dataDate: String
    let dataDay: Int
    let normToday: String?
    /// Plain-language reason why the value is missing, or comes from an earlier weighing.
    var note: String? = nil

    var id: Int {
        switch metric {
        case .weight: return 0
        case .gain: return 1
        case .fcr: return 2
        case .mortality: return 3
        case .feed: return 4
        case .water: return 5
        case .waterFeed: return 6
        case .density: return 7
        case .pef: return 8
        }
    }
}

struct ProdGoal: Equatable {
    var day: Int
    var weightG: Int
    var fcr: Double?
}

struct ProdOvGoal {
    let targetDay: Int
    let targetDate: String
    let weightGoal: Int
    let fcrGoal: Double?
    let weightNow: Int
    let weightNormNow: Int
    let fcrNow: Double?
    let fcrNormNow: Double?
    let forecastDay: Int?
    let forecastDate: String?
    let deltaDays: Int?
    let approximate: Bool
    let isCustom: Bool
}

struct ProdOverview {
    let rows: [ProdOvRow]
    let goal: ProdOvGoal?
    let forecast: ProdForecast?
}

struct ProdChartPoint {
    let day: Int
    let date: String
    let fact: Double
    let norm: Double?
    let warnMin: Double?
    let warnMax: Double?
}

struct ProdCompareSnap {
    let house: String
    let flockNo: Int
    let cross: String
    let day: Int
    let rows: [ProdRow]
    let weight: Int?
    let weightNorm: Int?
    let fcr: Double?
    let mortality: Double?
    let feedKg: Double?
    let pef: Double?
}

/// Everything one flock needs (the flock, its own records and sales, the house area, norm profiles).
struct ProdCtx {
    let flock: Flock
    let logs: [DLEntry]
    let sells: [SellRecord]
    let area: Double
    let profiles: [NormProfile]
}

// MARK: - Norm access (Android: ProductivityRepository + NormProfileRepository)

struct ProdNorms {
    let profile: NormProfile?

    init(profiles: [NormProfile], cross: String) {
        profile = NormEngine.effectiveProfile(profiles, cross: ProdCalc.crossName(cross))
    }

    func norm(_ metric: String, _ day: Int) -> DayNorm? {
        NormEngine.interpolate(profile, metric: metric, day: day)
    }

    /// Norm weight for the day, rounded; nil when the profile has none.
    func weight(_ day: Int) -> Int? {
        guard let target = norm("weight", day)?.targetValue, target.isFinite, target > 0 else { return nil }
        return Int(target.rounded())
    }

    func weightCurve(_ maxDay: Int) -> [Int?] {
        var out: [Int?] = []
        for day in 0...maxDay { out.append(weight(day)) }
        return out
    }

    func curve(_ metric: String, _ maxDay: Int) -> [DayNorm?] {
        var out: [DayNorm?] = []
        for day in 0...maxDay { out.append(norm(metric, day)) }
        return out
    }
}

// MARK: - Calculations (Android: ProductivityRepository / Overview / Charts / Compare calculators)

enum ProdCalc {
    static let maxDay = 90
    static let defaultTargetDay = 35
    static let dayMs = 86_400_000

    // MARK: dates and numbers

    static func parseMillis(_ raw: String) -> Int {
        guard let date = Days.parseDelivery(raw) else { return 0 }
        return DLDay.millis(date)
    }

    static func date(_ millis: Int) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000.0) }

    static func dmy(_ millis: Int) -> String { DLDay.format(date(millis), "dd.MM.yy") }

    static func dm(_ millis: Int) -> String { DLDay.format(date(millis), "dd.MM") }

    /// Whole calendar days between two local-midnight timestamps (never negative).
    static func dayDiff(from start: Int, to end: Int) -> Int {
        let days = (Double(end - start) / Double(dayMs)).rounded()
        return max(0, Int(days))
    }

    static func addDays(_ millis: Int, _ days: Int) -> Int {
        let base = date(millis)
        let moved = Calendar.current.date(byAdding: .day, value: days, to: base) ?? base
        return Int(moved.timeIntervalSince1970 * 1000)
    }

    static func cycleDay(_ deliveryDate: String) -> Int {
        guard let start = Days.parseDelivery(deliveryDate) else { return 0 }
        return max(0, Days.between(start, Date()))
    }

    static func shortDate(_ raw: String) -> String {
        let millis = parseMillis(raw)
        if millis <= 0 { return raw }
        return dm(millis)
    }

    static func fmt(_ value: Double, _ decimals: Int) -> String {
        String(format: "%.\(decimals)f", locale: Locale(identifier: AL.code), value)
    }

    static func signed(_ value: Double, _ decimals: Int) -> String {
        let text = fmt(abs(value), decimals)
        let zero = text.allSatisfy { $0 == "0" || $0 == "." || $0 == "," }
        let sign = zero ? "" : (value > 0 ? "+" : "\u{2212}")
        return sign + text
    }

    static func isInProduction(_ status: String) -> Bool {
        status.lowercased().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "-", with: "_") == "in_production"
    }

    static func crossName(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
            .joined(separator: " ")
        let key = cleaned.lowercased()
        switch key {
        case "arbon aces", "арбон ацес", "arbor acres plus": return "Arbor Acres"
        case "ross308", "ross 308": return "Ross 308"
        case "ross708", "ross 708": return "Ross 708"
        case "cobb500", "cobb 500": return "Cobb 500"
        case "cobb700", "cobb 700": return "Cobb 700"
        case "habbard", "hubbard": return "Hubbard"
        case "rustik gold", "rustic gold": return "Rustic Gold"
        case "freedomranger", "freedom ranger": return "Freedom Ranger"
        default: return cleaned
        }
    }

    static func normAt(_ curve: [DayNorm?], _ day: Int) -> DayNorm? {
        if day >= 0 && day < curve.count { return curve[day] }
        return nil
    }

    static func finite(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value
    }

    static func positive(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    // MARK: rows (buildRows)

    static func buildRows(_ ctx: ProdCtx, cross: String) -> [ProdRow] {
        let flock = ctx.flock
        let delivery = parseMillis(flock.deliveryDate)
        if delivery <= 0 { return [] }
        let norms = ProdNorms(profiles: ctx.profiles, cross: cross)

        var zeroRow: ProdRow?
        if flock.avgWeightGram > 0 {
            zeroRow = ProdRow(dateMillis: delivery, day: 0, normWeight: norms.weight(0) ?? 0,
                              factWeight: Int(flock.avgWeightGram))
        }

        let candidates = ctx.logs.enumerated().filter { $0.element.dateDayMillis >= delivery && $0.element.weightG > 0 }
        let sorted = candidates.sorted { a, b in
            if a.element.dateDayMillis != b.element.dateDayMillis { return a.element.dateDayMillis < b.element.dateDayMillis }
            let ea = a.element.timeOfDay.lowercased() == "evening" ? 1 : 0
            let eb = b.element.timeOfDay.lowercased() == "evening" ? 1 : 0
            if ea != eb { return ea < eb }
            return a.offset < b.offset
        }

        var lastOfDay: [Int: ProdRow] = [:]
        for item in sorted {
            let log = item.element
            let day = dayDiff(from: delivery, to: log.dateDayMillis)
            if day < 1 { continue }
            let fact = Int(log.weightG)
            if fact <= 0 { continue }
            lastOfDay[day] = ProdRow(dateMillis: log.dateDayMillis, day: day,
                                     normWeight: norms.weight(day) ?? 0, factWeight: fact)
        }
        let logRows = lastOfDay.values.sorted { $0.day < $1.day }

        var result: [ProdRow] = []
        if let zeroRow { result.append(zeroRow) }
        result.append(contentsOf: logRows)
        return result
    }

    // MARK: forecast and alert

    static func weightForecast(_ rows: [ProdRow], cross: String, profiles: [NormProfile]) -> ProdForecast? {
        if rows.isEmpty { return nil }
        let sortedRows = rows.sorted { $0.day < $1.day }
        guard let last = sortedRows.last else { return nil }
        let norms = ProdNorms(profiles: profiles, cross: cross)

        let currentWeight = last.factWeight
        let deviation = currentWeight - last.normWeight
        let normAfter7 = norms.weight(last.day + 7)

        var avgGain = 0.0
        if sortedRows.count >= 2 {
            let recent = Array(sortedRows.suffix(3))
            var gains: [Double] = []
            if recent.count >= 2 {
                for i in 1..<recent.count {
                    let dayDiff = recent[i].day - recent[i - 1].day
                    if dayDiff > 0 {
                        gains.append(Double(recent[i].factWeight - recent[i - 1].factWeight) / Double(dayDiff))
                    }
                }
            }
            if !gains.isEmpty { avgGain = gains.reduce(0, +) / Double(gains.count) }
        }

        let linear = currentWeight + Int(avgGain * 7)
        let normForecast: Int = normAfter7.map { $0 + deviation } ?? linear
        let forecast = Int(Double(normForecast) * 0.7 + Double(linear) * 0.3)

        return ProdForecast(currentDay: last.day, currentWeight: currentWeight, avgDailyGain: avgGain,
                            currentDeviation: deviation, forecastAfter7Days: forecast, normAfter7Days: normAfter7)
    }

    static func weightAlert(_ row: ProdRow, rows: [ProdRow]) -> ProdAlert {
        if row.diff >= 0 {
            return ProdAlert(severity: .normal, title: AL.t("alert_normal"), message: AL.t("alert_message_normal_positive"))
        }

        var lagPercent = 0
        if row.normWeight > 0 {
            lagPercent = max(0, Int(Double(row.normWeight - row.factWeight) * 100.0 / Double(row.normWeight)))
        }
        let matched = rows.min(by: { abs($0.normWeight - row.factWeight) < abs($1.normWeight - row.factWeight) })?.day ?? row.day
        let lagDays = max(0, row.day - matched)

        if lagPercent > 15 || lagDays > 2 {
            return ProdAlert(severity: .critical, title: AL.t("alert_critical"),
                             message: AL.f("alert_message_critical", lagPercent, lagDays))
        }
        if lagPercent >= 10 || lagDays >= 2 {
            return ProdAlert(severity: .lagging, title: AL.t("alert_lagging"),
                             message: AL.f("alert_message_lagging", lagPercent, lagDays))
        }
        if lagPercent >= 5 || lagDays >= 1 {
            return ProdAlert(severity: .smallLag, title: AL.t("alert_small_lag"),
                             message: AL.f("alert_message_small_lag", lagPercent, lagDays))
        }
        return ProdAlert(severity: .normal, title: AL.t("alert_normal"),
                         message: AL.f("alert_message_normal", lagPercent, lagDays))
    }

    // MARK: goal helpers

    static func lastGrowingDay(_ weightCurve: [Int?]) -> Int {
        var last = 0
        if weightCurve.count < 2 { return 0 }
        for d in 1..<weightCurve.count {
            if let a = weightCurve[d - 1], let b = weightCurve[d], b > a { last = d }
        }
        return last
    }

    static func defaultGoal(_ weightCurve: [Int?], _ fcrCurve: [DayNorm?]) -> ProdGoal? {
        let lastDay = lastGrowingDay(weightCurve)
        if lastDay <= 0 { return nil }
        let day = min(defaultTargetDay, lastDay)
        guard day < weightCurve.count, let weight = weightCurve[day] else { return nil }
        let fcr = positive(normAt(fcrCurve, day)?.targetValue)
        return ProdGoal(day: day, weightG: weight, fcr: fcr)
    }

    static func dayForWeight(_ weightCurve: [Int?], _ weight: Int) -> Int? {
        if weightCurve.count < 2 { return nil }
        for d in 1..<weightCurve.count {
            if let w = weightCurve[d], w >= weight { return d }
        }
        return nil
    }

    // MARK: totals

    private struct Totals {
        let dead: Int
        let culled: Int
        let feedKg: Double
        let waterL: Double
        let soldCount: Int
        let soldKg: Double
    }

    private static func totalsAt(_ ctx: ProdCtx, _ millis: Int) -> Totals {
        let l = ctx.logs.filter { $0.dateDayMillis <= millis }
        let s = ctx.sells.filter { $0.dateMillis <= millis + dayMs - 1 }
        return Totals(
            dead: l.reduce(0) { $0 + $1.deadBirds },
            culled: l.reduce(0) { $0 + $1.culledBirds },
            feedKg: l.reduce(0.0) { $0 + $1.feedKg },
            waterL: l.reduce(0.0) { $0 + $1.waterL },
            soldCount: s.reduce(0) { $0 + $1.soldCount },
            soldKg: s.reduce(0.0) { $0 + $1.totalWeightKg }
        )
    }

    private static func cumulative(_ curve: [DayNorm?], _ day: Int) -> Double? {
        if day < 1 { return nil }
        var sum = 0.0
        for d in 1...min(day, maxDay) {
            guard let v = normAt(curve, d)?.targetValue, v.isFinite else { return nil }
            sum += v
        }
        return sum
    }

    private static func statusLevel(_ s: NormStatus) -> ProdLevel {
        switch s {
        case .normal: return .good
        case .warning: return .warn
        case .critical: return .bad
        case .unknown: return .neutral
        }
    }

    private static func hasBounds(_ n: DayNorm) -> Bool {
        n.warningMin != nil || n.warningMax != nil || n.criticalMin != nil || n.criticalMax != nil
    }

    private static func absPctLevel(_ pct: Double, _ good: Double, _ warn: Double) -> ProdLevel {
        if abs(pct) <= good { return .good }
        if abs(pct) <= warn { return .warn }
        return .bad
    }

    // MARK: overview (ProductivityOverviewCalculator.build)

    static func overview(_ ctx: ProdCtx, rows: [ProdRow], cross: String,
                         severity: ProdSeverity?, storedGoal: ProdGoal?) -> ProdOverview {
        let flock = ctx.flock
        let logs = ctx.logs
        let delivery = parseMillis(flock.deliveryDate)
        let initial = flock.initialBirdCount
        let norms = ProdNorms(profiles: ctx.profiles, cross: cross)

        let weightCurve = norms.weightCurve(maxDay)
        let feedCurve = norms.curve("feed", maxDay)
        let waterCurve = norms.curve("water", maxDay)
        let fcrCurve = norms.curve("fcr", maxDay)
        let mortCurve = norms.curve("mortality", maxDay)

        func dayOf(_ millis: Int) -> Int { delivery <= 0 ? 0 : dayDiff(from: delivery, to: millis) }

        let last = rows.last
        let weightMillis = last?.dateMillis ?? 0
        let weightDay = last?.day ?? 0
        let weightDate = weightMillis > 0 ? dm(weightMillis) : "-"

        let lastLogMillis = logs.map { $0.dateDayMillis }.max() ?? 0
        let logDay = lastLogMillis > 0 ? dayOf(lastLogMillis) : 0
        let logDate = lastLogMillis > 0 ? dm(lastLogMillis) : "-"

        var out: [ProdOvRow] = []
        let dash = "\u{2014}"

        // FCR at one weighing, or why it cannot be calculated there.
        // Feed has to be logged on at least 70 % of the days up to that weighing.
        func fcrAt(_ r: ProdRow) -> (value: Double?, reason: String?) {
            let m = r.dateMillis
            if r.day < 1 || m <= 0 { return (nil, AL.t("fcr_why_no_weighing")) }
            let t = totalsAt(ctx, m)
            if t.feedKg <= 0 { return (nil, AL.t("fcr_why_no_feed")) }
            let liveBirds = max(0, initial - t.dead - t.culled - t.soldCount)
            let denom = Double(liveBirds) * (Double(r.factWeight) / 1000.0) + t.soldKg
            if denom <= 0 { return (nil, AL.t("fcr_why_no_birds")) }
            let feedDays = Set(logs.filter { $0.dateDayMillis <= m + 86_399_999 && $0.feedKg > 0 }.map { $0.dateDayMillis }).count
            if feedDays * 100 < (r.day + 1) * 70 {
                return (nil, AL.f("fcr_why_feed_gaps", feedDays, r.day + 1))
            }
            return (t.feedKg / denom, nil)
        }

        // The latest weighing at which FCR can be calculated; PEF uses the same one.
        var fcrNow: Double?
        var fcrNormNow: Double?
        var fcrNote: String?
        var pick: ProdRow?
        if let last, weightMillis > 0 {
            let lastCalc = fcrAt(last)
            fcrNote = lastCalc.reason
            if let v = lastCalc.value {
                fcrNow = v
                pick = last
            } else {
                for r in rows.reversed().dropFirst() {
                    let c = fcrAt(r)
                    if let v = c.value {
                        fcrNow = v
                        pick = r
                        fcrNote = AL.f("fcr_why_earlier", r.day)
                        break
                    }
                }
            }
        } else {
            fcrNote = AL.t("fcr_why_no_weighing")
        }
        let fcrMillis = pick?.dateMillis ?? weightMillis
        let fcrDay = pick?.day ?? weightDay
        let fcrDate = fcrMillis > 0 ? dm(fcrMillis) : weightDate
        if pick != nil {
            fcrNormNow = positive(normAt(fcrCurve, min(fcrDay, maxDay))?.targetValue)
        }

        // weight
        if let last {
            let pct: Double? = last.normWeight > 0 ? Double(last.diff) * 100.0 / Double(last.normWeight) : nil
            let diffText = last.normWeight > 0
                ? signed(Double(last.diff), 0) + " (" + signed(pct ?? 0, 0) + " %)"
                : dash
            var level: ProdLevel = .neutral
            if let severity {
                switch severity {
                case .normal: level = .good
                case .smallLag, .lagging: level = .warn
                case .critical: level = .bad
                }
            }
            out.append(ProdOvRow(metric: .weight, fact: String(last.factWeight),
                                 norm: last.normWeight > 0 ? String(last.normWeight) : dash,
                                 diff: diffText, level: last.normWeight > 0 ? level : .neutral,
                                 dataDate: weightDate, dataDay: weightDay, normToday: nil))
        } else {
            out.append(ProdOvRow(metric: .weight, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: "-", dataDay: -1, normToday: nil))
        }

        // average daily gain
        if let first = rows.first, let last, last.day > first.day {
            let days = Double(last.day - first.day)
            let gain = Double(last.factWeight - first.factWeight) / days
            var normGain: Double?
            if first.normWeight > 0 && last.normWeight > 0 {
                normGain = Double(last.normWeight - first.normWeight) / days
            }
            let diff: Double? = normGain.map { gain - $0 }
            var pct: Double?
            if let n = normGain, n > 0 { pct = (gain - n) * 100.0 / n }
            var level: ProdLevel = .neutral
            if let pct {
                if pct >= -5 { level = .good } else if pct >= -10 { level = .warn } else { level = .bad }
            }
            out.append(ProdOvRow(metric: .gain, fact: fmt(gain, 0),
                                 norm: normGain.map { fmt($0, 0) } ?? dash,
                                 diff: diff.map { signed($0, 0) } ?? dash,
                                 level: level, dataDate: weightDate, dataDay: weightDay,
                                 normToday: normGain.map { fmt($0, 0) }))
        } else {
            out.append(ProdOvRow(metric: .gain, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: weightDate, dataDay: weightDay, normToday: nil))
        }

        // FCR
        if let fcr = fcrNow {
            let norm = normAt(fcrCurve, min(fcrDay, maxDay))
            let target = positive(norm?.targetValue)
            var level: ProdLevel = .neutral
            if let norm, let target {
                if hasBounds(norm) {
                    level = statusLevel(NormEngine.classify(fcr, norm))
                } else {
                    let pct = (fcr - target) * 100.0 / target
                    if pct <= 2 { level = .good } else if pct <= 5 { level = .warn } else { level = .bad }
                }
            }
            out.append(ProdOvRow(metric: .fcr, fact: fmt(fcr, 2),
                                 norm: target.map { fmt($0, 2) } ?? dash,
                                 diff: target.map { signed(fcr - $0, 2) } ?? dash,
                                 level: level, dataDate: fcrDate, dataDay: fcrDay,
                                 normToday: target.map { fmt($0, 2) }, note: fcrNote))
        } else {
            out.append(ProdOvRow(metric: .fcr, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: weightDate, dataDay: weightDay, normToday: nil, note: fcrNote))
        }

        // log-dependent block (as of the last daily record)
        let tl: Totals? = lastLogMillis > 0 ? totalsAt(ctx, lastLogMillis) : nil
        let birdsFed = tl.map { max(0, initial - $0.dead - $0.culled) } ?? 0

        // mortality
        if let tl, initial > 0 {
            let pct = Double(tl.dead + tl.culled) * 100.0 / Double(initial)
            let norm = normAt(mortCurve, min(logDay, maxDay))
            let target = finite(norm?.targetValue)
            var level: ProdLevel = .neutral
            if let norm, let target {
                if hasBounds(norm) {
                    level = statusLevel(NormEngine.classify(pct, norm))
                } else if pct <= target {
                    level = .good
                } else if pct <= target * 1.2 {
                    level = .warn
                } else {
                    level = .bad
                }
            }
            out.append(ProdOvRow(metric: .mortality, fact: fmt(pct, 1),
                                 norm: target.map { "\u{2264} " + fmt($0, 1) } ?? dash,
                                 diff: target.map { signed(pct - $0, 1) } ?? dash,
                                 level: level, dataDate: logDate, dataDay: logDay,
                                 normToday: target.map { fmt($0, 1) }))
        } else {
            out.append(ProdOvRow(metric: .mortality, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: nil))
        }

        // feed and water per bird (cumulative)
        let normFeedKg: Double? = cumulative(feedCurve, logDay).map { $0 / 1000.0 }
        let normWaterL: Double? = cumulative(waterCurve, logDay).map { $0 / 1000.0 }

        if let tl, birdsFed > 0, tl.feedKg > 0 {
            let v = tl.feedKg / Double(birdsFed)
            var pct: Double?
            if let n = normFeedKg, n > 0 { pct = (v - n) * 100.0 / n }
            out.append(ProdOvRow(metric: .feed, fact: fmt(v, 2),
                                 norm: normFeedKg.map { fmt($0, 2) } ?? dash,
                                 diff: pct.map { signed($0, 0) + " %" } ?? dash,
                                 level: pct.map { absPctLevel($0, 5, 10) } ?? .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: normFeedKg.map { fmt($0, 2) }))
        } else {
            out.append(ProdOvRow(metric: .feed, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: nil))
        }

        if let tl, birdsFed > 0, tl.waterL > 0 {
            let v = tl.waterL / Double(birdsFed)
            var pct: Double?
            if let n = normWaterL, n > 0 { pct = (v - n) * 100.0 / n }
            out.append(ProdOvRow(metric: .water, fact: fmt(v, 2),
                                 norm: normWaterL.map { fmt($0, 2) } ?? dash,
                                 diff: pct.map { signed($0, 0) + " %" } ?? dash,
                                 level: pct.map { absPctLevel($0, 5, 10) } ?? .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: normWaterL.map { fmt($0, 2) }))
        } else {
            out.append(ProdOvRow(metric: .water, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: nil))
        }

        // water : feed
        if let tl, tl.feedKg > 0, tl.waterL > 0 {
            let v = tl.waterL / tl.feedKg
            var normV: Double?
            if let nf = normFeedKg, let nw = normWaterL, nf > 0 { normV = nw / nf }
            let pct: Double? = normV.map { (v - $0) * 100.0 / $0 }
            out.append(ProdOvRow(metric: .waterFeed, fact: fmt(v, 2),
                                 norm: normV.map { fmt($0, 2) } ?? dash,
                                 diff: pct.map { signed($0, 0) + " %" } ?? dash,
                                 level: pct.map { absPctLevel($0, 10, 20) } ?? .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: normV.map { fmt($0, 2) }))
        } else {
            out.append(ProdOvRow(metric: .waterFeed, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: logDate, dataDay: logDay, normToday: nil))
        }

        // density and PEF (as of the last weighing)
        if let last, weightMillis > 0 {
            let t = totalsAt(ctx, weightMillis)
            let liveBirds = max(0, initial - t.dead - t.culled - t.soldCount)
            let liveWeightKg = Double(liveBirds) * Double(last.factWeight) / 1000.0
            out.append(ProdOvRow(metric: .density,
                                 fact: (ctx.area > 0 && liveWeightKg > 0) ? fmt(liveWeightKg / ctx.area, 1) : dash,
                                 norm: dash, diff: dash, level: .neutral,
                                 dataDate: weightDate, dataDay: weightDay, normToday: nil))

            let livability = initial > 0 ? Double(initial - t.dead - t.culled) * 100.0 / Double(initial) : 0.0
            var pef: Double?
            var pefLivability = livability
            if let p = pick {
                let tp = totalsAt(ctx, p.dateMillis)
                pefLivability = initial > 0 ? Double(initial - tp.dead - tp.culled) * 100.0 / Double(initial) : 0.0
            }
            if let fcr = fcrNow, fcr > 0, fcrDay > 0, initial > 0, let p = pick {
                pef = pefLivability * (Double(p.factWeight) / 1000.0) / (Double(fcrDay) * fcr) * 100.0
            }
            // PEF norm from the cross norms of the same day
            let mortNormTarget = finite(normAt(mortCurve, min(fcrDay, maxDay))?.targetValue)
            var pefNorm: Double?
            if let fn = fcrNormNow, fn > 0, let p = pick, p.normWeight > 0, let mn = mortNormTarget, fcrDay > 0 {
                pefNorm = (100.0 - mn) * (Double(p.normWeight) / 1000.0) / (Double(fcrDay) * fn) * 100.0
            }
            var pefPct: Double?
            if let pef, let pefNorm, pefNorm > 0 { pefPct = (pef - pefNorm) * 100.0 / pefNorm }
            var pefLevel: ProdLevel = .neutral
            if let pefPct {
                if pefPct >= -5 { pefLevel = .good } else if pefPct >= -10 { pefLevel = .warn } else { pefLevel = .bad }
            }
            var pefDiff = dash
            if let pef, let pefNorm { pefDiff = signed(pef - pefNorm, 0) }
            out.append(ProdOvRow(metric: .pef,
                                 fact: pef.map { fmt($0, 0) } ?? dash,
                                 norm: pefNorm.map { fmt($0, 0) } ?? dash,
                                 diff: pefDiff, level: pefLevel,
                                 dataDate: pef != nil ? fcrDate : weightDate,
                                 dataDay: pef != nil ? fcrDay : weightDay,
                                 normToday: pefNorm.map { fmt($0, 0) },
                                 note: pef == nil ? fcrNote : nil))
        } else {
            out.append(ProdOvRow(metric: .density, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: "-", dataDay: -1, normToday: nil))
            out.append(ProdOvRow(metric: .pef, fact: dash, norm: dash, diff: dash, level: .neutral,
                                 dataDate: "-", dataDay: -1, normToday: nil))
        }

        // goal
        let fallback = defaultGoal(weightCurve, fcrCurve)
        let values: ProdGoal? = storedGoal ?? fallback
        var goal: ProdOvGoal?
        if let values, let last, delivery > 0 {
            let dev = last.factWeight - last.normWeight
            var forecastDay: Int?
            if last.day <= maxDay {
                for d in last.day...maxDay {
                    guard d < weightCurve.count, let w = weightCurve[d] else { continue }
                    if w + dev >= values.weightG {
                        forecastDay = d
                        break
                    }
                }
            }
            goal = ProdOvGoal(
                targetDay: values.day,
                targetDate: dm(addDays(delivery, values.day)),
                weightGoal: values.weightG,
                fcrGoal: values.fcr,
                weightNow: last.factWeight,
                weightNormNow: last.normWeight,
                fcrNow: fcrNow,
                fcrNormNow: fcrNormNow,
                forecastDay: forecastDay,
                forecastDate: forecastDay.map { dm(addDays(delivery, $0)) },
                deltaDays: forecastDay.map { $0 - values.day },
                approximate: rows.count < 3,
                isCustom: storedGoal != nil
            )
        } else if let values, delivery > 0 {
            goal = ProdOvGoal(
                targetDay: values.day, targetDate: dm(addDays(delivery, values.day)),
                weightGoal: values.weightG, fcrGoal: values.fcr,
                weightNow: 0, weightNormNow: 0, fcrNow: nil, fcrNormNow: nil,
                forecastDay: nil, forecastDate: nil, deltaDays: nil,
                approximate: true, isCustom: storedGoal != nil
            )
        }

        let forecast: ProdForecast? = rows.isEmpty ? nil : weightForecast(rows, cross: cross, profiles: ctx.profiles)
        return ProdOverview(rows: out, goal: goal, forecast: forecast)
    }

    // MARK: chart series (ProductivityChartCalculator.build)

    static func chartSeries(_ ctx: ProdCtx, rows: [ProdRow], cross: String) -> [ProdChartMetric: [ProdChartPoint]] {
        let delivery = parseMillis(ctx.flock.deliveryDate)
        if delivery <= 0 { return [:] }
        let logs = ctx.logs
        let sells = ctx.sells
        let initial = ctx.flock.initialBirdCount
        let norms = ProdNorms(profiles: ctx.profiles, cross: cross)

        let weightNorm = norms.curve("weight", maxDay)
        let feedCurve = norms.curve("feed", maxDay)
        let waterCurve = norms.curve("water", maxDay)
        let fcrCurve = norms.curve("fcr", maxDay)
        let mortCurve = norms.curve("mortality", maxDay)

        func dayOf(_ millis: Int) -> Int { dayDiff(from: delivery, to: millis) }
        func clamp(_ day: Int) -> Int { min(max(day, 0), maxDay) }

        var result: [ProdChartMetric: [ProdChartPoint]] = [:]

        // weight and gain
        result[.weight] = rows.map { r in
            let n = normAt(weightNorm, clamp(r.day))
            return ProdChartPoint(day: r.day, date: dm(r.dateMillis), fact: Double(r.factWeight),
                                  norm: r.normWeight > 0 ? Double(r.normWeight) : nil,
                                  warnMin: n?.warningMin, warnMax: n?.warningMax)
        }

        var gain: [ProdChartPoint] = []
        if rows.count >= 2 {
            for i in 1..<rows.count {
                let a = rows[i - 1]
                let b = rows[i]
                let days = b.day - a.day
                if days <= 0 { continue }
                var normGain: Double?
                if a.normWeight > 0 && b.normWeight > 0 {
                    normGain = Double(b.normWeight - a.normWeight) / Double(days)
                }
                gain.append(ProdChartPoint(day: b.day, date: dm(b.dateMillis),
                                           fact: Double(b.factWeight - a.factWeight) / Double(days),
                                           norm: normGain, warnMin: nil, warnMax: nil))
            }
        }
        result[.gain] = gain

        // per-day metrics from daily records
        var byDay: [Int: [DLEntry]] = [:]
        for log in logs { byDay[log.dateDayMillis, default: []].append(log) }

        var mort: [ProdChartPoint] = []
        var feed: [ProdChartPoint] = []
        var water: [ProdChartPoint] = []
        var ratio: [ProdChartPoint] = []

        for millis in byDay.keys.sorted() {
            let dayLogs = byDay[millis] ?? []
            let day = dayOf(millis)
            let upTo = logs.filter { $0.dateDayMillis <= millis }
            let lost = upTo.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
            let sold = sells.filter { $0.dateMillis <= millis + dayMs - 1 }.reduce(0) { $0 + $1.soldCount }
            let alive = max(0, initial - lost - sold)
            let label = dm(millis)
            let dayFeed = dayLogs.reduce(0.0) { $0 + $1.feedKg }
            let dayWater = dayLogs.reduce(0.0) { $0 + $1.waterL }

            if initial > 0 {
                let n = normAt(mortCurve, clamp(day))
                mort.append(ProdChartPoint(day: day, date: label, fact: Double(lost) * 100.0 / Double(initial),
                                           norm: finite(n?.targetValue), warnMin: n?.warningMin, warnMax: n?.warningMax))
            }
            if alive > 0 && dayFeed > 0 {
                let n = normAt(feedCurve, clamp(day))
                feed.append(ProdChartPoint(day: day, date: label, fact: dayFeed * 1000.0 / Double(alive),
                                           norm: positive(n?.targetValue), warnMin: n?.warningMin, warnMax: n?.warningMax))
            }
            if alive > 0 && dayWater > 0 {
                let n = normAt(waterCurve, clamp(day))
                water.append(ProdChartPoint(day: day, date: label, fact: dayWater * 1000.0 / Double(alive),
                                            norm: positive(n?.targetValue), warnMin: n?.warningMin, warnMax: n?.warningMax))
            }
            if dayFeed > 0 && dayWater > 0 {
                let nf = normAt(feedCurve, clamp(day))?.targetValue
                let nw = normAt(waterCurve, clamp(day))?.targetValue
                var normRatio: Double?
                if let nf, let nw, nf > 0, nw > 0 { normRatio = nw / nf }
                ratio.append(ProdChartPoint(day: day, date: label, fact: dayWater / dayFeed,
                                            norm: normRatio, warnMin: nil, warnMax: nil))
            }
        }
        result[.mortality] = mort
        result[.feed] = feed
        result[.water] = water
        result[.waterFeed] = ratio

        // FCR at each weighing
        var fcrPoints: [ProdChartPoint] = []
        for r in rows {
            if r.day < 1 { continue }
            let millis = r.dateMillis
            if millis <= 0 { continue }
            let upTo = logs.filter { $0.dateDayMillis <= millis }
            let soldRows = sells.filter { $0.dateMillis <= millis + dayMs - 1 }
            let feedKg = upTo.reduce(0.0) { $0 + $1.feedKg }
            let lost = upTo.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
            let soldCount = soldRows.reduce(0) { $0 + $1.soldCount }
            let soldKg = soldRows.reduce(0.0) { $0 + $1.totalWeightKg }
            let live = max(0, initial - lost - soldCount)
            let denom = Double(live) * Double(r.factWeight) / 1000.0 + soldKg
            if feedKg <= 0 || denom <= 0 { continue }
            // Same rule as on the overview and on the server: feed must be logged on 70% of the days so far.
            let feedDays = Set(logs.filter { $0.dateDayMillis <= millis + 86_399_999 && $0.feedKg > 0 }.map { $0.dateDayMillis }).count
            if feedDays * 100 < (r.day + 1) * 70 { continue }
            let n = normAt(fcrCurve, clamp(r.day))
            fcrPoints.append(ProdChartPoint(day: r.day, date: dm(millis), fact: feedKg / denom,
                                            norm: positive(n?.targetValue), warnMin: n?.warningMin, warnMax: n?.warningMax))
        }
        result[.fcr] = fcrPoints
        return result
    }

    // MARK: compare snapshot (ProductivityCompareCalculator.snapshot)

    static func snapshot(_ ctx: ProdCtx, atDay: Int?) -> ProdCompareSnap {
        let flock = ctx.flock
        let delivery = parseMillis(flock.deliveryDate)
        let logs = ctx.logs
        let sells = ctx.sells
        let rowsAll = buildRows(ctx, cross: flock.cross)
        let initial = flock.initialBirdCount

        func dayOf(_ millis: Int) -> Int { delivery <= 0 ? 0 : dayDiff(from: delivery, to: millis) }

        let lastLogDay = logs.map { dayOf($0.dateDayMillis) }.max() ?? 0
        let lastRowDay = rowsAll.map { $0.day }.max() ?? 0
        let day = atDay ?? max(lastLogDay, lastRowDay)

        let rows = rowsAll.filter { $0.day <= day }
        let limit = addDays(delivery, day) + dayMs - 1
        let logsUp = logs.filter { $0.dateDayMillis <= limit }
        let lost = logsUp.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
        let feedKg = logsUp.reduce(0.0) { $0 + $1.feedKg }
        let birdsFed = max(0, initial - lost)

        let mortality: Double? = (initial > 0 && !logsUp.isEmpty) ? Double(lost) * 100.0 / Double(initial) : nil
        let feedPerBird: Double? = (birdsFed > 0 && feedKg > 0) ? feedKg / Double(birdsFed) : nil

        let last = rows.last
        var fcr: Double?
        var pef: Double?
        if let last, last.dateMillis > 0 {
            let wMillis = last.dateMillis
            let lUp = logs.filter { $0.dateDayMillis <= wMillis }
            let sUp = sells.filter { $0.dateMillis <= wMillis + dayMs - 1 }
            let feed = lUp.reduce(0.0) { $0 + $1.feedKg }
            let lostW = lUp.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
            let soldCount = sUp.reduce(0) { $0 + $1.soldCount }
            let soldKg = sUp.reduce(0.0) { $0 + $1.totalWeightKg }
            let live = max(0, initial - lostW - soldCount)
            let denom = Double(live) * Double(last.factWeight) / 1000.0 + soldKg
            // Same rule as on the overview and on the server: feed must be logged on 70% of the days.
            let feedDays = Set(logs.filter { $0.dateDayMillis <= wMillis + 86_399_999 && $0.feedKg > 0 }.map { $0.dateDayMillis }).count
            let covered = feedDays * 100 >= (last.day + 1) * 70
            if feed > 0 && denom > 0 && covered {
                let value = feed / denom
                fcr = value
                if last.day > 0 && initial > 0 {
                    let livability = Double(initial - lostW) * 100.0 / Double(initial)
                    pef = livability * (Double(last.factWeight) / 1000.0) / (Double(last.day) * value) * 100.0
                }
            }
        }

        return ProdCompareSnap(
            house: flock.house, flockNo: flock.flockNo, cross: flock.cross, day: day, rows: rows,
            weight: last?.factWeight,
            weightNorm: (last != nil && last!.normWeight > 0) ? last!.normWeight : nil,
            fcr: fcr, mortality: mortality, feedKg: feedPerBird, pef: pef
        )
    }
}

// MARK: - All data one Productivity screen needs

struct ProdBundle {
    var flocks: [Flock] = []
    var logs: [DLEntry] = []
    var sells: [SellRecord] = []
    var profiles: [NormProfile] = []
    var houses: [House] = []
    var loaded = false

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> ProdBundle {
        async let flockList: [Flock]? = fetch(api, "/api/v1/flock-states?includeDeleted=false")
        async let daily: DLSnapshot? = fetch(api, "/api/daily-log")
        async let sellList: [SellRecord]? = fetch(api, "/api/sells")
        async let norms: [NormProfile]? = fetch(api, "/api/norm-profiles")
        async let houseList: HousesResponse? = fetch(api, "/api/houses")

        var bundle = ProdBundle()
        bundle.flocks = ((await flockList) ?? []).filter { !$0.deleted }
        bundle.logs = (await daily)?.logs ?? []
        bundle.sells = (await sellList) ?? []
        bundle.profiles = (await norms) ?? []
        bundle.houses = ((await houseList)?.houses ?? []).filter { !$0.deleted }
        bundle.loaded = true
        return bundle
    }

    func ctx(_ flock: Flock) -> ProdCtx {
        let logs = self.logs.filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo }
        let sells = self.sells.filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo }
        let area = houses.first(where: { sameHouse($0.houseNumber, flock.house) })?.areaM2 ?? 0
        return ProdCtx(flock: flock, logs: logs, sells: sells, area: area, profiles: profiles)
    }

    /// One card per house + flock number (the newest record wins).
    var latestFlocks: [Flock] {
        var map: [String: Flock] = [:]
        var order: [String] = []
        for f in flocks {
            let key = f.house.lowercased() + "#" + String(f.flockNo)
            if map[key] == nil { order.append(key) }
            map[key] = f
        }
        return order.compactMap { map[$0] }
    }

    func flock(house: String, flockNo: Int) -> Flock? {
        latestFlocks.first(where: { sameHouse($0.house, house) && $0.flockNo == flockNo })
    }
}

// MARK: - Goal storage (Android: ProductivityGoalStore) and sync with the server (FlockGoalSync)

struct ProdGoalEntry {
    var goal: ProdGoal?
    var updatedAt: Int
    var pending: Bool
}

enum ProdGoalStore {
    private static func keys(_ uid: String, _ flock: Flock) -> [String] {
        let legacy = "u\(uid):\(flock.house)#\(flock.flockNo)"
        let sync = flock.syncId.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = sync.isEmpty ? [legacy] : ["u\(uid):\(sync)", legacy]
        return all.map { "bfm.prodGoal." + $0 }
    }

    private static func parse(_ raw: String) -> ProdGoalEntry? {
        let p = raw.components(separatedBy: "|")
        if raw.hasPrefix("v2|") {
            if p.count < 5 { return nil }
            let updatedAt = Int(p[1]) ?? 0
            let pending = p[2] == "1"
            if p[3] == "D" { return ProdGoalEntry(goal: nil, updatedAt: updatedAt, pending: pending) }
            guard let day = Int(p[3]), let weight = Int(p[4]) else { return nil }
            let fcr: Double? = p.count > 5 ? Double(p[5]) : nil
            return ProdGoalEntry(goal: ProdGoal(day: day, weightG: weight, fcr: fcr), updatedAt: updatedAt, pending: pending)
        }
        if p.count < 2 { return nil }
        guard let day = Int(p[0]), let weight = Int(p[1]) else { return nil }
        let fcr: Double? = p.count > 2 ? Double(p[2]) : nil
        return ProdGoalEntry(goal: ProdGoal(day: day, weightG: weight, fcr: fcr), updatedAt: 0, pending: false)
    }

    private static func encode(_ goal: ProdGoal?, _ updatedAt: Int, _ pending: Bool) -> String {
        let flag = pending ? "1" : "0"
        guard let goal else { return "v2|\(updatedAt)|\(flag)|D|0|" }
        let fcr = goal.fcr.map { "\($0)" } ?? ""
        return "v2|\(updatedAt)|\(flag)|\(goal.day)|\(goal.weightG)|\(fcr)"
    }

    static func entry(_ uid: String, _ flock: Flock) -> ProdGoalEntry? {
        for key in keys(uid, flock) {
            if let raw = UserDefaults.standard.string(forKey: key), let entry = parse(raw) { return entry }
        }
        return nil
    }

    static func get(_ uid: String, _ flock: Flock) -> ProdGoal? { entry(uid, flock)?.goal }

    private static func write(_ uid: String, _ flock: Flock, _ raw: String) {
        for key in keys(uid, flock) { UserDefaults.standard.set(raw, forKey: key) }
    }

    static func nowMillis() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    static func save(_ uid: String, _ flock: Flock, _ goal: ProdGoal) {
        write(uid, flock, encode(goal, nowMillis(), true))
    }

    static func clear(_ uid: String, _ flock: Flock) {
        write(uid, flock, encode(nil, nowMillis(), true))
    }

    static func putSynced(_ uid: String, _ flock: Flock, _ goal: ProdGoal?, _ updatedAt: Int) {
        write(uid, flock, encode(goal, updatedAt, false))
    }
}

struct ProdGoalDto: Decodable {
    let flockSyncId: String
    let targetDay: Int
    let targetWeightG: Int
    let targetFcr: Double?
    let deleted: Bool
    let clientUpdatedAtMillis: Int

    enum CodingKeys: String, CodingKey {
        case flockSyncId, targetDay, targetWeightG, targetFcr, deleted, clientUpdatedAtMillis
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        flockSyncId = c.str(.flockSyncId)
        targetDay = c.int(.targetDay)
        targetWeightG = c.int(.targetWeightG)
        targetFcr = (try? c.decodeIfPresent(Double.self, forKey: .targetFcr)) ?? nil
        deleted = c.flag(.deleted)
        clientUpdatedAtMillis = c.exactInt(.clientUpdatedAtMillis)
    }
}

/// The goal is shared between the phone, the server and the website: the last change wins.
enum ProdGoalSync {
    /// Network errors never break the screen; the goal stays local and is sent next time.
    static func syncQuietly(_ api: ApiClient, uid: String, flock: Flock) async {
        do { try await sync(api, uid: uid, flock: flock) } catch {}
    }

    private static func sync(_ api: ApiClient, uid: String, flock: Flock) async throws {
        let syncId = flock.syncId.trimmingCharacters(in: .whitespacesAndNewlines)
        if syncId.isEmpty { return }

        let all: [ProdGoalDto] = try await api.get("/api/v1/flock-goals")
        let server = all.first(where: { $0.flockSyncId == syncId })
        let local = ProdGoalStore.entry(uid, flock)

        guard let local else {
            if let server { adopt(uid, flock, server) }
            return
        }
        guard let server else {
            if local.goal != nil { try await push(api, uid, flock, syncId, local) }
            return
        }
        if server.clientUpdatedAtMillis > local.updatedAt {
            adopt(uid, flock, server)
        } else if local.pending {
            try await push(api, uid, flock, syncId, local)
        }
    }

    private static func adopt(_ uid: String, _ flock: Flock, _ server: ProdGoalDto) {
        let goal: ProdGoal? = server.deleted ? nil
            : ProdGoal(day: server.targetDay, weightG: server.targetWeightG, fcr: server.targetFcr)
        ProdGoalStore.putSynced(uid, flock, goal, server.clientUpdatedAtMillis)
    }

    private static func push(_ api: ApiClient, _ uid: String, _ flock: Flock, _ syncId: String,
                             _ local: ProdGoalEntry) async throws {
        let millis = local.updatedAt > 0 ? local.updatedAt : ProdGoalStore.nowMillis()
        let path = "/api/v1/flock-goals/\(syncId)"

        guard let goal = local.goal else {
            let data = try await api.send("DELETE", path + "?clientUpdatedAtMillis=\(millis)")
            if let body = try? JSONDecoder().decode(ProdGoalDto.self, from: data), body.clientUpdatedAtMillis > millis {
                adopt(uid, flock, body)
            } else {
                ProdGoalStore.putSynced(uid, flock, nil, millis)
            }
            return
        }

        var payload: [String: Any] = [
            "targetDay": goal.day,
            "targetWeightG": goal.weightG,
            "clientUpdatedAtMillis": millis
        ]
        payload["targetFcr"] = goal.fcr ?? NSNull()
        let data = try await api.sendJSON("PUT", path, payload)
        let saved = try JSONDecoder().decode(ProdGoalDto.self, from: data)
        // a newer goal from the website wins
        if saved.clientUpdatedAtMillis > millis {
            adopt(uid, flock, saved)
        } else {
            ProdGoalStore.putSynced(uid, flock, goal, millis)
        }
    }
}
