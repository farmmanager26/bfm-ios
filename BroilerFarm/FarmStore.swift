import Foundation

// MARK: - Dates

enum Days {
    static var calendar: Calendar { Calendar.current }

    static func start(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    /// Delivery dates arrive as dd.MM.yy / dd.MM.yyyy from Android or as ISO yyyy-MM-dd.
    static func parseDelivery(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let head = trimmed.split(separator: "T").first.map(String.init) ?? trimmed
        let parts = head.split(whereSeparator: { $0 == "-" || $0 == "." || $0 == "/" }).compactMap { Int($0) }
        guard parts.count == 3 else { return nil }

        var comps = DateComponents()
        if parts[0] > 31 {
            comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]
        } else {
            comps.day = parts[0]; comps.month = parts[1]
            comps.year = parts[2] < 100 ? 2000 + parts[2] : parts[2]
        }
        return calendar.date(from: comps)
    }

    static func between(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: start(from), to: start(to)).day ?? 0
    }

    static func shortDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "dd.MM"
        return f.string(from: date)
    }

    static func shortDayYear(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yy"
        return f.string(from: date)
    }
}

// MARK: - Per-flock statistics

struct DayRow {
    let day: Date
    let water: Double
    let feed: Double
    let dead: Int
    let culled: Int
    let weight: Double
}

struct FlockStats: Identifiable {
    let flock: Flock
    let active: Bool
    let day: Int
    let birdsNow: Int
    let initial: Int
    let mortalityPct: Double
    let mortalityAbove: Bool
    let water: Double
    let feed: Double
    let ratio: Double
    let avgWeight: Double
    let noLogToday: Bool
    let lastLog: DailyLog?
    let morningToday: Bool
    let eveningToday: Bool

    var id: String { flock.id }
}

func isActive(_ flock: Flock) -> Bool {
    if flock.deleted { return false }
    let status = flock.status.lowercased().replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
    let finished = ["closed", "finished", "sold", "completed", "inactive", "archived"]
    return !finished.contains(where: { status.contains($0) })
}

func sameHouse(_ a: String, _ b: String) -> Bool {
    a.trimmingCharacters(in: .whitespaces).lowercased() == b.trimmingCharacters(in: .whitespaces).lowercased()
}

func dailyRows(_ logs: [DailyLog]) -> [DayRow] {
    var grouped: [Date: [DailyLog]] = [:]
    for log in logs { grouped[Days.start(log.date), default: []].append(log) }

    return grouped.keys.sorted().map { day in
        let list = grouped[day] ?? []
        let main = list.first(where: { $0.isEvening }) ?? list.first(where: { $0.isMorning }) ?? list[0]
        let weights = list.map { $0.weightG }.filter { $0 > 0 }
        return DayRow(
            day: day,
            water: main.waterL > 0 ? main.waterL : (list.map { $0.waterL }.max() ?? 0),
            feed: main.feedKg > 0 ? main.feedKg : (list.map { $0.feedKg }.max() ?? 0),
            dead: list.reduce(0) { $0 + $1.deadBirds },
            culled: list.reduce(0) { $0 + $1.culledBirds },
            weight: weights.last ?? 0
        )
    }
}

// MARK: - Store

@MainActor
final class FarmStore: ObservableObject {
    @Published var workspace: Workspace?
    @Published var flocks: [Flock] = []
    @Published var houses: [House] = []
    @Published var logs: [DailyLog] = []
    @Published var norms: [ProductionNorm] = []
    @Published var loading = false
    @Published var error: String?

    let api: ApiClient
    private let storedWorkspaceKey = "bfm.workspace"

    init(api: ApiClient) {
        self.api = api
    }

    func clear() {
        workspace = nil
        flocks = []
        houses = []
        logs = []
        norms = []
        error = nil
        api.useWorkspace(nil)
    }

    func load() async {
        loading = true
        error = nil

        do {
            let all: [Workspace] = try await api.get("/api/v1/workspaces", includeWorkspace: false)
            let usable = all.filter { $0.memberStatus.isEmpty || $0.memberStatus == "ACTIVE" }
            let saved = UserDefaults.standard.string(forKey: storedWorkspaceKey)
            let chosen = usable.first(where: { $0.id == saved }) ?? usable.first ?? all.first
            workspace = chosen
            if let chosen {
                UserDefaults.standard.set(chosen.id, forKey: storedWorkspaceKey)
            }
            api.useWorkspace(chosen?.id)
        } catch {
            self.error = error.localizedDescription
            loading = false
            return
        }

        do {
            async let flockList: [Flock] = api.get("/api/v1/flock-states?includeDeleted=false")
            async let houseList: HousesResponse = api.get("/api/houses")
            async let logList: DailyLogResponse = api.get("/api/daily-log")
            flocks = try await flockList
            houses = try await houseList.houses.filter { !$0.deleted }
            logs = try await logList.logs
        } catch {
            self.error = error.localizedDescription
        }

        // Norms are optional: the screens still work without them.
        if let list: [ProductionNorm] = try? await api.get("/api/production-norms") {
            norms = list
        }

        loading = false
    }

    // MARK: derived

    var activeFlocks: [Flock] { flocks.filter(isActive) }

    func logs(for flock: Flock) -> [DailyLog] {
        logs.filter { sameHouse($0.houseNumber, flock.house) && $0.flockNo == flock.flockNo }
    }

    func norm(_ metric: String, cross: String, day: Int) -> Double? {
        let pool = norms.filter { $0.metric == metric && $0.crossName.lowercased() == cross.lowercased() }
        return pool.first(where: { $0.day == day })?.value
    }

    func stats(for flock: Flock, now: Date = Date()) -> FlockStats {
        let mine = logs(for: flock)
        let rows = dailyRows(mine)
        let active = isActive(flock)
        let initial = flock.initialBirdCount > 0 ? flock.initialBirdCount : flock.currentBirdCount
        let dead = rows.reduce(0) { $0 + $1.dead }
        let pct = initial > 0 ? Double(dead) / Double(initial) * 100 : 0

        let reference: Date = {
            if !active, let last = rows.last { return last.day }
            return now
        }()
        let delivery = Days.parseDelivery(flock.deliveryDate)
        let day = delivery.map { max(0, Days.between($0, reference)) } ?? 0

        let normValue = norm("mortality", cross: flock.cross, day: day)
        let today = Days.start(now)
        let todayLogs = mine.filter { Days.start($0.date) == today }
        let last = rows.last
        let latestLog = mine.sorted { lhs, rhs in
            if lhs.dateDayMillis != rhs.dateDayMillis { return lhs.dateDayMillis < rhs.dateDayMillis }
            return !lhs.isEvening && rhs.isEvening
        }.last

        return FlockStats(
            flock: flock,
            active: active,
            day: day,
            birdsNow: flock.currentBirdCount,
            initial: initial,
            mortalityPct: pct,
            mortalityAbove: normValue.map { pct > $0 } ?? false,
            water: last?.water ?? 0,
            feed: last?.feed ?? 0,
            ratio: (last?.feed ?? 0) > 0 ? (last?.water ?? 0) / (last?.feed ?? 1) : 0,
            avgWeight: rows.last(where: { $0.weight > 0 })?.weight ?? 0,
            noLogToday: active && todayLogs.isEmpty,
            lastLog: latestLog,
            morningToday: todayLogs.contains(where: { $0.isMorning }),
            eveningToday: todayLogs.contains(where: { $0.isEvening })
        )
    }
}

// MARK: - Formatting

func formatNumber(_ value: Double, digits: Int = 0) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.minimumFractionDigits = digits
    f.maximumFractionDigits = digits
    f.groupingSeparator = "\u{00A0}"
    return f.string(from: NSNumber(value: value)) ?? "\(value)"
}

func formatInt(_ value: Int) -> String { formatNumber(Double(value)) }
