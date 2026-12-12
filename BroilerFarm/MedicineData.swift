import Foundation

// MARK: - Server models (/api/medicine/vaccinations, /api/medicine/treatments)

/// Android: VaccinationEntity.
struct MedVaccination: Decodable, Identifiable {
    let clientVaccinationId: Int
    let houseNumber: String
    let flockNo: Int?
    let dateDayMillis: Int
    let disease: String
    let vaccineName: String
    let dosage: String
    let method: String
    let usedDoses: Double

    var id: Int { clientVaccinationId }

    enum CodingKeys: String, CodingKey {
        case clientVaccinationId, houseNumber, flockNo, dateDayMillis, disease, vaccineName
        case dosage, method, usedDoses
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientVaccinationId = c.exactInt(.clientVaccinationId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = (try? c.decodeIfPresent(Int.self, forKey: .flockNo)) ?? nil
        dateDayMillis = c.exactInt(.dateDayMillis)
        disease = c.str(.disease)
        vaccineName = c.str(.vaccineName)
        dosage = c.str(.dosage)
        method = c.str(.method)
        usedDoses = c.dbl(.usedDoses)
    }
}

/// Android: TreatmentEntity.
struct MedTreatment: Decodable, Identifiable {
    let clientTreatmentId: Int
    let houseNumber: String
    let flockNo: Int?
    let startDateMillis: Int
    let disease: String
    let medicineName: String
    let dosage: String
    let usedAmount: Double
    let usedUnit: String
    let withdrawalDays: Int
    let withdrawalEndMillis: Int
    let treatmentDays: Int

    var id: Int { clientTreatmentId }

    enum CodingKeys: String, CodingKey {
        case clientTreatmentId, houseNumber, flockNo, startDateMillis, disease, medicineName, dosage
        case usedAmount, usedUnit, withdrawalDays, withdrawalEndMillis, treatmentDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientTreatmentId = c.exactInt(.clientTreatmentId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = (try? c.decodeIfPresent(Int.self, forKey: .flockNo)) ?? nil
        startDateMillis = c.exactInt(.startDateMillis)
        disease = c.str(.disease)
        medicineName = c.str(.medicineName)
        dosage = c.str(.dosage)
        usedAmount = c.dbl(.usedAmount)
        usedUnit = c.str(.usedUnit)
        withdrawalDays = c.int(.withdrawalDays)
        withdrawalEndMillis = c.exactInt(.withdrawalEndMillis)
        treatmentDays = c.int(.treatmentDays)
    }
}

// MARK: - Everything the medicine screens need, loaded fresh

struct MedBundle {
    var flocks: [Flock] = []
    var logs: [DLEntry] = []
    var sales: [SellRecord] = []
    var pharmacy: [StPharm] = []
    var profiles: [NormProfile] = []
    var catalogs: [StCatalogItem] = []
    var vaccinations: [MedVaccination] = []
    var treatments: [MedTreatment] = []
    var loaded = false

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> MedBundle {
        async let flockList: [Flock]? = fetch(api, "/api/v1/flock-states?includeDeleted=false")
        async let daily: DLSnapshot? = fetch(api, "/api/daily-log")
        async let sells: [SellRecord]? = fetch(api, "/api/sells")
        async let storage: StSnapshot? = fetch(api, "/api/storage")
        async let norms: [NormProfile]? = fetch(api, "/api/norm-profiles")
        async let catalogList: [StCatalogItem]? = fetch(api, "/api/medicine/catalogs")
        async let vaccs: [MedVaccination]? = fetch(api, "/api/medicine/vaccinations")
        async let treats: [MedTreatment]? = fetch(api, "/api/medicine/treatments")

        var bundle = MedBundle()
        bundle.flocks = ((await flockList) ?? []).filter { !$0.deleted }
        bundle.logs = (await daily)?.logs ?? []
        bundle.sales = (await sells) ?? []
        bundle.pharmacy = (await storage)?.pharmacy ?? []
        bundle.profiles = (await norms) ?? []
        bundle.catalogs = (await catalogList) ?? []
        bundle.vaccinations = (await vaccs) ?? []
        bundle.treatments = (await treats) ?? []
        bundle.loaded = true
        return bundle
    }

    /// Fresh copy with the lists the records screen and the stock checks need.
    func reloaded(_ api: ApiClient) async -> MedBundle {
        async let vaccs: [MedVaccination]? = MedBundle.fetch(api, "/api/medicine/vaccinations")
        async let treats: [MedTreatment]? = MedBundle.fetch(api, "/api/medicine/treatments")
        async let flockList: [Flock]? = MedBundle.fetch(api, "/api/v1/flock-states?includeDeleted=false")
        async let storage: StSnapshot? = MedBundle.fetch(api, "/api/storage")
        var copy = self
        if let v = await vaccs { copy.vaccinations = v }
        if let t = await treats { copy.treatments = t }
        if let f = await flockList { copy.flocks = f.filter { !$0.deleted } }
        if let s = await storage { copy.pharmacy = s.pharmacy }
        copy.loaded = true
        return copy
    }

    // MARK: flocks (Android: flockDao.getLastActiveFlockForHouse / getLastFlockForHouse)

    /// Status in production and birds left, newest flock first.
    func activeFlock(_ house: String) -> Flock? {
        flocks
            .filter { sameHouse($0.house, house) && isActive($0) && $0.currentBirdCount > 0 }
            .max { $0.flockNo < $1.flockNo }
    }

    func lastFlock(_ house: String) -> Flock? {
        flocks.filter { sameHouse($0.house, house) }.max { $0.flockNo < $1.flockNo }
    }

    /// Android: getFlockDayNumber
    func dayNumber(_ flock: Flock, dayMillis: Int) -> Int {
        guard let delivery = Days.parseDelivery(flock.deliveryDate) else { return 0 }
        let day = Date(timeIntervalSince1970: Double(dayMillis) / 1000)
        return max(0, Days.between(delivery, day))
    }

    /// Android: getActualBirdsForDay (deaths, culls and sales up to the selected day).
    func actualBirds(_ flock: Flock, dayMillis: Int) -> Int {
        var dead = 0
        var culled = 0
        for log in logs where sameHouse(log.houseNumber, flock.house) && log.flockNo == flock.flockNo
            && log.dateDayMillis <= dayMillis {
            dead += log.deadBirds
            culled += log.culledBirds
        }
        let sold = sales
            .filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo && $0.dateMillis <= dayMillis }
            .reduce(0) { $0 + $1.soldCount }
        let start = flock.initialBirdCount > 0 ? flock.initialBirdCount : flock.currentBirdCount + sold
        return max(0, start - dead - culled - sold)
    }

    // MARK: pharmacy (Android: storagePharmacyDao queries)

    private func isVaccine(_ item: StPharm) -> Bool {
        item.medicineType.lowercased() == "vaccine"
    }

    private static func newest(_ list: [StPharm], name: String) -> StPharm? {
        let sorted = list.sorted { a, b in
            if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis > b.dateDayMillis }
            return a.clientPharmacyId > b.clientPharmacyId
        }
        if let exact = sorted.first(where: { $0.medicineName == name }) { return exact }
        return sorted.first { $0.medicineName.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func distinct(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in names {
            let n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { out.append(n) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }

    /// Android: getDistinctVaccineNames
    var vaccineNames: [String] {
        MedBundle.distinct(pharmacy.filter { isVaccine($0) }.map { $0.medicineName })
    }

    /// Android: getDistinctTreatmentMedicineNames (target = treatment, still in stock)
    var treatmentNames: [String] {
        MedBundle.distinct(pharmacy.filter { $0.target.lowercased() == "treatment" && $0.quantity > 0 }.map { $0.medicineName })
    }

    func latestVaccine(_ name: String) -> StPharm? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return MedBundle.newest(pharmacy.filter { isVaccine($0) }, name: wanted)
    }

    /// Android: getLatestByMedicineName (any pharmacy row with that name).
    func latestMedicine(_ name: String) -> StPharm? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return MedBundle.newest(pharmacy, name: wanted)
    }

    // MARK: dose inputs for the selected house and day

    struct DoseInputs {
        var flock: Flock
        var dayNumber: Int
        var birds: Int
        var waterL: Double?
        var feedKg: Double?
        var weightG: Double?
    }

    private func normWeightG(cross: String, day: Int) -> Double? {
        if cross.trimmingCharacters(in: .whitespaces).isEmpty || day < 0 { return nil }
        let profile = NormEngine.effectiveProfile(profiles, cross: cross)
        if let value = NormEngine.interpolate(profile, metric: "weight", day: day)?.targetValue, value > 0 { return value }
        return nil
    }

    /// Android: calculateAutoMedicineUsedStructured (the part that collects the data).
    func doseInputs(house: String, dayMillis: Int) -> DoseInputs? {
        guard let flock = activeFlock(house) else { return nil }
        let day = dayNumber(flock, dayMillis: dayMillis)
        let birds = actualBirds(flock, dayMillis: dayMillis)

        let todays = logs.filter {
            sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo && $0.dateDayMillis == dayMillis
        }
        let water = todays.reduce(0.0) { $0 + $1.waterL }
        let feed = todays.reduce(0.0) { $0 + $1.feedKg }
        let weighed = logs
            .filter {
                sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo
                    && $0.dateDayMillis <= dayMillis && $0.weightG > 0
            }
            .max { a, b in
                if a.dateDayMillis != b.dateDayMillis { return a.dateDayMillis < b.dateDayMillis }
                return a.clientUpdatedAtMillis < b.clientUpdatedAtMillis
            }

        let fallbackWeight = normWeightG(cross: flock.cross, day: day)
        let fallbackWater = fallbackWeight.map { ($0 / 1000.0) * 0.18 * Double(birds) }
        let fallbackFeed = fallbackWeight.map { max(($0 / 1000.0) * 0.08, 0.01) * Double(birds) }

        return DoseInputs(flock: flock, dayNumber: day, birds: birds,
                          waterL: water > 0 ? Optional(water) : fallbackWater,
                          feedKg: feed > 0 ? Optional(feed) : fallbackFeed,
                          weightG: weighed?.weightG ?? fallbackWeight)
    }
}

// MARK: - Dose maths (Android: MedicineActivity helpers)

enum MedCalc {
    struct Dose {
        let medicineAmount: Double
        let medicineUnit: String
        let baseAmount: Double
        let baseUnit: String
        let target: String
    }

    /// Android: normalizeUnitCode
    static func unitCode(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "\u{B2}", with: "2")
            .replacingOccurrences(of: ".", with: "")

        if value == "ml" || value == "\u{43C}\u{43B}" || value.hasPrefix("millilit") { return "ml" }
        if value == "l" || value == "л" || value.hasPrefix("lit") || value.hasPrefix("літр") { return "l" }
        if value == "kg" || value == "\u{43A}\u{433}" || value.hasPrefix("kilogram")
            || value.hasPrefix("кілограм") { return "kg" }
        if value == "g" || value == "г" || value.hasPrefix("gram") || value.hasPrefix("грам") { return "g" }
        if value == "dose" || value == "doses" || value.hasPrefix("\u{434}\u{43E}\u{437}") || value == "dosis"
            || value.hasPrefix("dawk") { return "dose" }
        if value == "pcs" || value == "pc" || value.hasPrefix("\u{448}\u{442}") || value.hasPrefix("szt") || value == "buah" { return "pcs" }
        if value == "head" || value == "heads" || value == "bird" || value == "birds" || value == "chick" || value == "chicks"
            || value.hasPrefix("гол") || value.hasPrefix("курч")
            || value.hasPrefix("ptak") || value.hasPrefix("kurcz") || value == "ave" || value == "aves"
            || value == "pollo" || value == "pollos" || value == "ekor" || value.hasPrefix("anak ayam") { return "head" }
        if value == "m2" { return "m2" }
        return value
    }

    /// Android: normalizeTargetCode
    static func targetCode(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.isEmpty { return "" }
        func has(_ parts: String...) -> Bool { parts.contains { value.contains($0) } }

        if has("water", "вода", "води", "woda", "agua") || value == "air" { return "water" }
        if has("feed", "\u{43A}\u{43E}\u{440}\u{43C}", "pasz", "pienso", "alimento", "pakan") { return "feed" }
        if has("bird", "chick", "head", "гол", "курч", "птиц",
               "ptak", "kurcz", "szt", "pcs", "ave", "pollo", "ekor", "ayam") { return "birds" }
        if has("body weight", "live weight", "\u{432}\u{430}\u{433}\u{430}", "masa cia\u{142}a", "masa ciala",
               "peso corporal", "peso vivo", "bobot badan")
            || (value.contains("жив") && value.contains("мас"))
            || (value.contains("маса") && value.contains("тіл")) { return "body_weight" }
        if has("area", "площа", "powierzch", "superficie", "luas") { return "area" }
        return value
    }

    static func localUnit(_ code: String) -> String {
        switch code {
        case "ml": return AL.t("unit_ml")
        case "l": return AL.t("unit_l")
        case "g": return AL.t("unit_g")
        case "kg": return AL.t("unit_kg")
        case "dose": return AL.t("unit_doses")
        case "pcs", "head": return AL.t("unit_pcs")
        default: return code
        }
    }

    static func localTarget(_ code: String) -> String {
        switch code {
        case "water": return AL.t("dosage_target_water")
        case "feed": return AL.t("dosage_target_feed")
        case "birds": return AL.t("dosage_target_chicks")
        case "body_weight": return AL.t("dosage_target_body_weight")
        default: return code
        }
    }

    static func trim(_ value: Double) -> String { DisCalc.trim(value) }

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

    private static func toKg(_ value: Double, unit: String) -> Double {
        switch unitCode(unit) {
        case "kg": return value
        case "g": return value / 1000
        default: return value
        }
    }

    /// Android: buildStructuredDosage (the target chosen by the user wins over the base unit).
    static func build(medicine: Double, medicineUnit: String, base: Double, baseUnit: String, target: String) -> Dose? {
        if medicine <= 0 || base <= 0 || medicineUnit.trimmingCharacters(in: .whitespaces).isEmpty
            || baseUnit.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        let mUnit = unitCode(medicineUnit)
        let bUnit = unitCode(baseUnit)
        let t = targetCode(target)

        let final: String
        if t == "water" || t == "feed" || t == "birds" || t == "body_weight" {
            final = t
        } else if bUnit == "head" || bUnit == "pcs" || bUnit == "dose" {
            final = "birds"
        } else if bUnit == "l" || bUnit == "ml" {
            final = "water"
        } else if bUnit == "kg" || bUnit == "g" {
            final = "body_weight"
        } else {
            return nil
        }
        return Dose(medicineAmount: medicine, medicineUnit: mUnit, baseAmount: base, baseUnit: bUnit, target: final)
    }

    /// Android: parseStructuredDosageText ("1 g / 100 kg feed", "1000 dose / 1000 head chicks").
    static func parse(_ raw: String) -> Dose? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return nil }
        let pattern = #"^\s*([0-9]+(?:[.,][0-9]+)?)\s+([^\s/]+)\s*/\s*([0-9]+(?:[.,][0-9]+)?)\s+([^\s]+)(?:\s+(.+?))?\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(clean.startIndex..., in: clean)
        guard let m = regex.firstMatch(in: clean, range: range) else { return nil }
        func group(_ i: Int) -> String {
            guard i < m.numberOfRanges, let r = Range(m.range(at: i), in: clean) else { return "" }
            return String(clean[r])
        }
        guard let medicine = Double(group(1).replacingOccurrences(of: ",", with: ".")),
              let base = Double(group(3).replacingOccurrences(of: ",", with: ".")) else { return nil }
        return build(medicine: medicine, medicineUnit: group(2), base: base, baseUnit: group(4), target: group(5))
    }

    /// Android: StoragePharmacyEntity.toStructuredDosage
    static func structured(_ item: StPharm) -> Dose? {
        let u1 = item.doseUnit1.trimmingCharacters(in: .whitespacesAndNewlines)
        let u2 = item.doseUnit2.trimmingCharacters(in: .whitespacesAndNewlines)
        if let v1 = item.doseValue1, v1 > 0, let v2 = item.doseValue2, v2 > 0, !u1.isEmpty, !u2.isEmpty,
           let dose = build(medicine: v1, medicineUnit: u1, base: v2, baseUnit: u2,
                            target: item.doseTarget.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return dose
        }
        return parse(item.dosageText)
    }

    /// Android: formatDosageForUi
    static func dosageUi(_ item: StPharm) -> String {
        guard let d = structured(item) else { return item.dosageText }
        return AL.f("dosage_format_full", trim(d.medicineAmount), localUnit(d.medicineUnit),
                    trim(d.baseAmount), localUnit(d.baseUnit), localTarget(d.target))
    }

    /// Android: formatDosageLabel ("Dosage: ... · in stock ...")
    static func dosageLabel(_ item: StPharm) -> String {
        let dose = AL.f("dosage_label_prefix", dosageUi(item))
        let stock = AL.f("mx_in_stock", trim(item.quantity), localUnit(unitCode(item.unit)))
        return "\(dose) \u{B7} \(stock)"
    }

    /// Android: buildDosageTextForStorage
    static func storageText(_ d: Dose) -> String {
        "\(trim(d.medicineAmount)) \(d.medicineUnit) / \(trim(d.baseAmount)) \(d.baseUnit) \(d.target)"
    }

    /// Android: calculateAutoMedicineUsedStructured. nil = could not be calculated.
    static func autoUsed(_ dose: Dose, inputs: MedBundle.DoseInputs) -> (value: Double, unit: String)? {
        if inputs.birds <= 0 || dose.baseAmount <= 0 { return nil }
        let result: Double
        switch dose.target {
        case "water":
            guard let water = inputs.waterL else { return nil }
            result = dose.medicineAmount * (water / dose.baseAmount)
        case "feed":
            guard let feed = inputs.feedKg else { return nil }
            result = dose.medicineAmount * (feed / dose.baseAmount)
        case "birds":
            result = dose.medicineAmount * (Double(inputs.birds) / dose.baseAmount)
        case "body_weight":
            guard let weight = inputs.weightG else { return nil }
            let totalKg = (weight / 1000.0) * Double(inputs.birds)
            let baseKg = toKg(dose.baseAmount, unit: dose.baseUnit)
            if baseKg <= 0 { return nil }
            result = dose.medicineAmount * (totalKg / baseKg)
        default:
            return nil
        }
        if !(result > 0) || !result.isFinite { return nil }
        return (result, dose.medicineUnit)
    }

    /// Android (hard-coded Ukrainian) texts for a dose that cannot be calculated.
    static func failureText(_ target: String) -> String {
        switch target {
        case "body_weight":
            return "Не вдалося зберегти дозу. Перевір вагу птиці в щоденному журналі. Вага має бути в грамах."
        case "water":
            return "Не вдалося розрахувати дозу. Перевір воду за день або норматив."
        case "feed":
            return "Не вдалося розрахувати дозу. Перевір корм за день або норматив."
        case "birds":
            return "Не вдалося розрахувати дозу. Перевір кількість птиці."
        default:
            return "Не вдалося розрахувати автодозу. Перевір норму препарату."
        }
    }
}

// MARK: - Dropdown catalogs (Android: medicine_dropdowns_prefs + /api/medicine/catalogs)

enum MedCat {
    enum Kind {
        case disease, method, treatDisease

        var serverType: String {
            switch self {
            case .disease: return "VACCINATION_DISEASE"
            case .method: return "VACCINATION_METHOD"
            case .treatDisease: return "TREATMENT_DISEASE"
            }
        }

        var arrayName: String {
            switch self {
            case .disease: return "disease_list"
            case .method: return "vacc_method_list"
            case .treatDisease: return "treatment_disease_list"
            }
        }

        var addTitleKey: String {
            switch self {
            case .disease: return "dialog_add_disease"
            case .method: return "dialog_add_vaccination_method"
            case .treatDisease: return "dialog_add_treatment_disease"
            }
        }
    }

    private static func norm(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
            .lowercased()
    }

    static func isBuiltIn(_ kind: Kind, _ value: String) -> Bool {
        AL.list(kind.arrayName).contains { norm($0) == norm(value) }
    }

    /// Android: getMergedList = defaults + custom values, de-duplicated, sorted.
    static func list(_ kind: Kind, _ items: [StCatalogItem], removed: Set<String>) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let remote = items.filter { $0.catalogType == kind.serverType }.map { $0.value }
        for raw in AL.list(kind.arrayName) + remote {
            let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty || removed.contains(v.lowercased()) { continue }
            if seen.insert(v.lowercased()).inserted { out.append(v) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }

    /// Android: resolveCatalogId (by normalised value).
    static func ids(_ kind: Kind, value: String, in items: [StCatalogItem]) -> [Int] {
        let target = norm(value)
        return items.filter { $0.catalogType == kind.serverType && norm($0.value) == target }.map { $0.id }
    }
}

// MARK: - Calls (Android: MedicineSyncRepository)

enum MedApi {
    /// New vaccination. A dose above zero goes through the atomic website command, which lowers the stock in the same
    /// transaction and refuses it when there is not enough; a record without doses is only stored.
    static func createVaccination(_ api: ApiClient, house: String, flockNo: Int, day: Int, disease: String,
                                  vaccine: String, dosage: String, method: String, used: Double) async throws -> Int {
        let id = StFmt.newId()
        let body: [String: Any] = [
            "clientVaccinationId": id,
            "houseNumber": house,
            "flockNo": flockNo,
            "dateDayMillis": day,
            "disease": disease,
            "vaccineName": vaccine,
            "dosage": dosage,
            "method": method,
            "usedDoses": used,
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ]
        if used > 0 {
            _ = try await api.sendJSON("POST", "/api/medicine/vaccinations/web", body)
        } else {
            _ = try await api.sendJSON("PUT", "/api/medicine/vaccinations", body)
        }
        return id
    }

    static func createTreatment(_ api: ApiClient, house: String, flockNo: Int, start: Int, disease: String,
                                medicine: String, dosage: String, used: Double, unit: String,
                                withdrawalDays: Int, withdrawalEnd: Int, days: Int) async throws -> Int {
        let id = StFmt.newId()
        let body: [String: Any] = [
            "clientTreatmentId": id,
            "houseNumber": house,
            "flockNo": flockNo,
            "startDateMillis": start,
            "disease": disease,
            "medicineName": medicine,
            "dosage": dosage,
            "usedAmount": used,
            "usedUnit": unit,
            "withdrawalDays": withdrawalDays,
            "withdrawalEndMillis": withdrawalEnd,
            "treatmentDays": days,
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ]
        if used > 0 {
            _ = try await api.sendJSON("POST", "/api/medicine/treatments/web", body)
        } else {
            _ = try await api.sendJSON("PUT", "/api/medicine/treatments", body)
        }
        return id
    }

    /// The server returns the used amount to the pharmacy stock itself.
    static func deleteVaccination(_ api: ApiClient, id: Int) async throws {
        _ = try await api.send("DELETE", "/api/medicine/vaccinations/\(id)")
    }

    static func deleteTreatment(_ api: ApiClient, id: Int) async throws {
        _ = try await api.send("DELETE", "/api/medicine/treatments/\(id)")
    }

    static func putCatalog(_ api: ApiClient, _ kind: MedCat.Kind, _ value: String) async throws {
        _ = try await api.sendJSON("PUT", "/api/medicine/catalogs", [
            "catalogType": kind.serverType,
            "value": value,
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ])
    }

    static func deleteCatalog(_ api: ApiClient, id: Int) async {
        _ = try? await api.send("DELETE", "/api/medicine/catalogs/\(id)")
    }
}

// MARK: - Calendar links (Android: MedicineCalendarRepository.link / pending links)

enum MedCalendarLinks {
    private static let key = "bfm.medCalendarPending"

    private static func pending() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    private static func store(_ list: [String]) {
        UserDefaults.standard.set(list, forKey: key)
    }

    private static func send(_ api: ApiClient, eventId: Int, recordId: Int, day: Int) async throws {
        _ = try await api.sendJSON("POST", "/api/medicine/calendar/\(eventId)/link",
                                   ["recordId": recordId, "dateMillis": day])
    }

    /// Closes a planned event with the record just saved. Returns true when the server already knows about it.
    static func link(_ api: ApiClient, eventId: Int, recordId: Int, day: Int) async -> Bool {
        var list = pending()
        list.append("\(eventId)|\(recordId)|\(day)")
        store(list)
        await flush(api)
        return !pending().contains("\(eventId)|\(recordId)|\(day)")
    }

    /// Sends the links that could not be sent earlier; a refused one is dropped (never retried forever).
    static func flush(_ api: ApiClient) async {
        for entry in pending() {
            let p = entry.split(separator: "|").compactMap { Int($0) }
            if p.count != 3 {
                store(pending().filter { $0 != entry })
                continue
            }
            do {
                try await send(api, eventId: p[0], recordId: p[1], day: p[2])
                store(pending().filter { $0 != entry })
            } catch let error as ApiError {
                if (400...499).contains(error.status) && error.status != 401 && error.status != 403 {
                    store(pending().filter { $0 != entry })
                } else {
                    return
                }
            } catch {
                return
            }
        }
    }

    /// Event ids closed on the phone but not yet confirmed by the server.
    static var pendingEventIds: Set<Int> {
        Set(pending().compactMap { $0.split(separator: "|").first.flatMap { Int($0) } })
    }
}

// MARK: - Records list (Android: MedicineRecordUi built by MedicineRecordsActivity.loadAllRecords)

struct MedRow: Identifiable {
    let key: String
    let recordId: Int
    let isTreatment: Bool
    let type: String
    let house: String
    let flockNo: Int?
    let birds: Int
    let startMillis: Int
    let finishMillis: Int
    let name: String
    let doseLine: String
    let diagnosis: String
    let usedText: String
    let statusText: String
    let statusOngoing: Bool
    let isActive: Bool
    let percent: Int
    let withdrawalChip: String
    let withdrawalChipActive: Bool

    var id: String { key }

    var startText: String { StFmt.day(startMillis) }
    var finishText: String { StFmt.day(finishMillis) }

    static func addDays(_ millis: Int, _ days: Int) -> Int {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000)
        let moved = Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
        return Int(moved.timeIntervalSince1970 * 1000)
    }

    private static func formatDose(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 { return String(Int(value)) }
        return String(format: "%.2f", value).replacingOccurrences(of: ".", with: DLNum.separator)
    }

    private static func plain(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 { return String(Int(value)) }
        return "\(value)"
    }

    static func build(_ bundle: MedBundle) -> [MedRow] {
        let todayMillis = DLDay.millis(Date())
        var rows: [MedRow] = []

        for v in bundle.vaccinations {
            let flock = bundle.lastFlock(v.houseNumber)
            rows.append(MedRow(
                key: "v\(v.clientVaccinationId)", recordId: v.clientVaccinationId, isTreatment: false,
                type: AL.t("medicine_record_type_vaccination"), house: v.houseNumber, flockNo: v.flockNo,
                birds: flock?.currentBirdCount ?? Int(v.usedDoses),
                startMillis: v.dateDayMillis, finishMillis: v.dateDayMillis,
                name: v.vaccineName, doseLine: AL.f("dose_line_doses", v.dosage), diagnosis: v.disease,
                usedText: AL.f("medicine_used_doses_format", formatDose(v.usedDoses)),
                statusText: AL.t("mx_chip_done"), statusOngoing: false, isActive: false, percent: -1,
                withdrawalChip: "", withdrawalChipActive: false))
        }

        for t in bundle.treatments {
            let finish = addDays(t.startDateMillis, t.treatmentDays)
            let flock = bundle.lastFlock(t.houseNumber)
            let ongoing = t.treatmentDays > 0 && todayMillis >= t.startDateMillis && todayMillis < finish
            let planned = todayMillis < t.startDateMillis
            let withdrawalActive = t.withdrawalEndMillis > todayMillis
            let currentDay = Int((Double(todayMillis - t.startDateMillis) / 86_400_000.0).rounded(.towardZero)) + 1

            let status: String
            if planned { status = AL.t("mx_chip_planned") }
            else if ongoing { status = AL.f("mx_chip_ongoing", currentDay, t.treatmentDays) }
            else { status = AL.t("mx_chip_done") }

            let percent: Int
            if planned { percent = 0 }
            else if ongoing && t.treatmentDays > 0 { percent = currentDay * 100 / t.treatmentDays }
            else { percent = 100 }

            let endShort = DLDay.format(Date(timeIntervalSince1970: Double(t.withdrawalEndMillis) / 1000), "dd.MM")
            let chip: String
            if t.withdrawalDays <= 0 { chip = "" }
            else if withdrawalActive { chip = "\u{26A0} " + AL.f("mx_summary_withdrawal", endShort) }
            else { chip = AL.f("mx_chip_withdrawal_ended", endShort) }

            rows.append(MedRow(
                key: "t\(t.clientTreatmentId)", recordId: t.clientTreatmentId, isTreatment: true,
                type: AL.t("medicine_record_type_treatment"), house: t.houseNumber, flockNo: t.flockNo,
                birds: flock?.currentBirdCount ?? 0,
                startMillis: t.startDateMillis, finishMillis: finish,
                name: t.medicineName, doseLine: t.dosage, diagnosis: t.disease,
                usedText: "\(plain(t.usedAmount)) \(t.usedUnit)".trimmingCharacters(in: .whitespaces),
                statusText: status, statusOngoing: ongoing, isActive: ongoing || planned || withdrawalActive,
                percent: percent, withdrawalChip: chip, withdrawalChipActive: withdrawalActive))
        }

        return rows.sorted { a, b in
            if a.startMillis != b.startMillis { return a.startMillis > b.startMillis }
            return a.recordId > b.recordId
        }
    }
}
