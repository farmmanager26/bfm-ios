import Foundation

/// Norm profiles (Android: NormProfileRepository). Server: GET /api/norm-profiles.
struct NormPoint: Decodable, Hashable {
    var metric: String
    var day: Int
    var targetValue: Double?
    var warningMin: Double?
    var warningMax: Double?
    var criticalMin: Double?
    var criticalMax: Double?

    enum CodingKeys: String, CodingKey {
        case metric, day, targetValue, warningMin, warningMax, criticalMin, criticalMax
    }

    init(metric: String, day: Int, targetValue: Double? = nil, warningMin: Double? = nil,
         warningMax: Double? = nil, criticalMin: Double? = nil, criticalMax: Double? = nil) {
        self.metric = metric
        self.day = day
        self.targetValue = targetValue
        self.warningMin = warningMin
        self.warningMax = warningMax
        self.criticalMin = criticalMin
        self.criticalMax = criticalMax
    }

    /// JSON body of one checkpoint for POST/PUT /api/norm-profiles (null limits are left out, like Gson does).
    var json: [String: Any] {
        var d: [String: Any] = ["metric": metric, "day": day]
        if let targetValue { d["targetValue"] = targetValue }
        if let warningMin { d["warningMin"] = warningMin }
        if let warningMax { d["warningMax"] = warningMax }
        if let criticalMin { d["criticalMin"] = criticalMin }
        if let criticalMax { d["criticalMax"] = criticalMax }
        return d
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        metric = c.str(.metric)
        day = c.int(.day)
        targetValue = NormPoint.opt(c, .targetValue)
        warningMin = NormPoint.opt(c, .warningMin)
        warningMax = NormPoint.opt(c, .warningMax)
        criticalMin = NormPoint.opt(c, .criticalMin)
        criticalMax = NormPoint.opt(c, .criticalMax)
    }

    private static func opt(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return value }
        if let text = try? c.decodeIfPresent(String.self, forKey: key), let value = Double(text) { return value }
        return nil
    }
}

struct NormProfile: Decodable {
    let id: Int?
    let basedOnKey: String?
    let profileKey: String
    let name: String
    let crossName: String
    let sourceType: String
    let editable: Bool
    let active: Bool
    let clientUpdatedAtMillis: Double
    let points: [NormPoint]

    enum CodingKeys: String, CodingKey {
        case id, basedOnKey
        case profileKey, name, crossName, sourceType, editable, active, clientUpdatedAtMillis, points
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? nil
        let based = (try? c.decodeIfPresent(String.self, forKey: .basedOnKey)) ?? nil
        basedOnKey = (based ?? "").isEmpty ? nil : based
        profileKey = c.str(.profileKey)
        name = c.str(.name)
        crossName = c.str(.crossName)
        sourceType = c.str(.sourceType)
        editable = c.flag(.editable)
        // "active" defaults to true when the server omits it
        if let value = try? c.decodeIfPresent(Bool.self, forKey: .active) { active = value } else { active = true }
        clientUpdatedAtMillis = c.dbl(.clientUpdatedAtMillis)
        points = (try? c.decodeIfPresent([NormPoint].self, forKey: .points)) ?? []
    }
}

struct DayNorm {
    var metric: String
    var day: Int
    var targetValue: Double?
    var warningMin: Double?
    var warningMax: Double?
    var criticalMin: Double?
    var criticalMax: Double?

    func scaled(_ k: Double) -> DayNorm {
        var n = self
        n.targetValue = targetValue.map { $0 * k }
        n.warningMin = warningMin.map { $0 * k }
        n.warningMax = warningMax.map { $0 * k }
        n.criticalMin = criticalMin.map { $0 * k }
        n.criticalMax = criticalMax.map { $0 * k }
        return n
    }
}

enum NormStatus { case normal, warning, critical, unknown }

enum NormEngine {
    static func normalizeCross(_ raw: String) -> String {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let compact = String(lowered.unicodeScalars.filter { ($0.value >= 97 && $0.value <= 122) || ($0.value >= 48 && $0.value <= 57) })
        if compact.hasPrefix("ross308") { return "ross308" }
        if compact.hasPrefix("cobb500") { return "cobb500" }
        if compact == "hubbard" || compact.hasPrefix("hubbardefficiencyplus") { return "hubbardefficiencyplus" }
        return compact
    }

    private static func normalizeMetric(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "co₂", with: "co2")
    }

    static func effectiveProfile(_ profiles: [NormProfile], cross: String) -> NormProfile? {
        let wanted = normalizeCross(cross)
        if wanted.isEmpty { return nil }
        let matching = profiles.filter { $0.active && normalizeCross($0.crossName) == wanted }
        let custom = matching
            .filter { $0.editable || $0.sourceType.uppercased() == "CUSTOM" }
            .max(by: { $0.clientUpdatedAtMillis < $1.clientUpdatedAtMillis })
        if let custom { return custom }
        if let builtIn = matching.first(where: { !$0.editable }) { return builtIn }
        return matching.first
    }

    static func interpolate(_ profile: NormProfile?, metric: String, day: Int) -> DayNorm? {
        guard let profile else { return nil }
        let wanted = normalizeMetric(metric)
        let points = profile.points.filter { normalizeMetric($0.metric) == wanted }.sorted { $0.day < $1.day }
        if points.isEmpty { return nil }
        let safeDay = max(0, day)

        if let exact = points.first(where: { $0.day == safeDay }) { return make(exact, safeDay, wanted) }
        let lower = points.last(where: { $0.day < safeDay })
        let upper = points.first(where: { $0.day > safeDay })
        guard let lower else { return make(points[0], safeDay, wanted) }
        guard let upper else { return make(points[points.count - 1], safeDay, wanted) }

        let span = Double(upper.day - lower.day)
        if span <= 0 { return make(lower, safeDay, wanted) }
        let ratio = Double(safeDay - lower.day) / span
        return sane(DayNorm(
            metric: wanted, day: safeDay,
            targetValue: lerp(lower.targetValue, upper.targetValue, ratio),
            warningMin: lerp(lower.warningMin, upper.warningMin, ratio),
            warningMax: lerp(lower.warningMax, upper.warningMax, ratio),
            criticalMin: lerp(lower.criticalMin, upper.criticalMin, ratio),
            criticalMax: lerp(lower.criticalMax, upper.criticalMax, ratio)
        ))
    }

    static func classify(_ value: Double?, _ norm: DayNorm?) -> NormStatus {
        guard let value, value.isFinite, let norm else { return .unknown }
        if let m = norm.criticalMin, value < m { return .critical }
        if let m = norm.criticalMax, value > m { return .critical }
        if let m = norm.warningMin, value < m { return .warning }
        if let m = norm.warningMax, value > m { return .warning }
        return .normal
    }

    private static func make(_ p: NormPoint, _ day: Int, _ metric: String) -> DayNorm {
        sane(DayNorm(metric: metric, day: day, targetValue: p.targetValue, warningMin: p.warningMin,
                     warningMax: p.warningMax, criticalMin: p.criticalMin, criticalMax: p.criticalMax))
    }

    /// A tolerance band has to contain its own target (Android: DayNorm.sane).
    private static func sane(_ n: DayNorm) -> DayNorm {
        guard let t = n.targetValue else { return n }
        var r = n
        r.warningMin = n.warningMin.map { min($0, t) }
        r.warningMax = n.warningMax.map { max($0, t) }
        r.criticalMin = n.criticalMin.map { min($0, r.warningMin ?? t) }
        r.criticalMax = n.criticalMax.map { max($0, r.warningMax ?? t) }
        return r
    }

    private static func lerp(_ a: Double?, _ b: Double?, _ ratio: Double) -> Double? {
        guard let a, let b else { return nil }
        return a + (b - a) * min(1, max(0, ratio))
    }
}
