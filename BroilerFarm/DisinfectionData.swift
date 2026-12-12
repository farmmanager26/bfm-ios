import Foundation

// MARK: - Server model (/api/disinfection/records)

/// Android: DisinfectionEntity.
struct DisRecord: Decodable, Identifiable, Hashable {
    let clientDisinfectionId: Int
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Int
    let areaM2: Double
    let productName: String
    let dosage: String
    let method: String
    let disinfectantUsed: Double
    let disinfectantUnit: String
    let responsiblePerson: String
    let exposureHours: Double?

    var id: Int { clientDisinfectionId }

    enum CodingKeys: String, CodingKey {
        case clientDisinfectionId, houseNumber, flockNo, dateMillis, areaM2, productName, dosage, method
        case disinfectantUsed, disinfectantUnit, responsiblePerson, exposureHours
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientDisinfectionId = c.exactInt(.clientDisinfectionId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateMillis = c.exactInt(.dateMillis)
        areaM2 = c.dbl(.areaM2)
        productName = c.str(.productName)
        dosage = c.str(.dosage)
        method = c.str(.method)
        disinfectantUsed = c.dbl(.disinfectantUsed)
        disinfectantUnit = c.str(.disinfectantUnit)
        responsiblePerson = c.str(.responsiblePerson)
        exposureHours = (try? c.decodeIfPresent(Double.self, forKey: .exposureHours)) ?? nil
    }
}

// MARK: - Records + stock, loaded fresh

struct DisBundle {
    var records: [DisRecord] = []
    var pharmacy: [StPharm] = []
    var loaded = false

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> DisBundle {
        async let list: [DisRecord]? = fetch(api, "/api/disinfection/records")
        async let storage: StSnapshot? = fetch(api, "/api/storage")
        var bundle = DisBundle()
        bundle.records = (await list) ?? []
        bundle.pharmacy = (await storage)?.pharmacy ?? []
        bundle.loaded = true
        return bundle
    }

    private var disinfectants: [StPharm] {
        pharmacy.filter {
            $0.medicineType.lowercased() == "disinfectant" || StCat.storedMedType($0.medicineType) == "disinfectant"
        }
    }

    /// Android: getDistinctDisinfectantNames
    var productNames: [String] {
        var seen = Set<String>()
        var names: [String] = []
        for item in disinfectants {
            let n = item.medicineName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { names.append(n) }
        }
        return names.sorted { $0.lowercased() < $1.lowercased() }
    }

    /// Android: getLatestDisinfectantByName (newest delivery first).
    func latest(_ name: String) -> StPharm? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = disinfectants.sorted { a, b in
            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis > b.dateDayMillis }
            return a.clientPharmacyId > b.clientPharmacyId
        }
        if let exact = sorted.first(where: { $0.medicineName == wanted }) { return exact }
        return sorted.first { $0.medicineName.caseInsensitiveCompare(wanted) == .orderedSame }
    }
}

// MARK: - Dose maths (Android: DisinfectionRegistrationActivity helpers)

enum DisCalc {
    struct Dose {
        let medicineAmount: Double
        let medicineUnit: String
        let baseAmount: Double
        let baseUnit: String
        let target: String
    }

    static func unitCode(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "\u{43C}\u{43B}": return "ml"
        case "\u{43B}": return "l"
        case "\u{433}": return "g"
        case "\u{43A}\u{433}": return "kg"
        case "\u{43C}\u{B2}", "m\u{B2}", "m2", "\u{43C}2": return "m2"
        default: return value
        }
    }

    static func targetCode(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.contains("\u{43F}\u{43B}\u{43E}\u{449}") || value.contains("area") { return "area" }
        if value.contains("\u{432}\u{43E}\u{434}") || value == "air" { return "water" }
        if value.contains("feed") || value.contains("\u{43A}\u{43E}\u{440}\u{43C}") || value.contains("pakan") { return "feed" }
        if value.contains("bird") || value.contains("\u{43A}\u{443}\u{440}\u{447}\u{430}\u{442}") || value.contains("ayam") || value.contains("ekor") { return "birds" }
        if value.contains("\u{436}\u{438}\u{432}") && value.contains("\u{43C}\u{430}\u{441}") { return "body_weight" }
        return value
    }

    static func localUnit(_ code: String) -> String {
        switch code {
        case "ml": return AL.t("unit_ml")
        case "l": return AL.t("unit_l")
        case "g": return AL.t("unit_g")
        case "kg": return AL.t("unit_kg")
        case "m2": return AL.t("unit_m2")
        default: return code
        }
    }

    static func convert(_ value: Double, from: String, to: String) -> Double {
        let a = unitCode(from)
        let b = unitCode(to)
        if a == b { return value }
        if a == "l" && b == "ml" { return value * 1000 }
        if a == "ml" && b == "l" { return value / 1000 }
        if a == "kg" && b == "g" { return value * 1000 }
        if a == "g" && b == "kg" { return value / 1000 }
        return value
    }

    /// Android: trimDouble (whole numbers without decimals, otherwise two decimals).
    static func trim(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 { return String(Int(value)) }
        return String(format: "%.2f", value).replacingOccurrences(of: ".", with: DLNum.separator)
    }

    /// Android: formatSmart (records list).
    static func smart(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 { return String(Int(value)) }
        return String(format: "%.1f", value)
    }

    static func dose(_ item: StPharm) -> Dose? {
        guard let v1 = item.doseValue1, let v2 = item.doseValue2 else { return nil }
        let u1 = item.doseUnit1.trimmingCharacters(in: .whitespacesAndNewlines)
        let u2 = item.doseUnit2.trimmingCharacters(in: .whitespacesAndNewlines)
        if u1.isEmpty || u2.isEmpty { return nil }
        return Dose(medicineAmount: v1, medicineUnit: unitCode(u1), baseAmount: v2, baseUnit: unitCode(u2),
                    target: targetCode(item.doseTarget))
    }

    /// Android: formatDosageForUi
    static func dosageText(_ item: StPharm) -> String {
        guard let d = dose(item) else { return item.dosageText }
        let target = d.target == "area" ? AL.t("dosage_target_area") : d.target
        return AL.f("dosage_format_full", trim(d.medicineAmount), localUnit(d.medicineUnit),
                    trim(d.baseAmount), localUnit(d.baseUnit), target)
    }

    /// Android: calculateAutoDisinfectantUsed (amount in the unit of the dosage).
    static func autoUsed(_ item: StPharm, area: Double) -> (value: Double, unit: String)? {
        guard let d = dose(item), d.target == "area", d.baseAmount > 0 else { return nil }
        return (d.medicineAmount * (area / d.baseAmount), d.medicineUnit)
    }
}

// MARK: - Method list (Android: SharedPreferences "disinfection_dropdowns_<user>")

enum DisMethods {
    private static func key(_ uid: String) -> String { "bfm.disMethods.\(uid)" }

    private static var defaults: [String] {
        [AL.t("method_liquid_disinfection"), AL.t("method_spray_disinfection"),
         AL.t("method_foam_disinfection"), AL.t("method_dry_disinfection")]
    }

    static func normalized(_ list: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in list {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && seen.insert(name.lowercased()).inserted { out.append(name) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }

    static func load(_ uid: String) -> [String] {
        let custom = UserDefaults.standard.stringArray(forKey: key(uid)) ?? []
        return normalized(defaults + custom)
    }

    static func save(_ uid: String, _ list: [String]) {
        let builtIn = Set(defaults.map { $0.lowercased() })
        let custom = normalized(list).filter { !builtIn.contains($0.lowercased()) }
        UserDefaults.standard.set(custom, forKey: key(uid))
    }
}

// MARK: - Calls

enum DisApi {
    private static func body(id: Int?, house: String, flockNo: Int, day: Int, area: Double, product: String,
                             dosage: String, method: String, used: Double, unit: String,
                             responsible: String, exposure: Double?) -> [String: Any] {
        var json: [String: Any] = [
            "houseNumber": house,
            "flockNo": flockNo,
            "dateMillis": day,
            "areaM2": area,
            "productName": product,
            "dosage": dosage,
            "method": method,
            "disinfectantUsed": used,
            "disinfectantUnit": unit,
            "responsiblePerson": responsible,
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ]
        if let id { json["clientDisinfectionId"] = id }
        json["exposureHours"] = exposure ?? NSNull()
        return json
    }

    /// New record. Like Android: the stock is lowered first (the server keeps no balance of its own for this path),
    /// then the record is saved; if the record is refused, the stock is put back.
    static func create(_ api: ApiClient, stock: StPharm, used: Double, usedUnit: String,
                       house: String, flockNo: Int, day: Int, area: Double, product: String,
                       dosage: String, method: String, responsible: String, exposure: Double?) async throws {
        let amount = DisCalc.convert(used, from: usedUnit, to: stock.unit)
        var reduced = stock
        reduced.quantity = stock.quantity - amount
        let stamp = StFmt.nowMillis()
        try await api.sendJSON("PUT", "/api/storage/pharmacy", reduced.body(updatedAt: stamp))

        do {
            try await api.sendJSON("PUT", "/api/disinfection/records",
                                   body(id: StFmt.newId(), house: house, flockNo: flockNo, day: day, area: area,
                                        product: product, dosage: dosage, method: method, used: used,
                                        unit: usedUnit, responsible: responsible, exposure: exposure))
        } catch {
            _ = try? await api.sendJSON("PUT", "/api/storage/pharmacy", stock.body(updatedAt: max(StFmt.nowMillis(), stamp + 1)))
            throw error
        }
    }

    /// Edit: the server returns the old amount to the stock and takes the new one in the same transaction.
    static func edit(_ api: ApiClient, record: DisRecord, used: Double, usedUnit: String,
                     house: String, flockNo: Int, day: Int, area: Double, product: String,
                     dosage: String, method: String, responsible: String, exposure: Double?) async throws {
        _ = try await api.sendJSON("PUT", "/api/disinfection/records/\(record.clientDisinfectionId)/edit",
                                   body(id: nil, house: house, flockNo: flockNo, day: day, area: area,
                                        product: product, dosage: dosage, method: method, used: used,
                                        unit: usedUnit, responsible: responsible, exposure: exposure))
    }
}
