import Foundation

/// The server returns numbers that are sometimes strings and fields that may be missing,
/// so every model reads its fields leniently.
extension KeyedDecodingContainer {
    func str(_ key: Key) -> String {
        if let value = try? decodeIfPresent(String.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return String(Int(value)) }
        return ""
    }

    func dbl(_ key: Key) -> Double {
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return value }
        if let text = try? decodeIfPresent(String.self, forKey: key), let value = Double(text) { return value }
        return 0
    }

    func int(_ key: Key) -> Int {
        if let exact = try? decodeIfPresent(Int.self, forKey: key) { return exact }
        let d = dbl(key)
        return d.isFinite && abs(d) < 9.2e18 ? Int(d) : 0
    }

    func flag(_ key: Key) -> Bool {
        (try? decodeIfPresent(Bool.self, forKey: key)) ?? false
    }
}

struct Workspace: Decodable, Identifiable {
    let id: String
    let name: String
    let type: String
    let role: String
    let memberStatus: String
    let plan: String
    let subscriptionStatus: String
    let trialEndsAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, type, role, memberStatus, plan, subscriptionStatus, trialEndsAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id)
        name = c.str(.name)
        type = c.str(.type)
        role = c.str(.role)
        memberStatus = c.str(.memberStatus)
        plan = c.str(.plan)
        subscriptionStatus = c.str(.subscriptionStatus)
        trialEndsAt = c.str(.trialEndsAt)
    }
}

struct Flock: Decodable, Identifiable {
    let syncId: String
    let house: String
    let flockNo: Int
    let deliveryDate: String
    let cross: String
    let avgWeightGram: Double
    let supplier: String
    let currentBirdCount: Int
    let initialBirdCount: Int
    let status: String
    let deleted: Bool

    var id: String { syncId }

    enum CodingKeys: String, CodingKey {
        case syncId, house, flockNo, deliveryDate, cross, avgWeightGram, supplier
        case currentBirdCount, initialBirdCount, status, deleted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        syncId = c.str(.syncId)
        house = c.str(.house).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        deliveryDate = c.str(.deliveryDate)
        cross = c.str(.cross)
        avgWeightGram = c.dbl(.avgWeightGram)
        supplier = c.str(.supplier)
        currentBirdCount = c.int(.currentBirdCount)
        initialBirdCount = c.int(.initialBirdCount)
        status = c.str(.status)
        deleted = c.flag(.deleted)
    }
}

struct House: Decodable, Identifiable {
    let clientHouseId: Int
    let houseNumber: String
    let address: String
    let areaM2: Double
    let feederCount: Int
    let drinkerCount: Int
    let silosInfo: String
    let fanCount: Int
    let deleted: Bool

    var id: Int { clientHouseId }

    enum CodingKeys: String, CodingKey {
        case clientHouseId, houseNumber, address, areaM2, deleted
        case feederCount, drinkerCount, silosInfo, fanCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientHouseId = c.int(.clientHouseId)
        houseNumber = c.str(.houseNumber)
        address = c.str(.address)
        areaM2 = c.dbl(.areaM2)
        feederCount = c.int(.feederCount)
        drinkerCount = c.int(.drinkerCount)
        silosInfo = c.str(.silosInfo)
        fanCount = c.int(.fanCount)
        deleted = c.flag(.deleted)
    }
}

struct HousesResponse: Decodable {
    let houses: [House]
}

struct DailyLog: Decodable, Identifiable {
    let clientLogId: Int
    let houseNumber: String
    let flockNo: Int
    let dateDayMillis: Double
    let timeOfDay: String
    let weightG: Double
    let waterL: Double
    let feedKg: Double
    let deadBirds: Int
    let culledBirds: Int
    let houseTempC: Double

    var id: Int { clientLogId }

    enum CodingKeys: String, CodingKey {
        case clientLogId, houseNumber, flockNo, dateDayMillis, timeOfDay
        case weightG, waterL, feedKg, deadBirds, culledBirds, houseTempC
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientLogId = c.int(.clientLogId)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateDayMillis = c.dbl(.dateDayMillis)
        timeOfDay = c.str(.timeOfDay).uppercased()
        weightG = c.dbl(.weightG)
        waterL = c.dbl(.waterL)
        feedKg = c.dbl(.feedKg)
        deadBirds = c.int(.deadBirds)
        culledBirds = c.int(.culledBirds)
        houseTempC = c.dbl(.houseTempC)
    }

    var date: Date { Date(timeIntervalSince1970: dateDayMillis / 1000) }
    var isMorning: Bool { timeOfDay == "MORNING" }
    var isEvening: Bool { timeOfDay == "EVENING" }
}

struct DailyLogResponse: Decodable {
    let logs: [DailyLog]
}

struct ProductionNorm: Decodable {
    let metric: String
    let crossName: String
    let day: Int
    let value: Double

    enum CodingKeys: String, CodingKey {
        case metric, crossName, day, value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        metric = c.str(.metric)
        crossName = c.str(.crossName)
        day = c.int(.day)
        value = c.dbl(.value)
    }
}
