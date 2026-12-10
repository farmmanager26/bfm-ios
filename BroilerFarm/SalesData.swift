import Foundation

// MARK: - Server models (/api/sells, /api/medicine/treatments)

/// Android: SellEntity. `serverSaleId` addresses the row in the atomic edit / delete endpoints.
struct SellRecord: Decodable, Identifiable, Equatable {
    let serverSaleId: Int
    let clientSellId: Int
    let flockSyncId: String
    let houseNumber: String
    let flockNo: Int
    let dateMillis: Int
    let soldCount: Int
    let customerName: String
    let totalWeightKg: Double
    let cycleFinished: Bool

    var id: Int { serverSaleId != 0 ? serverSaleId : clientSellId }

    enum CodingKeys: String, CodingKey {
        case serverSaleId, clientSellId, flockSyncId, houseNumber, flockNo, dateMillis
        case soldCount, customerName, totalWeightKg, cycleFinished
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverSaleId = c.exactInt(.serverSaleId)
        clientSellId = c.exactInt(.clientSellId)
        flockSyncId = c.str(.flockSyncId).trimmingCharacters(in: .whitespacesAndNewlines)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = c.int(.flockNo)
        dateMillis = c.exactInt(.dateMillis)
        soldCount = c.int(.soldCount)
        customerName = c.str(.customerName)
        totalWeightKg = c.dbl(.totalWeightKg)
        cycleFinished = c.flag(.cycleFinished)
    }
}

/// Only what the sale form needs from a treatment: the withdrawal period.
struct SellTreatment: Decodable {
    let houseNumber: String
    let flockNo: Int?
    let startDateMillis: Int
    let medicineName: String
    let withdrawalEndMillis: Int

    enum CodingKeys: String, CodingKey {
        case houseNumber, flockNo, startDateMillis, medicineName, withdrawalEndMillis
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = (try? c.decodeIfPresent(Int.self, forKey: .flockNo)) ?? nil
        startDateMillis = c.exactInt(.startDateMillis)
        medicineName = c.str(.medicineName)
        withdrawalEndMillis = c.exactInt(.withdrawalEndMillis)
    }
}

// MARK: - Everything the sale screens need, loaded fresh

struct SellBundle {
    var flocks: [Flock] = []
    var logs: [DLEntry] = []
    var sales: [SellRecord] = []
    var treatments: [SellTreatment] = []
    var houses: [House]?
    var profiles: [NormProfile] = []
    var loaded = false

    private static func fetch<T: Decodable>(_ api: ApiClient, _ path: String) async -> T? {
        try? await api.get(path)
    }

    static func load(_ api: ApiClient) async -> SellBundle {
        async let flockList: [Flock]? = fetch(api, "/api/v1/flock-states?includeDeleted=false")
        async let daily: DLSnapshot? = fetch(api, "/api/daily-log")
        async let sells: [SellRecord]? = fetch(api, "/api/sells")
        async let treatments: [SellTreatment]? = fetch(api, "/api/medicine/treatments")
        async let houseList: HousesResponse? = fetch(api, "/api/houses")
        async let normList: [NormProfile]? = fetch(api, "/api/norm-profiles")

        var bundle = SellBundle()
        bundle.houses = (await houseList)?.houses.filter { !$0.deleted }
        bundle.profiles = (await normList) ?? []
        bundle.flocks = ((await flockList) ?? []).filter { !$0.deleted }
        bundle.logs = (await daily)?.logs ?? []
        bundle.sales = (await sells) ?? []
        bundle.treatments = (await treatments) ?? []
        bundle.loaded = true
        return bundle
    }

    // MARK: derived (Android: SellRegistrationActivity helpers)

    /// Android: flockDao.getHousesWithActiveFlocks
    var activeFlocks: [Flock] {
        flocks.filter { flock in
            guard isActive(flock) else { return false }
            guard let houses else { return true }
            return houseExists(flock.house, in: houses)
        }
    }

    func flock(house: String, flockNo: Int) -> Flock? {
        flocks.first { sameHouse($0.house, house) && $0.flockNo == flockNo && !$0.deleted }
    }

    /// Android: getActualBirdCount. Initial birds minus deaths, culls and earlier sales.
    func actualBirds(_ flock: Flock) -> Int {
        var dead = 0
        var culled = 0
        for log in logs where sameHouse(log.houseNumber, flock.house) && log.flockNo == flock.flockNo {
            dead += log.deadBirds
            culled += log.culledBirds
        }
        if flock.initialBirdCount > 0 {
            let sold = sales
                .filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo }
                .reduce(0) { $0 + $1.soldCount }
            return max(0, flock.initialBirdCount - dead - culled - sold)
        }
        return max(0, flock.currentBirdCount - dead - culled)
    }

    /// Android: treatmentDao.getBlockingTreatmentForSell (the server also accepts treatments without a flock).
    func blockingTreatment(house: String, flockNo: Int, saleDay: Int) -> SellTreatment? {
        treatments
            .filter { t in
                sameHouse(t.houseNumber, house)
                    && (t.flockNo == nil || t.flockNo == flockNo)
                    && t.startDateMillis <= saleDay
                    && t.withdrawalEndMillis >= saleDay
            }
            .max { $0.withdrawalEndMillis < $1.withdrawalEndMillis }
    }

    /// Birds that can still be moved by an edit of `record`: what is left in the flock plus the sale itself.
    func availableForEdit(_ record: SellRecord) -> Int? {
        guard let f = flock(house: record.houseNumber, flockNo: record.flockNo) else { return nil }
        return actualBirds(f) + record.soldCount
    }
}

// MARK: - Customers (Android: SharedPreferences "sell_customers_prefs_<user>")

enum SellCustomers {
    private static func key(_ uid: String) -> String { "bfm.sellCustomers.\(uid)" }

    private static var defaults: [String] {
        [AL.t("customer_default_local_slaughterhouse"), AL.t("customer_default_farm_buyer")]
    }

    private static func clean(_ list: [String]) -> [String] {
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
        return clean(defaults + custom)
    }

    static func save(_ uid: String, _ list: [String]) {
        let builtIn = Set(defaults.map { $0.lowercased() })
        let custom = clean(list).filter { !builtIn.contains($0.lowercased()) }
        UserDefaults.standard.set(custom, forKey: key(uid))
    }

    static func normalized(_ list: [String]) -> [String] { clean(list) }
}

// MARK: - Calls (Android: SellSyncRepository + FlockSyncService)

enum SellApi {
    /// New sale: bird count first (the server refuses a negative count), then the sale row;
    /// if the row is refused, the birds are put back.
    static func create(_ api: ApiClient, flock: Flock, house: String, flockNo: Int, day: Int,
                       soldCount: Int, customer: String, weightKg: Double,
                       cycleFinished: Bool) async throws {
        let syncId = flock.syncId.trimmingCharacters(in: .whitespacesAndNewlines)
        let sellId = StFmt.newId()
        let now = StFmt.nowMillis()

        // A finished cycle writes off every bird that is left; a normal sale takes only what was sold.
        var delta = cycleFinished ? -flock.currentBirdCount : -soldCount
        if cycleFinished && flock.currentBirdCount <= 0 { delta = 0 }

        var adjusted = false
        if !syncId.isEmpty && delta != 0 {
            try await adjust(api, syncId: syncId, delta: delta, reason: cycleFinished ? "SALE_FINISHED" : "SALE")
            adjusted = true
        }

        do {
            try await api.sendJSON("PUT", "/api/sells", [
                "clientSellId": sellId,
                "houseNumber": house,
                "flockNo": flockNo,
                "dateMillis": day,
                "soldCount": soldCount,
                "customerName": customer,
                "totalWeightKg": weightKg,
                "cycleFinished": cycleFinished,
                "clientUpdatedAtMillis": now
            ])
        } catch {
            if adjusted {
                _ = try? await adjust(api, syncId: syncId, delta: -delta, reason: "SALE_ROLLBACK")
            }
            throw error
        }
    }

    private static func adjust(_ api: ApiClient, syncId: String, delta: Int, reason: String) async throws {
        _ = try await api.sendJSON("POST", "/api/v1/flock-states/\(syncId)/adjustments", [
            "operationId": UUID().uuidString.lowercased(),
            "delta": delta,
            "reason": reason,
            "source": "ANDROID"
        ])
    }

    /// Edit of count / weight / customer: one atomic call, the server corrects the flock itself.
    static func edit(_ api: ApiClient, record: SellRecord, flockSyncId: String,
                     count: Int, weightKg: Double, customer: String) async throws {
        _ = try await api.sendJSON("PUT", "/api/sells/server/\(record.serverSaleId)/edit", [
            "flockSyncId": flockSyncId,
            "dateMillis": record.dateMillis,
            "soldCount": count,
            "customerName": customer,
            "totalWeightKg": weightKg,
            "cycleFinished": record.cycleFinished,
            "clientUpdatedAtMillis": StFmt.nowMillis()
        ])
    }

    /// Cancel: the server returns the sold birds to the flock and deletes the sale.
    static func delete(_ api: ApiClient, record: SellRecord) async throws {
        _ = try await api.send("DELETE", "/api/sells/server/\(record.serverSaleId)/web")
    }
}
