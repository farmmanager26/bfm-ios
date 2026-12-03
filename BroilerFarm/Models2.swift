import Foundation

func dateOf(_ millis: Double) -> Date {
    Date(timeIntervalSince1970: millis / 1000)
}

func shortDate(_ millis: Double) -> String {
    millis > 0 ? Days.shortDayYear(dateOf(millis)) : "-"
}

private func list<T: Decodable, K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> [T] {
    (try? c.decodeIfPresent([T].self, forKey: key)) ?? []
}

// MARK: Disinfection

struct DisinfectionRecord: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Double
    let areaM2: Double
    let productName: String
    let dosage: String
    let method: String
    let used: Double
    let unit: String
    let responsible: String
    let exposureHours: Double

    enum CodingKeys: String, CodingKey {
        case clientDisinfectionId, houseNumber, flockNo, dateMillis, areaM2, productName
        case dosage, method, disinfectantUsed, disinfectantUnit, responsiblePerson, exposureHours
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.clientDisinfectionId)
        houseNumber = c.str(.houseNumber)
        flockNo = c.int(.flockNo)
        dateMillis = c.dbl(.dateMillis)
        areaM2 = c.dbl(.areaM2)
        productName = c.str(.productName)
        dosage = c.str(.dosage)
        method = c.str(.method)
        used = c.dbl(.disinfectantUsed)
        unit = c.str(.disinfectantUnit)
        responsible = c.str(.responsiblePerson)
        exposureHours = c.dbl(.exposureHours)
    }
}

struct DisinfectionResponse: Decodable {
    let records: [DisinfectionRecord]

    enum CodingKeys: String, CodingKey { case records }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        records = list(c, .records)
    }
}

// MARK: Medicine

struct Vaccination: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let flockNo: Int
    let dateDayMillis: Double
    let disease: String
    let vaccineName: String
    let dosage: String
    let method: String
    let usedDoses: Double

    enum CodingKeys: String, CodingKey {
        case clientVaccinationId, houseNumber, flockNo, dateDayMillis, disease
        case vaccineName, dosage, method, usedDoses
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.clientVaccinationId)
        houseNumber = c.str(.houseNumber)
        flockNo = c.int(.flockNo)
        dateDayMillis = c.dbl(.dateDayMillis)
        disease = c.str(.disease)
        vaccineName = c.str(.vaccineName)
        dosage = c.str(.dosage)
        method = c.str(.method)
        usedDoses = c.dbl(.usedDoses)
    }
}

struct Treatment: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let flockNo: Int
    let startDateMillis: Double
    let disease: String
    let medicineName: String
    let dosage: String
    let usedAmount: Double
    let usedUnit: String
    let withdrawalDays: Int
    let withdrawalEndMillis: Double
    let treatmentDays: Int

    enum CodingKeys: String, CodingKey {
        case clientTreatmentId, houseNumber, flockNo, startDateMillis, disease, medicineName
        case dosage, usedAmount, usedUnit, withdrawalDays, withdrawalEndMillis, treatmentDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.clientTreatmentId)
        houseNumber = c.str(.houseNumber)
        flockNo = c.int(.flockNo)
        startDateMillis = c.dbl(.startDateMillis)
        disease = c.str(.disease)
        medicineName = c.str(.medicineName)
        dosage = c.str(.dosage)
        usedAmount = c.dbl(.usedAmount)
        usedUnit = c.str(.usedUnit)
        withdrawalDays = c.int(.withdrawalDays)
        withdrawalEndMillis = c.dbl(.withdrawalEndMillis)
        treatmentDays = c.int(.treatmentDays)
    }
}

struct MedicineResponse: Decodable {
    let vaccinations: [Vaccination]
    let treatments: [Treatment]

    enum CodingKeys: String, CodingKey { case vaccinations, treatments }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vaccinations = list(c, .vaccinations)
        treatments = list(c, .treatments)
    }
}

// MARK: Sales

struct Sale: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Double
    let soldCount: Int
    let customerName: String
    let totalWeightKg: Double
    let cycleFinished: Bool

    enum CodingKeys: String, CodingKey {
        case serverSaleId, clientSellId, houseNumber, flockNo, dateMillis
        case soldCount, customerName, totalWeightKg, cycleFinished
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let server = c.int(.serverSaleId)
        id = server != 0 ? server : c.int(.clientSellId)
        houseNumber = c.str(.houseNumber)
        flockNo = c.int(.flockNo)
        dateMillis = c.dbl(.dateMillis)
        soldCount = c.int(.soldCount)
        customerName = c.str(.customerName)
        totalWeightKg = c.dbl(.totalWeightKg)
        cycleFinished = c.flag(.cycleFinished)
    }
}

// MARK: Storage

struct FeedDelivery: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let dateDayMillis: Double
    let supplierName: String
    let feedType: String
    let siloNo: String
    let quantityKg: Double

    enum CodingKeys: String, CodingKey {
        case clientFeedId, houseNumber, dateDayMillis, supplierName, feedType, siloNo, quantityKg
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.clientFeedId)
        houseNumber = c.str(.houseNumber)
        dateDayMillis = c.dbl(.dateDayMillis)
        supplierName = c.str(.supplierName)
        feedType = c.str(.feedType)
        siloNo = c.str(.siloNo)
        quantityKg = c.dbl(.quantityKg)
    }
}

struct PharmacyItem: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let dateDayMillis: Double
    let category: String
    let medicineName: String
    let quantity: Double
    let unit: String
    let withdrawalDays: Int

    enum CodingKeys: String, CodingKey {
        case clientPharmacyId, houseNumber, dateDayMillis, category, medicineName
        case quantity, unit, withdrawalDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.clientPharmacyId)
        houseNumber = c.str(.houseNumber)
        dateDayMillis = c.dbl(.dateDayMillis)
        category = c.str(.category)
        medicineName = c.str(.medicineName)
        quantity = c.dbl(.quantity)
        unit = c.str(.unit)
        withdrawalDays = c.int(.withdrawalDays)
    }
}

struct StorageResponse: Decodable {
    let feed: [FeedDelivery]
    let pharmacy: [PharmacyItem]

    enum CodingKeys: String, CodingKey { case feed, pharmacy }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        feed = list(c, .feed)
        pharmacy = list(c, .pharmacy)
    }
}

// MARK: Economy

struct Expense: Decodable, Identifiable {
    let id: Int
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Double
    let categoryName: String
    let amount: Double
    let currency: String
    let status: String
    let description: String
    let vendor: String

    enum CodingKeys: String, CodingKey {
        case id, houseNumber, flockNo, expenseDateMillis, categoryName, amount
        case currencyCode, status, description, vendor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.int(.id)
        houseNumber = c.str(.houseNumber)
        flockNo = c.int(.flockNo)
        dateMillis = c.dbl(.expenseDateMillis)
        categoryName = c.str(.categoryName)
        amount = c.dbl(.amount)
        currency = c.str(.currencyCode)
        status = c.str(.status)
        description = c.str(.description)
        vendor = c.str(.vendor)
    }
}

struct EconomyResponse: Decodable {
    let expenses: [Expense]

    enum CodingKeys: String, CodingKey { case expenses }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        expenses = list(c, .expenses)
    }
}

// MARK: Norms

struct WeightNorm: Decodable {
    let crossName: String
    let day: Int
    let weightGrams: Double

    enum CodingKeys: String, CodingKey { case crossName, day, weightGrams }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        crossName = c.str(.crossName)
        day = c.int(.day)
        weightGrams = c.dbl(.weightGrams)
    }
}
