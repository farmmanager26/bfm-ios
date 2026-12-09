import Foundation

// MARK: - Server models for the Daily Log screen

struct DLEntry: Decodable, Identifiable {
    let clientLogId: Int
    let houseNumber: String
    let flockNo: Int
    let dateDayMillis: Int
    let timeOfDay: String
    let weightG: Double
    let waterL: Double
    let feedKg: Double
    let siloNo: String
    let deadBirds: Int
    let diagnosis: String
    let culledBirds: Int
    let cullingReason: String
    let humidityPct: Double
    let houseTempC: Double
    let co2Ppm: Double
    let activeTreatmentId: Int?
    let medicineName: String
    let medicineUnit: String
    let actualMedicineUsed: Double
    let clientUpdatedAtMillis: Int

    var id: Int { clientLogId }
    var losses: Int { deadBirds + culledBirds }

    enum CodingKeys: String, CodingKey {
        case clientLogId, houseNumber, flockNo, dateDayMillis, timeOfDay, weightG, waterL, feedKg, siloNo
        case deadBirds, diagnosis, culledBirds, cullingReason, humidityPct, houseTempC, co2Ppm
        case activeTreatmentId, medicineName, medicineUnit, actualMedicineUsed, clientUpdatedAtMillis
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientLogId = c.int(.clientLogId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateDayMillis = c.int(.dateDayMillis)
        timeOfDay = c.str(.timeOfDay).lowercased()
        weightG = c.dbl(.weightG)
        waterL = c.dbl(.waterL)
        feedKg = c.dbl(.feedKg)
        siloNo = c.str(.siloNo)
        deadBirds = c.int(.deadBirds)
        diagnosis = c.str(.diagnosis)
        culledBirds = c.int(.culledBirds)
        cullingReason = c.str(.cullingReason)
        humidityPct = c.dbl(.humidityPct)
        houseTempC = c.dbl(.houseTempC)
        co2Ppm = c.dbl(.co2Ppm)
        if (try? c.decodeIfPresent(Double.self, forKey: .activeTreatmentId)) != nil {
            activeTreatmentId = c.int(.activeTreatmentId)
        } else {
            activeTreatmentId = nil
        }
        medicineName = c.str(.medicineName)
        medicineUnit = c.str(.medicineUnit)
        actualMedicineUsed = c.dbl(.actualMedicineUsed)
        clientUpdatedAtMillis = c.int(.clientUpdatedAtMillis)
    }

    var date: Date { Date(timeIntervalSince1970: Double(dateDayMillis) / 1000) }
}

struct DLCatalogItem: Decodable {
    let id: Int
    let catalogType: String
    let value: String

    enum CodingKeys: String, CodingKey { case id, catalogType, value }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.id)
        catalogType = c.str(.catalogType)
        value = c.str(.value)
    }
}

struct DLSnapshot: Decodable {
    let logs: [DLEntry]
    let catalogItems: [DLCatalogItem]

    enum CodingKeys: String, CodingKey { case logs, catalogItems }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        logs = (try? c.decodeIfPresent([DLEntry].self, forKey: .logs)) ?? []
        catalogItems = (try? c.decodeIfPresent([DLCatalogItem].self, forKey: .catalogItems)) ?? []
    }
}

struct DLFeedDelivery: Decodable {
    let houseNumber: String
    let siloNo: String
    let dateDayMillis: Int
    let quantityKg: Double

    enum CodingKeys: String, CodingKey { case houseNumber, siloNo, dateDayMillis, quantityKg }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        siloNo = c.str(.siloNo)
        dateDayMillis = c.int(.dateDayMillis)
        quantityKg = c.dbl(.quantityKg)
    }
}

struct DLFeedUsage: Decodable {
    let clientUsageId: Int
    let houseNumber: String
    let dateDayMillis: Int
    let timeOfDay: String
    let usedKg: Double

    enum CodingKeys: String, CodingKey { case clientUsageId, houseNumber, dateDayMillis, timeOfDay, usedKg }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientUsageId = c.int(.clientUsageId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        dateDayMillis = c.int(.dateDayMillis)
        timeOfDay = c.str(.timeOfDay).lowercased()
        usedKg = c.dbl(.usedKg)
    }
}

struct DLPharmacyItem: Decodable {
    let clientPharmacyId: Int
    let houseNumber: String
    let dateDayMillis: Int
    let category: String
    let target: String
    let medicineType: String
    let medicineName: String
    let quantity: Double
    let unit: String
    let veterinarianName: String
    let withdrawalDays: Int
    let doseValue1: Double?
    let doseUnit1: String
    let doseValue2: Double?
    let doseUnit2: String
    let doseTarget: String
    let dosageText: String

    enum CodingKeys: String, CodingKey {
        case clientPharmacyId, houseNumber, dateDayMillis, category, target, medicineType, medicineName
        case quantity, unit, veterinarianName, withdrawalDays, doseValue1, doseUnit1, doseValue2, doseUnit2
        case doseTarget, dosageText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientPharmacyId = c.int(.clientPharmacyId)
        houseNumber = c.str(.houseNumber)
        dateDayMillis = c.int(.dateDayMillis)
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

    /// Body for PUT /api/storage/pharmacy with a new quantity.
    func body(quantity newQuantity: Double, updatedAt: Int) -> [String: Any] {
        var json: [String: Any] = [
            "clientPharmacyId": clientPharmacyId,
            "houseNumber": houseNumber,
            "dateDayMillis": dateDayMillis,
            "category": category,
            "target": target,
            "medicineType": medicineType,
            "medicineName": medicineName,
            "quantity": newQuantity,
            "unit": unit,
            "veterinarianName": veterinarianName,
            "withdrawalDays": withdrawalDays,
            "doseUnit1": doseUnit1,
            "doseUnit2": doseUnit2,
            "doseTarget": doseTarget,
            "dosageText": dosageText,
            "clientUpdatedAtMillis": updatedAt
        ]
        if let doseValue1 { json["doseValue1"] = doseValue1 }
        if let doseValue2 { json["doseValue2"] = doseValue2 }
        return json
    }
}

struct DLStorageSnapshot: Decodable {
    let feed: [DLFeedDelivery]
    let feedUsage: [DLFeedUsage]
    let pharmacy: [DLPharmacyItem]

    enum CodingKeys: String, CodingKey { case feed, feedUsage, pharmacy }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        feed = (try? c.decodeIfPresent([DLFeedDelivery].self, forKey: .feed)) ?? []
        feedUsage = (try? c.decodeIfPresent([DLFeedUsage].self, forKey: .feedUsage)) ?? []
        pharmacy = (try? c.decodeIfPresent([DLPharmacyItem].self, forKey: .pharmacy)) ?? []
    }
}

struct DLTreatment: Decodable {
    let clientTreatmentId: Int
    let houseNumber: String
    let startDateMillis: Int
    let medicineName: String
    let usedUnit: String
    let treatmentDays: Int

    enum CodingKeys: String, CodingKey {
        case clientTreatmentId, houseNumber, startDateMillis, medicineName, usedUnit, treatmentDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientTreatmentId = c.int(.clientTreatmentId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        startDateMillis = c.int(.startDateMillis)
        medicineName = c.str(.medicineName)
        usedUnit = c.str(.usedUnit)
        treatmentDays = c.int(.treatmentDays)
    }
}

struct DLSale: Decodable {
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Int
    let soldCount: Int

    enum CodingKeys: String, CodingKey { case houseNumber, flockNo, dateMillis, soldCount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateMillis = c.int(.dateMillis)
        soldCount = c.int(.soldCount)
    }
}

// MARK: - Number helpers (Android: parseDoubleOrNull / fmtNum / fmtInput)

enum DLNum {
    static var separator: String {
        Locale(identifier: AL.code).decimalSeparator ?? "."
    }

    static func parseDouble(_ text: String) -> Double? {
        let s = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return s.isEmpty ? nil : Double(s)
    }

    static func parseInt(_ text: String) -> Int? {
        let s = text.trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? nil : Int(s)
    }

    /// One decimal at most, for display (norms, summary).
    static func fmt(_ value: Double) -> String {
        let rounded = (value * 10).rounded(.toNearestOrAwayFromZero) / 10
        var s = String(format: "%.1f", rounded)
        if s.hasSuffix(".0") { s = String(s.dropLast(2)) }
        return s.replacingOccurrences(of: ".", with: separator)
    }

    /// Full precision, to put a saved value back into an input field.
    static func input(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int(value)) }
        return String(value).replacingOccurrences(of: ".", with: separator)
    }
}

enum DLDay {
    /// Local midnight in milliseconds (Android: dayStartMillis).
    static func millis(_ date: Date) -> Int {
        Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970 * 1000)
    }

    static func start(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }

    static func add(_ date: Date, days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: AL.code)
        f.dateFormat = pattern
        return f.string(from: date)
    }
}
