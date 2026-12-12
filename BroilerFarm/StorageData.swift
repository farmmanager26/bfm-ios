import Foundation

// MARK: - Exact record ids
//
// Records created on Android carry random 63-bit ids. Decoding them through Double rounds them
// and the server would no longer find the record on edit / delete, so storage models read ids as Int.

extension KeyedDecodingContainer {
    func exactInt(_ key: Key) -> Int {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        let d = dbl(key)
        return d.isFinite && abs(d) < 9.2e18 ? Int(d) : 0
    }
}

// MARK: - Server models (/api/storage)

struct StFeed: Decodable, Identifiable {
    let clientFeedId: Int
    let houseNumber: String
    let dateDayMillis: Int
    let supplierName: String
    let feedType: String
    let siloNo: String
    let quantityKg: Double

    var id: Int { clientFeedId }

    enum CodingKeys: String, CodingKey {
        case clientFeedId, houseNumber, dateDayMillis, supplierName, feedType, siloNo, quantityKg
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientFeedId = c.exactInt(.clientFeedId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        dateDayMillis = c.exactInt(.dateDayMillis)
        supplierName = c.str(.supplierName)
        feedType = c.str(.feedType)
        siloNo = c.str(.siloNo)
        quantityKg = c.dbl(.quantityKg)
    }

    /// Body for PUT /api/storage/feed (Android: feedToJson).
    func body(quantity: Double, updatedAt: Int) -> [String: Any] {
        StFeed.body(id: clientFeedId, house: houseNumber, day: dateDayMillis, supplier: supplierName,
                    feedType: feedType, silo: siloNo, quantity: quantity, updatedAt: updatedAt)
    }

    static func body(id: Int, house: String, day: Int, supplier: String, feedType: String, silo: String,
                     quantity: Double, updatedAt: Int) -> [String: Any] {
        [
            "clientFeedId": id,
            "houseNumber": house,
            "dateDayMillis": day,
            "supplierName": supplier,
            "feedType": feedType,
            "siloNo": silo,
            "quantityKg": quantity,
            "clientUpdatedAtMillis": updatedAt
        ]
    }
}

struct StPharm: Decodable, Identifiable {
    var clientPharmacyId: Int
    var houseNumber: String
    var dateDayMillis: Int
    var category: String
    var target: String
    var medicineType: String
    var medicineName: String
    var quantity: Double
    var unit: String
    var veterinarianName: String
    var withdrawalDays: Int
    var doseValue1: Double?
    var doseUnit1: String
    var doseValue2: Double?
    var doseUnit2: String
    var doseTarget: String
    var dosageText: String

    var id: Int { clientPharmacyId }

    enum CodingKeys: String, CodingKey {
        case clientPharmacyId, houseNumber, dateDayMillis, category, target, medicineType, medicineName
        case quantity, unit, veterinarianName, withdrawalDays, doseValue1, doseUnit1, doseValue2, doseUnit2
        case doseTarget, dosageText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientPharmacyId = c.exactInt(.clientPharmacyId)
        houseNumber = c.str(.houseNumber)
        dateDayMillis = c.exactInt(.dateDayMillis)
        category = c.str(.category)
        target = c.str(.target)
        medicineType = c.str(.medicineType)
        medicineName = c.str(.medicineName)
        quantity = c.dbl(.quantity)
        unit = c.str(.unit)
        veterinarianName = c.str(.veterinarianName)
        withdrawalDays = c.int(.withdrawalDays)
        doseValue1 = (try? c.decodeIfPresent(Double.self, forKey: .doseValue1)) ?? nil
        doseUnit1 = c.str(.doseUnit1)
        doseValue2 = (try? c.decodeIfPresent(Double.self, forKey: .doseValue2)) ?? nil
        doseUnit2 = c.str(.doseUnit2)
        doseTarget = c.str(.doseTarget)
        dosageText = c.str(.dosageText)
    }

    init(id: Int, house: String, day: Int, category: String, target: String, medicineType: String,
         medicineName: String, quantity: Double, unit: String, vet: String, withdrawalDays: Int,
         dose1: Double?, unit1: String, dose2: Double?, unit2: String, doseTarget: String, dosageText: String) {
        clientPharmacyId = id
        houseNumber = house
        dateDayMillis = day
        self.category = category
        self.target = target
        self.medicineType = medicineType
        self.medicineName = medicineName
        self.quantity = quantity
        self.unit = unit
        veterinarianName = vet
        self.withdrawalDays = withdrawalDays
        doseValue1 = dose1
        doseUnit1 = unit1
        doseValue2 = dose2
        doseUnit2 = unit2
        self.doseTarget = doseTarget
        self.dosageText = dosageText
    }

    /// Body for PUT /api/storage/pharmacy (Android: pharmacyToJson).
    func body(updatedAt: Int) -> [String: Any] {
        var json: [String: Any] = [
            "clientPharmacyId": clientPharmacyId,
            "houseNumber": houseNumber,
            "dateDayMillis": dateDayMillis,
            "category": category,
            "target": target,
            "medicineType": medicineType,
            "medicineName": medicineName,
            "quantity": quantity,
            "unit": unit,
            "veterinarianName": veterinarianName,
            "withdrawalDays": withdrawalDays,
            "doseUnit1": doseUnit1,
            "doseUnit2": doseUnit2,
            "doseTarget": doseTarget,
            "dosageText": dosageText,
            "clientUpdatedAtMillis": updatedAt
        ]
        json["doseValue1"] = doseValue1 ?? NSNull()
        json["doseValue2"] = doseValue2 ?? NSNull()
        return json
    }
}

struct StCatalogItem: Decodable {
    let id: Int
    let catalogType: String
    let value: String

    enum CodingKeys: String, CodingKey { case id, catalogType, value }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.exactInt(.id)
        catalogType = c.str(.catalogType)
        value = c.str(.value)
    }
}

struct StSale: Decodable {
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Int
    let cycleFinished: Bool

    enum CodingKeys: String, CodingKey { case houseNumber, flockNo, dateMillis, cycleFinished }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateMillis = c.exactInt(.dateMillis)
        cycleFinished = c.flag(.cycleFinished)
    }
}

/// Names only: used to block deleting a medicine that is already used somewhere.
struct StNamed: Decodable {
    let name: String

    enum CodingKeys: String, CodingKey { case medicineName, vaccineName }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let medicine = c.str(.medicineName)
        name = medicine.isEmpty ? c.str(.vaccineName) : medicine
    }
}

struct StSnapshot: Decodable {
    let feed: [StFeed]
    let feedUsage: [DLFeedUsage]
    let pharmacy: [StPharm]

    enum CodingKeys: String, CodingKey { case feed, feedUsage, pharmacy }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        feed = (try? c.decodeIfPresent([StFeed].self, forKey: .feed)) ?? []
        feedUsage = (try? c.decodeIfPresent([DLFeedUsage].self, forKey: .feedUsage)) ?? []
        pharmacy = (try? c.decodeIfPresent([StPharm].self, forKey: .pharmacy)) ?? []
    }
}

// MARK: - Silo contents as the server calculates them (GET /api/storage/silo-balance)
//
// One calculation for the Android app, this app and the website. Fields the server sends
// are all optional here: an older server or an odd answer simply means "use the local numbers".

struct StSiloServer: Decodable {
    let siloNo: String
    let contentKg: Double
    let overdrawnKg: Double
    let daysLeft: Int?

    enum CodingKeys: String, CodingKey { case siloNo, contentKg, overdrawnKg, daysLeft }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        siloNo = (try? c.decodeIfPresent(String.self, forKey: .siloNo)) ?? ""
        contentKg = (try? c.decodeIfPresent(Double.self, forKey: .contentKg)) ?? 0
        overdrawnKg = (try? c.decodeIfPresent(Double.self, forKey: .overdrawnKg)) ?? 0
        daysLeft = (try? c.decodeIfPresent(Int.self, forKey: .daysLeft)) ?? nil
    }
}

struct StSiloServerHouse: Decodable {
    let houseNumber: String
    let silos: [StSiloServer]

    enum CodingKeys: String, CodingKey { case houseNumber, silos }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houseNumber = (try? c.decodeIfPresent(String.self, forKey: .houseNumber)) ?? ""
        silos = (try? c.decodeIfPresent([StSiloServer].self, forKey: .silos)) ?? []
    }
}

struct StSiloBalanceSnapshot: Decodable {
    let houses: [StSiloServerHouse]

    enum CodingKeys: String, CodingKey { case houses }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houses = (try? c.decodeIfPresent([StSiloServerHouse].self, forKey: .houses)) ?? []
    }

    /// "house|silo number" -> what the server says.
    var byKey: [String: StSiloServer] {
        var map: [String: StSiloServer] = [:]
        for house in houses {
            for silo in house.silos {
                map[StSiloServer.key(house: house.houseNumber, silo: silo.siloNo)] = silo
            }
        }
        return map
    }
}

extension StSiloServer {
    /// Same silo however it is written: "1", "Silo 1" -> "1".
    static func key(house: String, silo: String) -> String {
        let s = silo.trimmingCharacters(in: .whitespaces).lowercased()
        let digits = s.split(whereSeparator: { !$0.isNumber }).first.map(String.init)
        return house.trimmingCharacters(in: .whitespaces).lowercased() + "|" + (digits ?? s)
    }
}

// MARK: - Everything the storage screens read

struct StorageBundle {
    var feed: [StFeed] = []
    var pharmacy: [StPharm] = []
    var logs: [DLEntry] = []
    var catalogs: [StCatalogItem] = []
    var sales: [StSale] = []
    var usedMedicineNames: Set<String> = []
    /// Silo contents from the server; empty when it could not be reached (local numbers are used).
    var siloServer: [String: StSiloServer] = [:]
    var loaded = false

    /// Android: sumInSiloTo(userId, house, silo, toDay)
    func delivered(house: String, silo: String, to day: Int) -> Double {
        feed.filter { sameHouse($0.houseNumber, house) && $0.siloNo == silo && $0.dateDayMillis <= day }
            .reduce(0) { $0 + $1.quantityKg }
    }

    /// Android: sumConsumedFeedToBySilo(userId, house, silo, toDay)
    func consumed(house: String, silo: String, to day: Int) -> Double {
        logs.filter { sameHouse($0.houseNumber, house) && $0.siloNo == silo && $0.dateDayMillis <= day }
            .reduce(0) { $0 + $1.feedKg }
    }

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> StorageBundle {
        async let storage: StSnapshot? = fetch(api, "/api/storage")
        async let daily: DLSnapshot? = fetch(api, "/api/daily-log")
        async let catalog: [StCatalogItem]? = fetch(api, "/api/storage/catalogs")
        async let sells: [StSale]? = fetch(api, "/api/sells")
        async let treatments: [StNamed]? = fetch(api, "/api/medicine/treatments")
        async let vaccinations: [StNamed]? = fetch(api, "/api/medicine/vaccinations")
        async let siloBalance: StSiloBalanceSnapshot? = fetch(api, "/api/storage/silo-balance?toDayMillis=\(DLDay.millis(Date()))")

        var bundle = StorageBundle()
        if let s = await storage {
            bundle.feed = s.feed
            bundle.pharmacy = s.pharmacy
        }
        if let d = await daily { bundle.logs = d.logs }
        bundle.catalogs = (await catalog) ?? []
        bundle.sales = (await sells) ?? []
        var used = Set<String>()
        for n in (await treatments) ?? [] { used.insert(n.name.lowercased()) }
        for n in (await vaccinations) ?? [] { used.insert(n.name.lowercased()) }
        for l in bundle.logs where !l.medicineName.isEmpty { used.insert(l.medicineName.lowercased()) }
        bundle.usedMedicineNames = used
        bundle.siloServer = (await siloBalance)?.byKey ?? [:]
        bundle.loaded = true
        return bundle
    }
}

// MARK: - Catalog values (Android: StorageSyncRepository canonical / localized helpers)

enum StCat {
    static let supplier = "FEED_SUPPLIER"
    static let feedType = "FEED_TYPE"
    static let medType = "MEDICINE_TYPE"
    static let medName = "MEDICINE_NAME"
    static let vet = "VETERINARIAN"

    enum Kind: CaseIterable {
        case suppliers, feedTypes, medTypes, medNames, vets

        var serverType: String {
            switch self {
            case .suppliers: return StCat.supplier
            case .feedTypes: return StCat.feedType
            case .medTypes: return StCat.medType
            case .medNames: return StCat.medName
            case .vets: return StCat.vet
            }
        }
    }

    private static func norm(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
            .lowercased()
    }

    private static let feedCodes: [(code: String, key: String)] = [
        ("starter", "feed_type_starter"), ("grower", "feed_type_grower"), ("finisher", "feed_type_finisher")
    ]

    private static let medCodes: [(code: String, key: String, extra: [String])] = [
        ("antibiotic", "med_type_antibiotic", ["антибіотик"]),
        ("vaccine", "med_type_vaccine", ["вакцина"]),
        ("vitamin", "med_type_vitamin", ["вітамін"]),
        ("disinfectant", "med_type_disinfectant", ["дезінфікант", "дезинфектант"]),
        ("probiotic", "med_type_probiotic", []),
        ("coccidiostat", "med_type_coccidiostat", []),
        ("enzyme", "med_type_enzyme", []),
        ("acidifier", "med_type_acidifier", []),
        ("electrolyte", "med_type_electrolyte", []),
        ("painkiller", "med_type_painkiller", [])
    ]

    static func canonicalFeedType(_ value: String) -> String {
        let v = norm(value)
        for item in feedCodes where v == item.code || v == norm(AL.t(item.key)) { return item.code }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Server value or stored text -> the text shown in the app.
    static func localizedFeedType(_ value: String) -> String {
        let v = norm(value)
        for item in feedCodes where v == item.code { return AL.t(item.key) }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func canonicalMedType(_ value: String) -> String {
        let v = norm(value)
        for item in medCodes where v == item.code || v == norm(AL.t(item.key)) || item.extra.contains(v) {
            return item.code
        }
        return v
    }

    static func localizedMedType(_ value: String) -> String {
        let v = norm(value)
        for item in medCodes where v == item.code { return AL.t(item.key) }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Android (StorageActivity.normalizeMedicineType): only four types have a stored code.
    static func storedMedType(_ raw: String) -> String {
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch v {
        case "антибіотик", "antibiotic": return "antibiotic"
        case "вакцина", "vaccine": return "vaccine"
        case "вітамін", "vitamin": return "vitamin"
        case "дезінфікант", "disinfectant", "дезинфектант": return "disinfectant"
        default: return v
        }
    }

    /// Android (StorageActivity.localizeMedicineType)
    static func displayMedType(_ code: String) -> String {
        switch code {
        case "antibiotic": return AL.t("med_type_antibiotic")
        case "vaccine": return AL.t("med_type_vaccine")
        case "vitamin": return AL.t("med_type_vitamin")
        case "disinfectant": return AL.t("med_type_disinfectant")
        default: return code
        }
    }

    static func defaults(_ kind: Kind) -> [String] {
        switch kind {
        case .feedTypes:
            return ["feed_type_starter", "feed_type_grower", "feed_type_finisher"].map { AL.t($0) }
        case .medTypes:
            return medCodes.map { AL.t($0.key) }
        case .medNames:
            return ["med_name_enrofloxacin", "med_name_amoxicillin", "med_name_vit_c"].map { AL.t($0) }
        case .suppliers, .vets:
            return []
        }
    }

    static func isBuiltIn(_ kind: Kind, _ value: String) -> Bool {
        defaults(kind).contains { $0.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(value.trimmingCharacters(in: .whitespaces)) == .orderedSame }
    }

    static func toServer(_ kind: Kind, _ raw: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "" }
        switch kind {
        case .feedTypes: return canonicalFeedType(clean)
        case .medTypes: return canonicalMedType(clean)
        default: return clean
        }
    }

    static func fromServer(_ kind: Kind, _ raw: String) -> String {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .feedTypes: return localizedFeedType(clean)
        case .medTypes: return localizedMedType(clean)
        default: return clean
        }
    }

    /// Android: loadList = defaults + synced custom values, de-duplicated, sorted.
    static func list(_ kind: Kind, _ items: [StCatalogItem], removed: Set<String> = []) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let fromServer = items.filter { $0.catalogType == kind.serverType }.map { self.fromServer(kind, $0.value) }
        for raw in defaults(kind) + fromServer {
            let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty || removed.contains(v.lowercased()) { continue }
            if seen.insert(v.lowercased()).inserted { out.append(v) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }

    /// Server value of one catalog row, for deleting it by value (Android: deleteRemoteCatalogByValue).
    static func ids(_ kind: Kind, value: String, in items: [StCatalogItem]) -> [Int] {
        let target = norm(toServer(kind, value))
        return items.filter { $0.catalogType == kind.serverType && (norm($0.value) == target || norm(fromServer(kind, $0.value)) == norm(value)) }
            .map { $0.id }
    }
}

// MARK: - Silo helpers

enum StSilo {
    /// Android (StorageActivity.parseSiloCapacitiesFromInfo): first two numbers of every line / ';' part.
    static func capacities(_ info: String) -> [String: Double] {
        var result: [String: Double] = [:]
        if info.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return result }
        let parts = info.components(separatedBy: CharacterSet(charactersIn: "\n;"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?"#) else { return result }
        for line in parts {
            let range = NSRange(line.startIndex..., in: line)
            let numbers = regex.matches(in: line, range: range).compactMap { m -> String? in
                Range(m.range, in: line).map { String(line[$0]).replacingOccurrences(of: ",", with: ".") }
            }
            if numbers.count < 2 { continue }
            if let no = Double(numbers[0]), let cap = Double(numbers[1]) {
                result[String(Int(no))] = cap
            }
        }
        return result
    }

    static func numbers(_ info: String) -> [String] {
        capacities(info).keys.sorted { (Int($0) ?? 999_999) < (Int($1) ?? 999_999) }
    }
}

// MARK: - Formatting

enum StFmt {
    /// Android: NumberFormat, grouping, at most one decimal.
    static func qty(_ value: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: AL.code)
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 1
        f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// dd.MM.yy from a day in milliseconds.
    static func day(_ millis: Int) -> String {
        DLDay.format(Date(timeIntervalSince1970: Double(millis) / 1000), "dd.MM.yy")
    }

    /// Android: trimDouble in StoragePharmacyHistoryAdapter.
    static func trimmed(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    /// New record id: milliseconds * 1000 + random, still below 2^53 so the website reads it exactly.
    static func newId() -> Int {
        Int(Date().timeIntervalSince1970 * 1000) * 1000 + Int.random(in: 0..<1000)
    }

    static func nowMillis() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

    /// Message of a refused request: the server text when there is one.
    static func reason(_ error: Error) -> String {
        if let api = error as? ApiError {
            if api.status == 0 || api.status >= 500 || api.status == 401 || api.status == 403 {
                return api.errorDescription ?? "HTTP \(api.status)"
            }
            let text = api.body.trimmingCharacters(in: .whitespacesAndNewlines)
            if let data = text.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let message = (obj["message"] as? String) ?? (obj["error"] as? String), !message.isEmpty {
                return message
            }
            return text.isEmpty ? "HTTP \(api.status)" : String(text.prefix(300))
        }
        if error is URLError { return PX.t("p20_load_offline") }
        return error.localizedDescription
    }
}
