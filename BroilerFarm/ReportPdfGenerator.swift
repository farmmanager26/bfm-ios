import Foundation
import UIKit
import SwiftUI
import PDFKit

// MARK: - Input (Android: the DAO reads at the top of ReportPdfGenerator.generate)

struct ReportInput {
    var flock: Flock
    var house: House?
    var logs: [DLEntry]
    var sells: [SellRecord]
    var disinfection: [DisRecord]
    var treatments: [MedTreatment]
    var feedIncome: [StFeed]
    var profile: NormProfile?
    var farmName: String
}

enum ReportData {
    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient, flock: Flock, farmName: String) async -> ReportInput {
        async let prodTask = ProdBundle.load(api)
        async let disTask: [DisRecord]? = fetch(api, "/api/disinfection/records")
        async let medTask: [MedTreatment]? = fetch(api, "/api/medicine/treatments")
        async let storageTask: StSnapshot? = fetch(api, "/api/storage")

        let prod = await prodTask
        let dis = (await disTask) ?? []
        let meds = (await medTask) ?? []
        let storage = await storageTask

        let current = prod.flock(house: flock.house, flockNo: flock.flockNo) ?? flock
        let logs = prod.logs.filter { sameHouse($0.houseNumber, current.house) && $0.flockNo == current.flockNo }
        let sells = prod.sells.filter { sameHouse($0.houseNumber, current.house) && $0.flockNo == current.flockNo }
        let disinfection = dis.filter { sameHouse($0.houseNumber, current.house) && $0.flockNo == current.flockNo }
        let treatments = meds.filter { sameHouse($0.houseNumber, current.house) && ($0.flockNo == nil || $0.flockNo == current.flockNo) }
        let feed = (storage?.feed ?? [])
            .filter { sameHouse($0.houseNumber, current.house) }
            .sorted { $0.dateDayMillis < $1.dateDayMillis }
        let house = prod.houses.first(where: { sameHouse($0.houseNumber, current.house) })
        let profile = NormEngine.effectiveProfile(prod.profiles, cross: current.cross)

        return ReportInput(flock: current, house: house, logs: logs, sells: sells, disinfection: disinfection,
                           treatments: treatments, feedIncome: feed, profile: profile, farmName: farmName)
    }
}

// MARK: - Generator

enum ReportPdfGenerator {
    /// Renders twice: the first pass counts the pages, the second one prints "n / total" on every page.
    static func generate(_ input: ReportInput) -> URL? {
        let first = render(input, total: nil)
        let result = render(input, total: first.pages)
        let name = "report_\(safeName(input.flock.house))_\(input.flock.flockNo)_\(Int(Date().timeIntervalSince1970 * 1000)).pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try result.data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private static func safeName(_ raw: String) -> String {
        let allowed = raw.unicodeScalars.map { s -> Character in
            (CharacterSet.alphanumerics.contains(s) || s == "-" || s == "_") ? Character(s) : "_"
        }
        let text = String(allowed)
        return text.isEmpty ? "house" : text
    }

    private static func render(_ input: ReportInput, total: Int?) -> (data: Data, pages: Int) {
        let bounds = CGRect(x: 0, y: 0, width: PDFWriter.pageW, height: PDFWriter.pageH)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Broiler Farm Manager report"]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        var pages = 0
        let data = renderer.pdfData { ctx in
            let writer = PDFWriter(ctx: ctx, total: total)
            let builder = ReportBuilder(input, writer)
            builder.build()
            pages = writer.pageNo
        }
        return (data, pages)
    }
}

// MARK: - Report content

private enum RTol { case lowerBetter, higherBetter, near }

private struct RKeyRow {
    var label: String
    var actual: String
    var norm: String
    var deviation: String
    var status: RInd
    var isSub = false
}

private struct RLoggedDay {
    var day: Int
    var feedKg: Double
    var waterL: Double
}

private struct RAlert {
    var text: String
    var danger: Bool
}

private struct RReason {
    var name: String
    var count: Int
    var percent: Double
    var color: UIColor
}

private final class ReportBuilder {
    let inp: ReportInput
    let w: PDFWriter
    let flock: Flock
    let profile: NormProfile?
    let logs: [DLEntry]
    let sells: [SellRecord]

    let font9 = UIFont.systemFont(ofSize: 9)
    let font11 = UIFont.systemFont(ofSize: 11)
    let bold9 = UIFont.systemFont(ofSize: 9, weight: .bold)

    init(_ input: ReportInput, _ writer: PDFWriter) {
        inp = input
        w = writer
        flock = input.flock
        profile = input.profile
        var indexed: [(Int, DLEntry)] = []
        for (i, l) in input.logs.enumerated() { indexed.append((i, l)) }
        indexed.sort { a, b in
            if a.1.dateDayMillis != b.1.dateDayMillis { return a.1.dateDayMillis < b.1.dateDayMillis }
            let ra = a.1.timeOfDay == "evening" ? 1 : 0
            let rb = b.1.timeOfDay == "evening" ? 1 : 0
            if ra != rb { return ra < rb }
            return a.0 < b.0
        }
        logs = indexed.map { $0.1 }
        sells = input.sells
    }

    // MARK: date helpers (Android: calculateGrowDayFor, endOfDay, liveOn)

    var deliveryStart: Int? {
        let ms = ProdCalc.parseMillis(flock.deliveryDate)
        return ms > 0 ? ms : nil
    }

    func growDayFor(_ millis: Int) -> Int {
        guard let start = deliveryStart else { return 0 }
        return max(0, FO.daysBetween(FO.dayStart(start), FO.dayStart(millis)))
    }

    func growDayNow() -> Int {
        guard let start = deliveryStart else { return 0 }
        return max(0, FO.daysBetween(FO.dayStart(start), FO.todayStart()))
    }

    func endOfDay(_ millis: Int) -> Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: ProdCalc.date(millis))
        let next = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return Int(next.timeIntervalSince1970 * 1000) - 1
    }

    func dayNorm(_ metric: String, _ day: Int) -> DayNorm? {
        NormEngine.interpolate(profile, metric: metric, day: day)
    }

    func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    func isBadTemp(_ v: Double) -> Bool { v > 0 && (v < 30.0 || v > 33.0) }
    func isBadHumidity(_ v: Double) -> Bool { v > 0 && (v < 50.0 || v > 70.0) }
    func isBadCo2(_ v: Double) -> Bool { v > 0 && v > 3000.0 }

    func tempBad(_ log: DLEntry, _ day: Int) -> Bool {
        guard log.houseTempC > 0 else { return false }
        if let t = dayNorm("temperature", day)?.targetValue { return abs(log.houseTempC - t) > 2.0 }
        return isBadTemp(log.houseTempC)
    }

    func humidityBad(_ log: DLEntry, _ day: Int) -> Bool {
        guard log.humidityPct > 0 else { return false }
        if let t = dayNorm("humidity", day)?.targetValue { return abs(log.humidityPct - t) > 10.0 }
        return isBadHumidity(log.humidityPct)
    }

    func co2Bad(_ log: DLEntry, _ day: Int) -> Bool {
        guard log.co2Ppm > 0 else { return false }
        if let t = dayNorm("co2", day)?.targetValue { return log.co2Ppm > t * 1.25 }
        return isBadCo2(log.co2Ppm)
    }

    // MARK: totals

    var initialBirds = 0
    var totalDead = 0
    var totalCulled = 0
    var totalFeed = 0.0
    var totalWater = 0.0
    var totalSold = 0
    var soldWeight = 0.0
    var liveLeft = 0

    func liveOn(_ day: Int) -> Int {
        guard let start = deliveryStart else { return liveLeft }
        let limit = endOfDay(ProdCalc.addDays(start, day))
        var lost = 0
        for l in logs where l.dateDayMillis <= limit { lost += l.deadBirds + l.culledBirds }
        var sold = 0
        for s in sells where s.dateMillis <= limit { sold += s.soldCount }
        return max(0, initialBirds - lost - sold)
    }

    func lossAbove(_ dayMillis: Int) -> Bool {
        var losses = 0
        for l in logs where l.dateDayMillis == dayMillis { losses += l.deadBirds + l.culledBirds }
        if losses <= 0 || initialBirds <= 0 { return false }
        let day = growDayFor(dayMillis)
        return Double(losses) * 100.0 / Double(initialBirds) > HLegacy.forDay(day).mortality
    }

    // MARK: status

    func scaledNorm(_ norm: DayNorm, _ target: Double) -> DayNorm? {
        guard let base = norm.targetValue, base > 0 else { return nil }
        return norm.scaled(target / base).withTarget(target)
    }

    func evaluate(_ actual: Double?, _ target: Double?, _ userNorm: DayNorm?, _ tol: RTol,
                  _ okPct: Double = 10, _ warnPct: Double = 25) -> RInd {
        guard let actual, actual.isFinite, let target, target.isFinite else { return .na }
        if target <= 0 { return actual <= 0 ? .ok : .warn }

        if let un = userNorm, let scaled = scaledNorm(un, target) {
            let hasLimits = scaled.warningMin != nil || scaled.warningMax != nil
                || scaled.criticalMin != nil || scaled.criticalMax != nil
            if hasLimits {
                switch NormEngine.classify(actual, scaled) {
                case .normal: return .ok
                case .warning: return .warn
                case .critical: return .bad
                case .unknown: return .na
                }
            }
        }

        let dev = (actual - target) / target * 100.0
        switch tol {
        case .lowerBetter:
            if dev <= okPct { return .ok }
            return dev <= warnPct ? .warn : .bad
        case .higherBetter:
            if dev >= -okPct { return .ok }
            return dev >= -warnPct ? .warn : .bad
        case .near:
            if abs(dev) <= okPct { return .ok }
            return abs(dev) <= warnPct ? .warn : .bad
        }
    }

    func deviationText(_ actual: Double?, _ target: Double?) -> String {
        guard let actual, let target, actual.isFinite, target.isFinite, target > 0 else { return "" }
        let dev = Rpt.round0((actual - target) / target * 100.0)
        if dev > 0 { return "+\(dev)%" }
        if dev < 0 { return "\u{2212}\(-dev)%" }
        return "0%"
    }

    // MARK: build

    func build() {
        initialBirds = flock.initialBirdCount > 0 ? flock.initialBirdCount : flock.currentBirdCount
        totalDead = logs.reduce(0) { $0 + $1.deadBirds }
        totalCulled = logs.reduce(0) { $0 + $1.culledBirds }
        totalFeed = logs.reduce(0.0) { $0 + $1.feedKg }
        totalWater = logs.reduce(0.0) { $0 + $1.waterL }
        totalSold = sells.reduce(0) { $0 + $1.soldCount }
        soldWeight = sells.reduce(0.0) { $0 + $1.totalWeightKg }
        liveLeft = max(0, initialBirds - totalDead - totalCulled - totalSold)

        let area = inp.house?.areaM2 ?? 0.0
        let growDay = growDayNow()

        var latestAvgWeightKg = flock.avgWeightGram / 1000.0
        if let lastW = logs.last(where: { $0.weightG > 0 }) { latestAvgWeightKg = lastW.weightG / 1000.0 }

        let liveWeightKg = latestAvgWeightKg > 0 ? latestAvgWeightKg * Double(liveLeft) : 0.0
        let estimatedLiveWeightKg = liveWeightKg + soldWeight

        var dayKeys = Set<Int>()
        for l in logs { dayKeys.insert(l.dateDayMillis) }
        let sortedDayKeys = dayKeys.sorted()
        let loggedDays = sortedDayKeys.count
        let isFinished = flock.status.trimmingCharacters(in: .whitespaces).lowercased() == "finished"
        let lastLogGrowDay = logs.last.map { growDayFor($0.dateDayMillis) } ?? 0
        let periodDays = max(loggedDays, (isFinished ? lastLogGrowDay : growDay) + 1)
        let missingDays = max(0, periodDays - loggedDays)

        var feedByDay: [Int: Double] = [:]
        var waterByDay: [Int: Double] = [:]
        for l in logs {
            feedByDay[l.dateDayMillis, default: 0] += l.feedKg
            waterByDay[l.dateDayMillis, default: 0] += l.waterL
        }
        let feedDays = feedByDay.values.filter { $0 > 0 }.count
        let waterDays = waterByDay.values.filter { $0 > 0 }.count
        let feedDataComplete = periodDays > 0 && feedDays * 100 >= periodDays * 70
        let waterDataComplete = periodDays > 0 && waterDays * 100 >= periodDays * 70

        var fcr: Double?
        if feedDataComplete && totalFeed > 0 && estimatedLiveWeightKg > 0 { fcr = totalFeed / estimatedLiveWeightKg }
        let kgPerM2 = (area > 0 && liveWeightKg > 0) ? liveWeightKg / area : 0.0
        let birdsPerM2 = area > 0 ? Double(liveLeft) / area : 0.0
        var feedPerBird: Double?
        if feedDataComplete && initialBirds > 0 { feedPerBird = totalFeed / Double(initialBirds) }
        var waterFeedRatio: Double?
        if totalFeed > 0 { waterFeedRatio = totalWater / totalFeed }

        let reportDay = isFinished ? lastLogGrowDay : growDay
        var endMillis = Int(Date().timeIntervalSince1970 * 1000)
        if isFinished, let last = logs.last { endMillis = last.dateDayMillis }

        // Cumulative standards for days firstNormDay...reportDay, with the real bird count of every day.
        var cumFeedKg = 0.0
        var cumWaterL = 0.0
        var cumFeedPerBirdG = 0.0
        var firstNormDay = 1
        for l in logs where growDayFor(l.dateDayMillis) <= 0 && (l.feedKg > 0 || l.waterL > 0) {
            firstNormDay = 0
            break
        }
        var feedNormOk = profile != nil && deliveryStart != nil
        var waterNormOk = feedNormOk
        if feedNormOk && firstNormDay <= reportDay {
            for d in firstNormDay...reportDay {
                if let feedG = dayNorm("feed", d)?.targetValue {
                    cumFeedKg += feedG * Double(liveOn(d)) / 1000.0
                    cumFeedPerBirdG += feedG
                } else {
                    feedNormOk = false
                }
                if let waterMl = dayNorm("water", d)?.targetValue {
                    cumWaterL += waterMl * Double(liveOn(d)) / 1000.0
                } else {
                    waterNormOk = false
                }
            }
        }
        let normFeedKg: Double? = feedNormOk ? cumFeedKg : nil
        let normFeedPerBirdG: Double? = feedNormOk ? cumFeedPerBirdG : nil
        let normWaterL: Double? = waterNormOk ? cumWaterL : nil
        var normWaterFeed: Double?
        if let nf = normFeedKg, let nw = normWaterL, nf > 0 { normWaterFeed = nw / nf }

        // Incomplete records: compare with the norm only for the days that have records.
        var dayRecords: [RLoggedDay] = []
        for key in sortedDayKeys {
            dayRecords.append(RLoggedDay(day: max(0, growDayFor(key)), feedKg: feedByDay[key] ?? 0, waterL: waterByDay[key] ?? 0))
        }
        var partFeedOk = profile != nil && deliveryStart != nil
        var partWaterOk = partFeedOk
        var commonOk = partFeedOk
        var partFeedNormKg = 0.0
        var partFeedNormPerBirdG = 0.0
        var partFeedPerBirdG = 0.0
        var partWaterNormL = 0.0
        var commonDays = 0
        var commonFeedKg = 0.0
        var commonWaterL = 0.0
        var commonNormFeedKg = 0.0
        var commonNormWaterL = 0.0
        for rec in dayRecords {
            let live = liveOn(rec.day)
            let feedG = dayNorm("feed", rec.day)?.targetValue
            let waterMl = dayNorm("water", rec.day)?.targetValue
            if rec.feedKg > 0 {
                if let feedG, live > 0 {
                    partFeedNormKg += feedG * Double(live) / 1000.0
                    partFeedNormPerBirdG += feedG
                    partFeedPerBirdG += rec.feedKg * 1000.0 / Double(live)
                } else {
                    partFeedOk = false
                }
            }
            if rec.waterL > 0 {
                if let waterMl, live > 0 {
                    partWaterNormL += waterMl * Double(live) / 1000.0
                } else {
                    partWaterOk = false
                }
            }
            if rec.feedKg > 0 && rec.waterL > 0 {
                if let feedG, let waterMl, live > 0 {
                    commonDays += 1
                    commonFeedKg += rec.feedKg
                    commonWaterL += rec.waterL
                    commonNormFeedKg += feedG * Double(live) / 1000.0
                    commonNormWaterL += waterMl * Double(live) / 1000.0
                } else {
                    commonOk = false
                }
            }
        }

        var shownFeedNormKg: Double?
        if feedDataComplete {
            shownFeedNormKg = normFeedKg
        } else if partFeedOk && partFeedNormKg > 0 {
            shownFeedNormKg = partFeedNormKg
        }
        var shownWaterNormL: Double?
        if waterDataComplete {
            shownWaterNormL = normWaterL
        } else if partWaterOk && partWaterNormL > 0 {
            shownWaterNormL = partWaterNormL
        }
        var shownFeedPerBirdG: Double?
        var shownFeedPerBirdNormG: Double?
        if feedDataComplete {
            if let fp = feedPerBird { shownFeedPerBirdG = fp * 1000.0 }
            shownFeedPerBirdNormG = normFeedPerBirdG
        } else if partFeedOk && partFeedPerBirdG > 0 {
            shownFeedPerBirdG = partFeedPerBirdG
        }
        if !feedDataComplete && partFeedOk && partFeedNormPerBirdG > 0 {
            shownFeedPerBirdNormG = partFeedNormPerBirdG
        }
        let commonUsable = commonOk && commonDays > 0 && commonFeedKg > 0 && commonNormFeedKg > 0
        var shownRatio: Double?
        var shownRatioNorm: Double?
        if feedDataComplete && waterDataComplete {
            shownRatio = waterFeedRatio
            shownRatioNorm = normWaterFeed
        } else if commonUsable {
            shownRatio = commonWaterL / commonFeedKg
            shownRatioNorm = commonNormWaterL / commonNormFeedKg
        }

        var startWeightG: Double?
        if let first = logs.first(where: { $0.weightG > 0 && growDayFor($0.dateDayMillis) == 0 }) {
            startWeightG = first.weightG
        } else if flock.avgWeightGram > 0 {
            startWeightG = flock.avgWeightGram
        }
        let latestWeightLog = logs.last(where: { $0.weightG > 0 })
        let latestWeightG = latestWeightLog?.weightG
        let latestWeightDay = latestWeightLog.map { growDayFor($0.dateDayMillis) } ?? reportDay

        let dnWeightStart = dayNorm("weight", 0)
        let dnWeightLatest = dayNorm("weight", latestWeightDay)
        let dnMortality = dayNorm("mortality", reportDay)
        let dnFcr = dayNorm("fcr", reportDay)
        let dnFeed = dayNorm("feed", reportDay)
        let dnWater = dayNorm("water", reportDay)

        let mortalityPercent: Double? = initialBirds > 0 ? Double(totalDead + totalCulled) * 100.0 / Double(initialBirds) : nil
        let feedStar = feedDataComplete ? "" : "*"
        let waterStar = waterDataComplete ? "" : "*"
        let dash = "\u{2014}"

        var keyRows: [RKeyRow] = []

        keyRows.append(RKeyRow(label: AL.t("report_row_birds"), actual: String(liveLeft),
                               norm: "\(initialBirds) (\(AL.t("report_initial_short")))", deviation: "", status: .info))

        let mortalityNorm = dnMortality?.targetValue
        let mortalityStatus = evaluate(mortalityPercent, mortalityNorm, dnMortality, .lowerBetter, 20, 40)
        keyRows.append(RKeyRow(label: AL.t("report_metric_mortality"), actual: Rpt.fmtOrDash(mortalityPercent),
                               norm: Rpt.fmtOrDash(mortalityNorm),
                               deviation: mortalityStatus == .na ? "" : deviationText(mortalityPercent, mortalityNorm),
                               status: mortalityStatus))
        keyRows.append(RKeyRow(label: AL.t("dead"), actual: String(totalDead), norm: "", deviation: "", status: .info, isSub: true))
        keyRows.append(RKeyRow(label: AL.t("culled"), actual: String(totalCulled), norm: "", deviation: "", status: .info, isSub: true))

        let feedStatus = evaluate(totalFeed > 0 ? totalFeed : nil, shownFeedNormKg, dnFeed, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_feed_total") + feedStar,
                               actual: totalFeed > 0 ? Rpt.fmt0(totalFeed) : dash,
                               norm: shownFeedNormKg.map { Rpt.fmt0($0) } ?? dash,
                               deviation: feedStatus == .na ? "" : deviationText(totalFeed, shownFeedNormKg),
                               status: feedStatus))

        let waterStatus = evaluate(totalWater > 0 ? totalWater : nil, shownWaterNormL, dnWater, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_water_total") + waterStar,
                               actual: totalWater > 0 ? Rpt.fmt0(totalWater) : dash,
                               norm: shownWaterNormL.map { Rpt.fmt0($0) } ?? dash,
                               deviation: waterStatus == .na ? "" : deviationText(totalWater, shownWaterNormL),
                               status: waterStatus))

        let fcrNorm = dnFcr?.targetValue
        let fcrStatus = evaluate(fcr, fcrNorm, dnFcr, .lowerBetter, 5, 10)
        keyRows.append(RKeyRow(label: "FCR" + feedStar, actual: Rpt.fmtOrDash(fcr), norm: Rpt.fmtOrDash(fcrNorm),
                               deviation: fcrStatus == .na ? "" : deviationText(fcr, fcrNorm), status: fcrStatus))

        let feedBirdStatus = evaluate(shownFeedPerBirdG, shownFeedPerBirdNormG, dnFeed, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_feed_bird") + feedStar,
                               actual: shownFeedPerBirdG.map { Rpt.fmt0($0) } ?? dash,
                               norm: shownFeedPerBirdNormG.map { Rpt.fmt0($0) } ?? dash,
                               deviation: feedBirdStatus == .na ? "" : deviationText(shownFeedPerBirdG, shownFeedPerBirdNormG),
                               status: feedBirdStatus))

        let avgFeedDays: Int = feedDataComplete ? max(1, reportDay - firstNormDay + 1) : max(1, feedDays)
        let feedDayActual = shownFeedPerBirdG.map { $0 / Double(avgFeedDays) }
        let feedDayNorm = shownFeedPerBirdNormG.map { $0 / Double(avgFeedDays) }
        let feedDayStatus = evaluate(feedDayActual, feedDayNorm, dnFeed, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_feed_bird_day") + feedStar,
                               actual: feedDayActual.map { Rpt.one($0) } ?? dash,
                               norm: feedDayNorm.map { Rpt.one($0) } ?? dash,
                               deviation: feedDayStatus == .na ? "" : deviationText(feedDayActual, feedDayNorm),
                               status: feedDayStatus))

        var waterBirdDays = 0
        if waterDataComplete {
            if firstNormDay <= reportDay { for d in firstNormDay...reportDay { waterBirdDays += liveOn(d) } }
        } else {
            for rec in dayRecords where rec.waterL > 0 { waterBirdDays += liveOn(rec.day) }
        }
        var waterDayActual: Double?
        if waterBirdDays > 0 && totalWater > 0 { waterDayActual = totalWater * 1000.0 / Double(waterBirdDays) }
        var waterDayNorm: Double?
        if let sn = shownWaterNormL, waterBirdDays > 0 { waterDayNorm = sn * 1000.0 / Double(waterBirdDays) }
        let waterDayStatus = evaluate(waterDayActual, waterDayNorm, dnWater, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_water_bird_day") + waterStar,
                               actual: waterDayActual.map { Rpt.one($0) } ?? dash,
                               norm: waterDayNorm.map { Rpt.one($0) } ?? dash,
                               deviation: waterDayStatus == .na ? "" : deviationText(waterDayActual, waterDayNorm),
                               status: waterDayStatus))

        let waterFeedStatus = evaluate(shownRatio, shownRatioNorm, nil, .near)
        keyRows.append(RKeyRow(label: AL.t("report_water_feed_ratio") + ((feedDataComplete && waterDataComplete) ? "" : "*"),
                               actual: Rpt.fmtOrDash(shownRatio), norm: Rpt.fmtOrDash(shownRatioNorm),
                               deviation: waterFeedStatus == .na ? "" : deviationText(shownRatio, shownRatioNorm),
                               status: waterFeedStatus))

        let startNorm = dnWeightStart?.targetValue
        let startStatus = evaluate(startWeightG, startNorm, dnWeightStart, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_weight_start"), actual: Rpt.fmtOrDash(startWeightG),
                               norm: Rpt.fmtOrDash(startNorm),
                               deviation: startStatus == .na ? "" : deviationText(startWeightG, startNorm),
                               status: startStatus))

        let latestNorm = dnWeightLatest?.targetValue
        let latestStatus = evaluate(latestWeightG, latestNorm, dnWeightLatest, .higherBetter, 5, 10)
        if latestWeightDay > 0 {
            keyRows.append(RKeyRow(label: FO.f("report_row_weight_day", latestWeightDay),
                                   actual: Rpt.fmtOrDash(latestWeightG), norm: Rpt.fmtOrDash(latestNorm),
                                   deviation: latestStatus == .na ? "" : deviationText(latestWeightG, latestNorm),
                                   status: latestStatus))
        }

        let biomassActual: Double? = kgPerM2 > 0 ? kgPerM2 : nil
        var biomassNorm: Double?
        if area > 0 && liveLeft > 0, let ln = latestNorm { biomassNorm = ln / 1000.0 * Double(liveLeft) / area }
        let biomassStatus = evaluate(biomassActual, biomassNorm, nil, .near)
        keyRows.append(RKeyRow(label: AL.t("report_row_biomass"), actual: Rpt.fmtOrDash(biomassActual),
                               norm: Rpt.fmtOrDash(biomassNorm),
                               deviation: biomassStatus == .na ? "" : deviationText(biomassActual, biomassNorm),
                               status: biomassStatus))

        // Climate: average of the logged values against the average norm of the same days.
        if profile != nil && deliveryStart != nil {
            if let row = climateRow(AL.t("report_metric_temperature"), "temperature", { $0.houseTempC }, false, .near, 5, 10) {
                keyRows.append(row)
            }
            if let row = climateRow(AL.t("report_metric_humidity"), "humidity", { $0.humidityPct }, false, .near, 10, 20) {
                keyRows.append(row)
            }
            if let row = climateRow(AL.t("report_metric_co2"), "co2", { $0.co2Ppm }, true, .lowerBetter, 10, 25) {
                keyRows.append(row)
            }
        }

        keyRows.append(RKeyRow(label: AL.t("report_row_density"),
                               actual: area > 0 ? Rpt.fmt(birdsPerM2) : dash,
                               norm: (area > 0 && initialBirds > 0) ? "\(Rpt.fmt(Double(initialBirds) / area)) (\(AL.t("report_stocking_short")))" : dash,
                               deviation: "", status: .info))

        // ---- title and flock card ----
        reportTitle(startDate: flock.deliveryDate.isEmpty ? "-" : flock.deliveryDate,
                    endDate: Rpt.date(endMillis), toDay: reportDay)
        flockCard(area: area > 0 ? "\(Rpt.fmt(area)) m\u{00B2}" : "-",
                  address: (inp.house?.address.isEmpty == false) ? (inp.house?.address ?? "-") : "-")

        var note = ""
        if !feedDataComplete || !waterDataComplete {
            note += FO.f("report_key_note_incomplete", loggedDays, periodDays) + " "
        }
        if profile != nil { note += AL.t("report_key_note_norms") }

        var keyTitle = AL.t("report_key_table_title_no_norm")
        if let p = profile {
            let custom = p.editable || p.sourceType.uppercased() == "CUSTOM"
            let label = AL.t(custom ? "norm_source_custom" : "norm_source_standard")
            keyTitle = FO.f("report_key_table_title", "\(p.name) \u{00B7} \(label)")
        }
        keyTable(title: keyTitle, rows: keyRows, note: note)

        if profile == nil { w.empty(AL.t("report_norms_unavailable")) }

        let reasons = mortalityCullReasons()
        if !reasons.isEmpty {
            w.subsection(AL.t("report_death_cull_reasons"))
            reasonBlock(reasons)
        }

        if !inp.disinfection.isEmpty {
            w.subsection(AL.t("disinfection"))
            let headers = [AL.t("date"), AL.t("product"), AL.t("dosage"), AL.t("method"), AL.t("disinfectant_used")]
            var data: [[String]] = []
            for d in inp.disinfection.sorted(by: { $0.dateMillis < $1.dateMillis }) {
                data.append([Rpt.date(d.dateMillis), d.productName, d.dosage, d.method, Rpt.fmt(d.disinfectantUsed)])
            }
            simpleTable(headers, data)
        }

        w.section(AL.t("report_detail_section"))

        w.subsection(AL.t("daily_log"))
        if logs.isEmpty {
            w.empty(AL.t("no_records"))
        } else {
            dailyLogTable()
        }

        if !inp.feedIncome.isEmpty {
            w.subsection(AL.t("feed_income"))
            let headers = [AL.t("date"), AL.t("feed_type"), AL.t("silo_no"), AL.t("feed_quantity_kg"), AL.t("supplier")]
            var data: [[String]] = []
            for f in inp.feedIncome {
                data.append([Rpt.date(f.dateDayMillis), f.feedType, f.siloNo, Rpt.fmt(f.quantityKg), f.supplierName])
            }
            simpleTable(headers, data)
        }

        if !inp.treatments.isEmpty {
            w.subsection(AL.t("treatment"))
            let headers = [AL.t("date"), AL.t("disease"), AL.t("medicine"), AL.t("medicine_used"), AL.t("treatment_duration_days")]
            var data: [[String]] = []
            for t in inp.treatments.sorted(by: { $0.startDateMillis < $1.startDateMillis }) {
                data.append([Rpt.date(t.startDateMillis), t.disease, t.medicineName, Rpt.fmt(t.usedAmount), String(t.treatmentDays)])
            }
            simpleTable(headers, data)
        }

        if !sells.isEmpty {
            w.subsection(AL.t("sell"))
            let headers = [AL.t("date"), AL.t("chicken"), AL.t("customer"), AL.t("total_weight_kg"), AL.t("cycle_finished")]
            var data: [[String]] = []
            for s in sells.sorted(by: { $0.dateMillis < $1.dateMillis }) {
                data.append([Rpt.date(s.dateMillis), String(s.soldCount), s.customerName, Rpt.fmt(s.totalWeightKg),
                             s.cycleFinished ? AL.t("yes") : "-"])
            }
            simpleTable(headers, data)
        }

        // No charts or standards can be derived without a daily record.
        if logs.isEmpty { return }

        w.section(AL.t("report_productivity_section"))
        w.subsection(AL.t("productivity"))
        productivityTable(sortedDayKeys)

        // ---- per-day series for the norm table and the charts ----
        var rowsByDay: [Int: [DLEntry]] = [:]
        for l in logs { rowsByDay[l.dateDayMillis, default: []].append(l) }
        let chartLabels = sortedDayKeys.map { Rpt.date($0) }
        let chartGrowDays = sortedDayKeys.map { growDayFor($0) }

        var chartWeight: [Double?] = []
        var chartFeed: [Double?] = []
        var chartWater: [Double?] = []
        var chartTemp: [Double?] = []
        var chartHumidity: [Double?] = []
        var chartCo2: [Double?] = []
        var chartMortality: [Double?] = []
        var runningLoss = 0
        for key in sortedDayKeys {
            let rows = rowsByDay[key] ?? []
            chartWeight.append(rows.last(where: { $0.weightG > 0 })?.weightG)
            let f = rows.reduce(0.0) { $0 + $1.feedKg }
            let wt = rows.reduce(0.0) { $0 + $1.waterL }
            chartFeed.append(f > 0 ? f : nil)
            chartWater.append(wt > 0 ? wt : nil)
            chartTemp.append(average(rows.map { $0.houseTempC }.filter { $0 > 0 }))
            chartHumidity.append(average(rows.map { $0.humidityPct }.filter { $0 > 0 }))
            chartCo2.append(average(rows.map { $0.co2Ppm }.filter { $0 > 0 }))
            runningLoss += rows.reduce(0) { $0 + $1.deadBirds + $1.culledBirds }
            chartMortality.append(initialBirds > 0 ? Double(runningLoss) * 100.0 / Double(initialBirds) : 0.0)
        }

        var liveByDay: [Int] = []
        for key in sortedDayKeys {
            var lost = 0
            for l in logs where l.dateDayMillis <= key { lost += l.deadBirds + l.culledBirds }
            var sold = 0
            let limit = endOfDay(key)
            for s in sells where s.dateMillis <= limit { sold += s.soldCount }
            liveByDay.append(max(0, initialBirds - lost - sold))
        }

        func target(_ metric: String, _ index: Int) -> Double? {
            dayNorm(metric, chartGrowDays[index])?.targetValue
        }
        var normWeight: [Double?] = []
        var normFeed: [Double?] = []
        var normWater: [Double?] = []
        var normMortality: [Double?] = []
        var normTemp: [Double?] = []
        var normHumidity: [Double?] = []
        var normCo2: [Double?] = []
        for i in 0..<chartGrowDays.count {
            normWeight.append(target("weight", i))
            normFeed.append(target("feed", i).map { $0 * Double(liveByDay[i]) / 1000.0 })
            normWater.append(target("water", i).map { $0 * Double(liveByDay[i]) / 1000.0 })
            normMortality.append(target("mortality", i))
            normTemp.append(target("temperature", i))
            normHumidity.append(target("humidity", i))
            normCo2.append(target("co2", i))
        }

        w.section(AL.t("report_norms_section"))
        if sortedDayKeys.isEmpty {
            w.empty(AL.t("no_records"))
        } else if let p = profile {
            let custom = p.editable || p.sourceType.uppercased() == "CUSTOM"
            let label = AL.t(custom ? "norm_source_custom" : "norm_source_standard")
            w.paragraph(FO.f("report_norm_profile", "\(p.name) \u{00B7} \(label)"),
                        font: UIFont.systemFont(ofSize: 10, weight: .bold), color: RPal.dark, marginBottom: 8)
            let headers = [AL.t("report_norm_day"), AL.t("report_metric_weight"), AL.t("report_metric_feed"),
                           AL.t("report_metric_water"), AL.t("report_metric_mortality"), AL.t("report_metric_temperature"),
                           AL.t("report_metric_humidity"), AL.t("report_metric_co2")]
            var data: [[String]] = []
            for i in 0..<chartGrowDays.count {
                data.append([String(chartGrowDays[i]), Rpt.fmtOrDash(normWeight[i]), Rpt.fmtOrDash(normFeed[i]),
                             Rpt.fmtOrDash(normWater[i]), Rpt.fmtOrDash(normMortality[i]), Rpt.fmtOrDash(normTemp[i]),
                             Rpt.fmtOrDash(normHumidity[i]), Rpt.fmtOrDash(normCo2[i])])
            }
            simpleTable(headers, data)
        } else {
            w.empty(AL.t("report_norms_unavailable"))
        }

        w.newPage()
        w.section(AL.t("report_charts_section"))

        if sortedDayKeys.isEmpty {
            w.empty(AL.t("no_records"))
        } else {
            var hasGap = false
            if chartGrowDays.count > 1 {
                for i in 1..<chartGrowDays.count where chartGrowDays[i] - chartGrowDays[i - 1] > 1 { hasGap = true }
            }
            if hasGap { w.paragraph(AL.t("report_missing_day_note"), font: font9, color: RPal.gray) }

            if profile != nil {
                factNormChart(AL.t("report_metric_weight"), chartLabels, chartGrowDays, chartWeight, normWeight)
                factNormChart(AL.t("report_metric_feed"), chartLabels, chartGrowDays, chartFeed, normFeed)
                factNormChart(AL.t("report_metric_water"), chartLabels, chartGrowDays, chartWater, normWater)
                factNormChart(AL.t("report_metric_mortality"), chartLabels, chartGrowDays, chartMortality, normMortality)
                factNormChart(AL.t("report_metric_temperature"), chartLabels, chartGrowDays, chartTemp, normTemp)
                factNormChart(AL.t("report_metric_humidity"), chartLabels, chartGrowDays, chartHumidity, normHumidity)
                factNormChart(AL.t("report_metric_co2"), chartLabels, chartGrowDays, chartCo2, normCo2)
            } else {
                let layer = RChartLayer(values: chartWeight, color: RPal.teal, dashed: false, connectAcrossGaps: false,
                                        dotRadius: 7, labelOffset: -12, labelTop: -20)
                placeChart(designH: 440, title: AL.t("report_metric_weight"), labels: chartLabels, days: chartGrowDays,
                           layers: [layer], legend: [], top: 90, bottomGap: 80)
            }
        }

        attentionBlock(buildAlerts(missingDays: missingDays))
    }

    // MARK: climate row

    func climateRow(_ label: String, _ metric: String, _ value: (DLEntry) -> Double, _ whole: Bool,
                    _ tol: RTol, _ okPct: Double, _ warnPct: Double) -> RKeyRow? {
        let points = logs.filter { value($0) > 0 }
        if points.isEmpty { return nil }
        func dayOf(_ l: DLEntry) -> Int { max(0, growDayFor(l.dateDayMillis)) }
        let actual = points.map(value).reduce(0, +) / Double(points.count)
        var targets: [Double] = []
        for p in points { if let t = dayNorm(metric, dayOf(p))?.targetValue { targets.append(t) } }
        let target = average(targets)
        let status = evaluate(actual, target, dayNorm(metric, dayOf(points[points.count - 1])), tol, okPct, warnPct)
        func show(_ v: Double?) -> String {
            guard let v, v.isFinite else { return "\u{2014}" }
            return whole ? String(Rpt.round0(v)) : Rpt.one(v)
        }
        return RKeyRow(label: label, actual: show(actual), norm: show(target),
                       deviation: status == .na ? "" : deviationText(actual, target), status: status)
    }

    // MARK: title, card, key table

    func reportTitle(startDate: String, endDate: String, toDay: Int) {
        if !inp.farmName.trimmingCharacters(in: .whitespaces).isEmpty {
            w.paragraph(inp.farmName, font: UIFont.systemFont(ofSize: 9, weight: .bold), color: RPal.teal)
        }
        w.paragraph(FO.f("report_period_title", startDate, endDate),
                    font: UIFont.systemFont(ofSize: 16, weight: .bold), color: RPal.dark, marginBottom: 1)
        w.paragraph(FO.f("report_period_subtitle", 0, toDay, Rpt.date(Int(Date().timeIntervalSince1970 * 1000))),
                    font: font9, color: RPal.gray, marginBottom: 5)
    }

    func flockCard(area: String, address: String) {
        let pct: [CGFloat] = [12, 12, 21, 23, 32]
        let widths = pct.map { PDFWriter.contentW * $0 / 100 }
        let labelFont = UIFont.systemFont(ofSize: 7.5)
        let valueFont = UIFont.systemFont(ofSize: 10, weight: .bold)
        let bandFont = UIFont.systemFont(ofSize: 8, weight: .bold)

        struct Field { var label: String; var value: String; var col: Int; var span: Int }
        let row1 = [
            Field(label: AL.t("report_number"), value: "\u{2116} \(flock.house)", col: 1, span: 1),
            Field(label: AL.t("report_area"), value: area, col: 2, span: 1),
            Field(label: AL.t("report_address"), value: address, col: 3, span: 2)
        ]
        let row2 = [
            Field(label: AL.t("report_number"), value: "\u{2116} \(flock.flockNo)", col: 1, span: 1),
            Field(label: AL.t("cross"), value: flock.cross, col: 2, span: 1),
            Field(label: AL.t("report_placement_date"), value: flock.deliveryDate, col: 3, span: 1),
            Field(label: AL.t("report_poultry_supplier"), value: flock.supplier, col: 4, span: 1)
        ]

        func width(_ f: Field) -> CGFloat {
            var total: CGFloat = 0
            for c in f.col..<(f.col + f.span) { total += widths[c] }
            return total
        }
        func height(_ f: Field) -> CGFloat {
            let inner = width(f) - 6
            let text = f.value.trimmingCharacters(in: .whitespaces).isEmpty ? "-" : f.value
            return textHeightLine(f.label, labelFont, inner) + textHeightLine(text, valueFont, inner) + 6
        }
        let h1 = max(row1.map(height).max() ?? 0, 20)
        let h2 = max(row2.map(height).max() ?? 0, 20)
        let total = h1 + h2
        w.ensure(total + 6)

        let top = w.y
        let x0 = w.x0
        w.fill(CGRect(x: x0, y: top, width: PDFWriter.contentW, height: total), RPal.tealLight)

        func drawRow(_ band: String, _ fields: [Field], _ y: CGFloat, _ h: CGFloat) {
            let bandText = band.uppercased(with: Locale(identifier: AL.code))
            let bandH = textHeightLine(bandText, bandFont, widths[0] - 9)
            w.drawText(bandText, rect: CGRect(x: x0 + 9, y: y + (h - bandH) / 2, width: widths[0] - 9, height: bandH),
                       font: bandFont, color: RPal.teal)
            for f in fields {
                var px = x0
                for c in 0..<f.col { px += widths[c] }
                let inner = width(f) - 6
                let text = f.value.trimmingCharacters(in: .whitespaces).isEmpty ? "-" : f.value
                let lh = textHeightLine(f.label, labelFont, inner)
                w.drawText(f.label, rect: CGRect(x: px + 6, y: y + 3, width: inner, height: lh), font: labelFont, color: RPal.gray)
                let vh = textHeightLine(text, valueFont, inner)
                w.drawText(text, rect: CGRect(x: px + 6, y: y + 3 + lh, width: inner, height: vh), font: valueFont, color: RPal.dark)
            }
        }
        drawRow(AL.t("report_card_house"), row1, top, h1)
        drawRow(AL.t("report_card_flock"), row2, top + h1, h2)
        w.line(CGPoint(x: x0, y: top + h1), CGPoint(x: x0 + PDFWriter.contentW, y: top + h1), RPal.border, 0.6)
        w.strokeRect(CGRect(x: x0, y: top, width: PDFWriter.contentW, height: total), RPal.border, 0.6)
        w.y = top + total + 6
    }

    func textHeightLine(_ s: String, _ font: UIFont, _ width: CGFloat) -> CGFloat {
        w.textHeight(s, font: font, width: width)
    }

    func keyTable(title: String, rows: [RKeyRow], note: String) {
        w.subsection(title)
        let pct: [CGFloat] = [36, 13, 23, 16, 12]
        let widths = pct.map { PDFWriter.contentW * $0 / 100 }
        var cells: [[PCell]] = []
        for (index, item) in rows.enumerated() {
            let zebra: UIColor = index % 2 == 1 ? RPal.lightGray : .white
            var label = PCell(item.label)
            label.color = item.isSub ? RPal.gray : RPal.dark
            label.bg = zebra
            label.indent = item.isSub ? 12 : 0
            var actual = PCell(item.actual)
            actual.bold = !item.isSub
            actual.color = item.isSub ? RPal.gray : RPal.dark
            actual.align = .right
            actual.bg = zebra
            var norm = PCell(item.norm)
            norm.color = RPal.gray
            norm.align = .right
            norm.bg = zebra
            var dev = PCell(item.deviation)
            dev.align = .right
            switch item.status {
            case .ok: dev.bg = RPal.okBg
            case .warn: dev.bg = RPal.warningBg
            case .bad: dev.bg = RPal.dangerBg
            default: dev.bg = zebra
            }
            var dot = PCell("")
            dot.dot = item.status
            dot.bg = zebra
            cells.append([label, actual, norm, dev, dot])
        }
        w.table(widths: widths,
                headers: [AL.t("report_col_indicator"), AL.t("report_col_actual"), AL.t("report_col_norm"),
                          AL.t("report_col_deviation"), AL.t("report_col_status")],
                rows: cells, style: PStyle.key, marginBottom: 2)
        statusLegend()
        if !note.trimmingCharacters(in: .whitespaces).isEmpty {
            w.paragraph(note, font: UIFont.systemFont(ofSize: 8), color: RPal.gray, marginTop: 2, marginBottom: 4)
        }
    }

    func statusLegend() {
        let pct: [CGFloat] = [3, 22, 3, 28, 3, 28, 3, 34]
        let widths = pct.map { PDFWriter.contentW * $0 / 100 }
        let font = UIFont.systemFont(ofSize: 8)
        let items: [(RInd, String)] = [
            (.ok, AL.t("report_legend_ok")), (.warn, AL.t("report_legend_warn")),
            (.bad, AL.t("report_legend_bad")), (.na, AL.t("report_legend_na"))
        ]
        var h: CGFloat = 15
        for (i, item) in items.enumerated() {
            h = max(h, textHeightLine(item.1, font, widths[i * 2 + 1] - 2) + 2)
        }
        w.ensure(4 + h + 2)
        w.y += 4
        var x = w.x0
        for (i, item) in items.enumerated() {
            w.dot(item.0, center: CGPoint(x: x + widths[i * 2] / 2, y: w.y + h / 2))
            x += widths[i * 2]
            let th = textHeightLine(item.1, font, widths[i * 2 + 1] - 2)
            w.drawText(item.1, rect: CGRect(x: x + 1, y: w.y + (h - th) / 2, width: widths[i * 2 + 1] - 2, height: th),
                       font: font, color: RPal.gray)
            x += widths[i * 2 + 1]
        }
        w.y += h + 2
    }

    // MARK: tables

    func fitWidths(_ headers: [String], _ rows: [[String]]) -> [CGFloat] {
        let padding: CGFloat = 10
        let count = headers.count
        var mins = [CGFloat](repeating: 0, count: count)
        var weights = [CGFloat](repeating: 0, count: count)
        let regular = UIFont.systemFont(ofSize: 9)
        let bold = UIFont.systemFont(ofSize: 9, weight: .bold)
        for c in 0..<count {
            var minimum: CGFloat = 0
            for word in headers[c].split(whereSeparator: { $0 == " " || $0 == "\n" }) {
                minimum = max(minimum, PDFWriter.textWidth(String(word), font: bold))
            }
            var longest = headers[c].count
            for values in rows {
                let text = c < values.count ? values[c] : ""
                for word in text.split(separator: " ") {
                    minimum = max(minimum, PDFWriter.textWidth(String(word), font: regular))
                }
                longest = max(longest, text.count)
            }
            mins[c] = minimum + padding
            weights[c] = min(max(CGFloat(longest), 4), 30)
        }
        let available = PDFWriter.contentW
        let total = mins.reduce(0, +)
        if total >= available { return mins.map { $0 * available / total } }
        let extra = available - total
        let weightSum = weights.reduce(0, +)
        var result: [CGFloat] = []
        for c in 0..<count { result.append(mins[c] + extra * weights[c] / weightSum) }
        return result
    }

    func simpleTable(_ headers: [String], _ data: [[String]]) {
        var rows: [[PCell]] = []
        for values in data { rows.append(values.map { PCell($0) }) }
        w.table(widths: fitWidths(headers, data), headers: headers, rows: rows)
    }

    func warnCell(_ text: String, warning: Bool, danger: Bool = false) -> PCell {
        var cell = PCell(text)
        if danger { cell.bg = RPal.dangerBg } else if warning { cell.bg = RPal.warningBg }
        return cell
    }

    func dailyLogTable() {
        let headers = [AL.t("date"), AL.t("shift"), AL.t("weight_g"), AL.t("feed_kg"), AL.t("water_l"),
                       AL.t("dead"), AL.t("culled"), AL.t("parameters_of_microclimate")]
        var data: [[String]] = []
        for l in logs {
            let climate = Rpt.measurementUnit(l.houseTempC, "\u{00B0}C") + " / "
                + Rpt.measurementUnit(l.humidityPct, "%") + " / "
                + Rpt.measurementUnit(l.co2Ppm, " ppm CO\u{2082}")
            data.append([Rpt.date(l.dateDayMillis), l.timeOfDay == "evening" ? AL.t("evening") : AL.t("morning"),
                         Rpt.measurement(l.weightG), Rpt.measurement(l.feedKg), Rpt.measurement(l.waterL),
                         String(l.deadBirds), String(l.culledBirds), climate])
        }
        var rows: [[PCell]] = []
        for (index, l) in logs.enumerated() {
            let v = data[index]
            let day = growDayFor(l.dateDayMillis)
            let lossBad = lossAbove(l.dateDayMillis)
            let cBad = co2Bad(l, day)
            let climateBad = tempBad(l, day) || humidityBad(l, day) || cBad
            rows.append([
                warnCell(v[0], warning: false), warnCell(v[1], warning: false), warnCell(v[2], warning: false),
                warnCell(v[3], warning: false), warnCell(v[4], warning: false),
                warnCell(v[5], warning: lossBad, danger: lossBad), warnCell(v[6], warning: lossBad, danger: lossBad),
                warnCell(v[7], warning: climateBad, danger: cBad)
            ])
        }
        w.table(widths: fitWidths(headers, data), headers: headers, rows: rows)
    }

    func productivityTable(_ dayKeys: [Int]) {
        let headers = [AL.t("date"), AL.t("feed_kg"), AL.t("water_l"), "\(AL.t("dead")) / \(AL.t("culled"))",
                       AL.t("weight_g"), AL.t("report_metric_mortality")]
        var rowsByDay: [Int: [DLEntry]] = [:]
        for l in logs { rowsByDay[l.dateDayMillis, default: []].append(l) }
        var cumulative = 0
        var data: [[String]] = []
        var flags: [Bool] = []
        for key in dayKeys {
            let items = rowsByDay[key] ?? []
            let weights = items.map { $0.weightG }.filter { $0 > 0 }
            let dead = items.reduce(0) { $0 + $1.deadBirds }
            let culled = items.reduce(0) { $0 + $1.culledBirds }
            cumulative += dead + culled
            flags.append(lossAbove(key))
            data.append([
                Rpt.date(key),
                Rpt.measurement(items.reduce(0.0) { $0 + $1.feedKg }),
                Rpt.measurement(items.reduce(0.0) { $0 + $1.waterL }),
                "\(dead) / \(culled)",
                average(weights).map { Rpt.fmt($0) } ?? "\u{2014}",
                initialBirds > 0 ? Rpt.fmt(Double(cumulative) * 100.0 / Double(initialBirds)) : "\u{2014}"
            ])
        }
        var rows: [[PCell]] = []
        for (i, v) in data.enumerated() {
            rows.append([
                warnCell(v[0], warning: false), warnCell(v[1], warning: false), warnCell(v[2], warning: false),
                warnCell(v[3], warning: flags[i], danger: flags[i]), warnCell(v[4], warning: false), warnCell(v[5], warning: false)
            ])
        }
        w.table(widths: fitWidths(headers, data), headers: headers, rows: rows)
    }

    // MARK: reasons

    func mortalityCullReasons() -> [RReason] {
        let total = totalDead + totalCulled
        if total <= 0 { return [] }
        let palette: [UIColor] = [
            RPal.rgb(55, 185, 170), RPal.rgb(80, 130, 210), RPal.rgb(245, 166, 35), RPal.rgb(190, 45, 45),
            RPal.rgb(130, 90, 190), RPal.rgb(90, 170, 90), RPal.rgb(120, 120, 120)
        ]
        var order: [String] = []
        var merged: [String: Int] = [:]

        func add(_ name: String, _ count: Int) {
            if name == "-" || count <= 0 { return }
            if merged[name] == nil { order.append(name) }
            merged[name, default: 0] += count
        }

        var diag: [String: Int] = [:]
        var diagOrder: [String] = []
        var cull: [String: Int] = [:]
        var cullOrder: [String] = []
        for l in logs {
            let d = Rpt.clean(l.diagnosis)
            if diag[d] == nil { diagOrder.append(d) }
            diag[d, default: 0] += l.deadBirds
            let c = Rpt.clean(l.cullingReason)
            if cull[c] == nil { cullOrder.append(c) }
            cull[c, default: 0] += l.culledBirds
        }
        for name in diagOrder { add(name, diag[name] ?? 0) }
        for name in cullOrder { add(name, cull[name] ?? 0) }

        // stable sort by count, descending
        var indexed: [(pos: Int, name: String, count: Int)] = []
        for (i, name) in order.enumerated() { indexed.append((pos: i, name: name, count: merged[name] ?? 0)) }
        indexed.sort { a, b in
            if a.count != b.count { return a.count > b.count }
            return a.pos < b.pos
        }
        var result: [RReason] = []
        for (index, item) in indexed.enumerated() {
            result.append(RReason(name: item.name, count: item.count,
                                  percent: Double(item.count) * 100.0 / Double(total),
                                  color: palette[index % palette.count]))
        }
        return result
    }

    func reasonBlock(_ items: [RReason]) {
        if items.isEmpty {
            w.empty(AL.t("report_no_reasons"))
            return
        }
        let leftW = PDFWriter.contentW * 2.3 / 5.3
        let rightW = PDFWriter.contentW - leftW
        let legendW = rightW - 12
        let lw: [CGFloat] = [legendW * 0.4 / 5, legendW * 3 / 5, legendW * 1.6 / 5]
        let font = UIFont.systemFont(ofSize: 9)
        let boldFont = UIFont.systemFont(ofSize: 9, weight: .bold)

        var rowHeights: [CGFloat] = []
        var legendH: CGFloat = 0
        for item in items {
            let nameH = textHeightLine(item.name, font, lw[1] - 4) + 4
            let h = max(13, nameH)
            rowHeights.append(h)
            legendH += h
        }
        let leftH: CGFloat = 190 + 12
        let rightH = legendH + 12
        let blockH = max(leftH, rightH)
        w.ensure(blockH + 8)

        let top = w.y
        let x0 = w.x0
        w.strokeRect(CGRect(x: x0, y: top, width: leftW, height: blockH), RPal.border, 0.5)
        w.strokeRect(CGRect(x: x0 + leftW, y: top, width: rightW, height: blockH), RPal.border, 0.5)
        RChart.pie(w, x: x0 + 6, y: top + 6, side: 190, items: items.map { (percent: $0.percent, color: $0.color) })

        var ly = top + 6
        let lx = x0 + leftW + 6
        for (i, item) in items.enumerated() {
            let h = rowHeights[i]
            w.fill(CGRect(x: lx + 3, y: ly + 3, width: max(0, lw[0] - 6), height: max(0, h - 6)), item.color)
            let nameRect = CGRect(x: lx + lw[0], y: ly, width: lw[1], height: h)
            w.strokeRect(nameRect, RPal.border, 0.3)
            let nh = textHeightLine(item.name, font, lw[1] - 4)
            w.drawText(item.name, rect: CGRect(x: nameRect.minX + 2, y: ly + 2, width: lw[1] - 4, height: nh), font: font, color: RPal.dark)
            let valRect = CGRect(x: lx + lw[0] + lw[1], y: ly, width: lw[2], height: h)
            w.strokeRect(valRect, RPal.border, 0.3)
            let text = "\(Rpt.fmt(item.percent))% (\(item.count))"
            let vh = textHeightLine(text, boldFont, lw[2] - 4)
            w.drawText(text, rect: CGRect(x: valRect.minX + 2, y: ly + 2, width: lw[2] - 4, height: vh),
                       font: boldFont, color: RPal.dark, align: .right)
            ly += h
        }
        w.y = top + blockH + 8
    }

    // MARK: charts

    func placeChart(designH: CGFloat, title: String, labels: [String], days: [Int], layers: [RChartLayer],
                    legend: [(String, UIColor)], top: CGFloat, bottomGap: CGFloat) {
        let widthPt: CGFloat = 510
        let heightPt = designH * widthPt / 1080
        w.ensure(heightPt + 10)
        let x = w.x0
        let y = w.y
        RChart.draw(w, x: x, y: y, widthPt: widthPt, designH: designH, title: title, labels: labels, days: days,
                    layers: layers, legend: legend, topPx: top, bottomGap: bottomGap)
        w.strokeRect(CGRect(x: x, y: y, width: widthPt, height: heightPt), RPal.border, 0.5)
        w.y = y + heightPt + 10
    }

    func factNormChart(_ title: String, _ labels: [String], _ days: [Int], _ actual: [Double?], _ norm: [Double?]) {
        if !actual.contains(where: { $0 != nil }) && !norm.contains(where: { $0 != nil }) { return }
        let fact = RChartLayer(values: actual, color: RPal.teal, dashed: false, connectAcrossGaps: false,
                               dotRadius: 6, labelOffset: -18, labelTop: -18)
        let nrm = RChartLayer(values: norm, color: RPal.blue, dashed: true, connectAcrossGaps: true,
                              dotRadius: 6, labelOffset: 28, labelTop: -18)
        placeChart(designH: 340, title: title, labels: labels, days: days, layers: [fact, nrm],
                   legend: [(AL.t("report_fact"), RPal.teal), (AL.t("report_norm"), RPal.blue)], top: 100, bottomGap: 72)
    }

    // MARK: alerts

    func buildAlerts(missingDays: Int) -> [RAlert] {
        var alerts: [RAlert] = []

        if missingDays > 0 { alerts.append(RAlert(text: FO.f("report_alert_missing_days", missingDays), danger: false)) }

        var emptyDates: [String] = []
        for l in logs where l.feedKg <= 0 && l.waterL <= 0 && l.houseTempC <= 0 && l.humidityPct <= 0 && l.co2Ppm <= 0 {
            let d = Rpt.date(l.dateDayMillis)
            if !emptyDates.contains(d) { emptyDates.append(d) }
        }
        if !emptyDates.isEmpty {
            alerts.append(RAlert(text: FO.f("report_alert_empty_record", emptyDates.prefix(3).joined(separator: ", ")), danger: false))
        }

        func liveBirdsOn(_ dayMillis: Int) -> Int {
            var lost = 0
            for l in logs where l.dateDayMillis <= dayMillis { lost += l.deadBirds + l.culledBirds }
            var sold = 0
            let limit = endOfDay(dayMillis)
            for s in sells where s.dateMillis <= limit { sold += s.soldCount }
            return max(0, initialBirds - lost - sold)
        }

        if profile != nil {
            var rowsByDay: [Int: [DLEntry]] = [:]
            for l in logs { rowsByDay[l.dateDayMillis, default: []].append(l) }
            let keys = rowsByDay.keys.sorted()

            func consumption(_ metric: String, _ valueOf: (DLEntry) -> Double, _ textKey: String) {
                var count = 0
                var worst = 1.0
                for key in keys {
                    let rows = rowsByDay[key] ?? []
                    let actual = rows.reduce(0.0) { $0 + valueOf($1) }
                    let perBird = dayNorm(metric, growDayFor(key))?.targetValue
                    let live = liveBirdsOn(key)
                    if actual > 0, let perBird, perBird > 0, live > 0 {
                        let expected = perBird * Double(live) / 1000.0
                        let ratio = actual / expected
                        if ratio > 1.5 || ratio < 0.5 {
                            count += 1
                            worst = max(worst, ratio >= 1.0 ? ratio : 1.0 / ratio)
                        }
                    }
                }
                if count > 0 { alerts.append(RAlert(text: FO.f(textKey, count, Rpt.fmt(worst)), danger: false)) }
            }
            consumption("feed", { $0.feedKg }, "report_alert_feed_norm")
            consumption("water", { $0.waterL }, "report_alert_water_norm")
        }

        var climateBadCount = 0
        for l in logs {
            let day = growDayFor(l.dateDayMillis)
            if co2Bad(l, day) || humidityBad(l, day) || tempBad(l, day) { climateBadCount += 1 }
        }
        if climateBadCount > 0 { alerts.append(RAlert(text: FO.f("report_alert_climate", climateBadCount), danger: false)) }

        for sale in sells.sorted(by: { $0.dateMillis < $1.dateMillis }) where sale.soldCount > 0 && sale.totalWeightKg > 0 {
            let avgKg = sale.totalWeightKg / Double(sale.soldCount)
            let day = growDayFor(sale.dateMillis)
            let normG = dayNorm("weight", day)?.targetValue
            let suspicious: Bool
            if let ng = normG, ng > 0 {
                suspicious = avgKg * 1000.0 > ng * 2.0 || avgKg * 1000.0 < ng * 0.5
            } else {
                suspicious = avgKg > 8.0
            }
            if suspicious {
                let normText = normG.map { Rpt.fmt($0 / 1000.0) } ?? "-"
                alerts.append(RAlert(text: FO.f("report_alert_sale_weight", Rpt.date(sale.dateMillis), Rpt.fmt(avgKg), day, normText),
                                     danger: true))
            }
        }

        var diagnosed = 0
        for l in logs where l.deadBirds > 0 && !l.diagnosis.trimmingCharacters(in: .whitespaces).isEmpty { diagnosed += l.deadBirds }
        if diagnosed > 0 && inp.treatments.isEmpty && inp.disinfection.isEmpty {
            alerts.append(RAlert(text: FO.f("report_alert_no_treatment", diagnosed), danger: false))
        }

        return Array(alerts.prefix(8))
    }

    func attentionBlock(_ alerts: [RAlert]) {
        if alerts.isEmpty { return }
        let titleFont = UIFont.systemFont(ofSize: 11, weight: .bold)
        let itemFont = UIFont.systemFont(ofSize: 9.5)
        let inner = PDFWriter.contentW - 16
        let title = AL.t("report_attention_title")
        let titleH = textHeightLine(title, titleFont, inner)
        var h = 8 + titleH + 3
        var heights: [CGFloat] = []
        for a in alerts {
            let th = textHeightLine("\u{2022} " + a.text, itemFont, inner)
            heights.append(th)
            h += th + 2
        }
        h += 8
        w.ensure(h + 8)
        let top = w.y
        let hasDanger = alerts.contains(where: { $0.danger })
        w.fill(CGRect(x: w.x0, y: top, width: PDFWriter.contentW, height: h), hasDanger ? RPal.dangerBg : RPal.warningBg)
        w.strokeRect(CGRect(x: w.x0, y: top, width: PDFWriter.contentW, height: h), RPal.border, 0.5)
        var y = top + 8
        w.drawText(title, rect: CGRect(x: w.x0 + 8, y: y, width: inner, height: titleH), font: titleFont, color: RPal.dark)
        y += titleH + 3
        for (i, a) in alerts.enumerated() {
            w.drawText("\u{2022} " + a.text, rect: CGRect(x: w.x0 + 8, y: y, width: inner, height: heights[i]),
                       font: itemFont, color: a.danger ? RPal.red : RPal.dark)
            y += heights[i] + 2
        }
        w.y = top + h + 8
    }
}

private extension DayNorm {
    func withTarget(_ t: Double) -> DayNorm {
        var n = self
        n.targetValue = t
        return n
    }
}

// MARK: - Preview and share (Android: openPdf chooser)

struct PdfKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}

struct PdfPreviewView: View {
    let url: URL
    let onClose: () -> Void
    @State private var toastMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(action: onClose) {
                    AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
                }
                Text(AL.t("open_pdf"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AT.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(AT.tealText)
                        .frame(width: 48, height: 48)
                }
            }
            .padding(.horizontal, 6)
            PdfKitView(url: url)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .toast($toastMessage)
        .onAppear { toastMessage = AL.t("pdf_created") }
    }
}
