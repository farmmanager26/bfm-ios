import SwiftUI
import UserNotifications

// MARK: - Model (Android: MedicineCalendarEventDto)

/// kind: TREATMENT | VACCINATION. status: PLANNED | DONE | SKIPPED (overdue is derived).
struct CalEvent: Decodable, Identifiable, Hashable {
    let clientEventId: Int
    let kind: String
    let houseNumber: String
    let flockNo: Int?
    let plannedDateMillis: Int
    let cycleDay: Int?
    let disease: String
    let productName: String
    let dosage: String
    let method: String
    let plannedAmount: Double
    let unit: String
    let treatmentDays: Int
    let withdrawalDays: Int
    let remindTimeMinutes: Int
    let remindDaysBefore: Int
    let status: String
    let note: String

    var id: Int { clientEventId }

    enum CodingKeys: String, CodingKey {
        case clientEventId, kind, houseNumber, flockNo, plannedDateMillis, cycleDay, disease, productName
        case dosage, method, plannedAmount, unit, treatmentDays, withdrawalDays, remindTimeMinutes
        case remindDaysBefore, status, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clientEventId = c.exactInt(.clientEventId)
        let rawKind = c.str(.kind).uppercased()
        kind = rawKind.isEmpty ? "TREATMENT" : rawKind
        houseNumber = c.str(.houseNumber).trimmingCharacters(in: .whitespaces)
        flockNo = (try? c.decodeIfPresent(Int.self, forKey: .flockNo)) ?? nil
        plannedDateMillis = c.exactInt(.plannedDateMillis)
        cycleDay = (try? c.decodeIfPresent(Int.self, forKey: .cycleDay)) ?? nil
        disease = c.str(.disease)
        productName = c.str(.productName)
        dosage = c.str(.dosage)
        method = c.str(.method)
        plannedAmount = c.dbl(.plannedAmount)
        unit = c.str(.unit)
        let days = c.int(.treatmentDays)
        treatmentDays = days < 1 ? 1 : days
        withdrawalDays = c.int(.withdrawalDays)
        let minutes = c.dbl(.remindTimeMinutes)
        remindTimeMinutes = c.str(.remindTimeMinutes).isEmpty && minutes == 0 ? 420 : Int(minutes)
        remindDaysBefore = c.int(.remindDaysBefore)
        let st = c.str(.status).uppercased()
        status = st.isEmpty ? "PLANNED" : st
        note = c.str(.note)
    }
}

enum CalState { case overdue, today, done, skipped, planned }

enum CalFmt {
    static let dayMs = 86_400_000

    static func date(_ millis: Int) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000) }

    static func dayStart(_ millis: Int) -> Int { DLDay.millis(date(millis)) }

    static func daysBetween(_ from: Int, _ to: Int) -> Int {
        Int((Double(to - from) / Double(dayMs)).rounded())
    }

    static func amount(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1e9 { return String(Int(v)) }
        return String(format: "%.2f", v)
    }

    static func time(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    static func state(_ e: CalEvent, today: Int) -> CalState {
        switch e.status {
        case "DONE": return .done
        case "SKIPPED": return .skipped
        default:
            let planned = dayStart(e.plannedDateMillis)
            if planned < today { return .overdue }
            if planned == today { return .today }
            return .planned
        }
    }

    static func kindLabel(_ kind: String) -> String {
        AL.t(kind == "VACCINATION" ? "cal_kind_vaccination" : "cal_kind_treatment")
    }

    static func whenLabel(_ e: CalEvent, today: Int) -> String {
        let days = daysBetween(today, dayStart(e.plannedDateMillis))
        if days < 0 { return AL.t("cal_when_overdue") }
        if days == 0 { return AL.t("cal_when_today") }
        if days == 1 { return AL.t("cal_when_tomorrow") }
        return AL.f("cal_when_in_days", days)
    }

    static func describe(_ e: CalEvent) -> String {
        var parts = [e.productName]
        if e.kind == "VACCINATION" && !e.method.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(e.method) }
        parts.append("\(amount(e.plannedAmount)) \(e.unit)".trimmingCharacters(in: .whitespaces))
        return parts.joined(separator: " \u{2022} ")
    }

    /// Android: MedicineCalendarReminders.qualifiesOn - announced from "days before" and kept until the event is registered
    /// (here up to a month after the plan, so that a forgotten one does not hang forever).
    static func qualifies(_ e: CalEvent, day: Int) -> Bool {
        if e.status != "PLANNED" { return false }
        let planned = dayStart(e.plannedDateMillis)
        let first = DLDay.millis(DLDay.add(date(planned), days: -min(max(e.remindDaysBefore, 0), 30)))
        let last = DLDay.millis(DLDay.add(date(planned), days: 30))
        return day >= first && day <= last
    }

    static func activeToday(_ events: [CalEvent]) -> [CalEvent] {
        let today = DLDay.millis(Date())
        return events.filter { qualifies($0, day: today) }.sorted { $0.plannedDateMillis < $1.plannedDateMillis }
    }

    private static let customKey = "bfm.cal.custom."

    static func custom(_ key: String) -> [String] {
        UserDefaults.standard.stringArray(forKey: customKey + key) ?? []
    }

    static func remember(_ key: String, _ value: String) {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return }
        var list = custom(key)
        if list.contains(where: { $0.caseInsensitiveCompare(v) == .orderedSame }) { return }
        list.append(v)
        UserDefaults.standard.set(list, forKey: customKey + key)
    }

    static func merged(_ parts: [[String]]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in parts.flatMap({ $0 }) {
            let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty && seen.insert(v.lowercased()).inserted { out.append(v) }
        }
        return out.sorted { $0.lowercased() < $1.lowercased() }
    }
}

// MARK: - Opening the registration form from a planned event

extension CalEvent {
    /// The same fields Android passes as cal_* extras to the Medicine screen.
    var registrationPrefill: MedCalendarPrefill {
        MedCalendarPrefill(eventId: clientEventId, kind: kind, house: houseNumber, disease: disease,
                           product: productName, method: method, amount: plannedAmount,
                           unit: unit, days: treatmentDays)
    }

    /// Notification payload that carries the prefill.
    var notificationInfo: [AnyHashable: Any] {
        ["bfm_ev": clientEventId, "bfm_kind": kind, "bfm_house": houseNumber, "bfm_disease": disease,
         "bfm_product": productName, "bfm_method": method, "bfm_amount": plannedAmount,
         "bfm_unit": unit, "bfm_days": treatmentDays]
    }
}

/// Receives taps on the reminder notifications (Android: PinLoginActivity target "medicine_event").
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    @Published var pending: MedCalendarPrefill?
    /// A tapped reminder that opens a plain screen (e.g. "storage_feed").
    @Published var pendingRoute: Route?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let i = response.notification.request.content.userInfo
        if let target = i["bfm_target"] as? String, target == "storage_feed" {
            await MainActor.run { self.pendingRoute = .storageFeed }
            return
        }
        guard let id = i["bfm_ev"] as? Int else { return }
        let plan = MedCalendarPrefill(
            eventId: id,
            kind: i["bfm_kind"] as? String ?? "VACCINATION",
            house: i["bfm_house"] as? String ?? "",
            disease: i["bfm_disease"] as? String ?? "",
            product: i["bfm_product"] as? String ?? "",
            method: i["bfm_method"] as? String ?? "",
            amount: i["bfm_amount"] as? Double ?? 0,
            unit: i["bfm_unit"] as? String ?? "",
            days: i["bfm_days"] as? Int ?? 1)
        await MainActor.run { self.pending = plan }
    }

    /// Show reminders also while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

// MARK: - Reminders (Android: MedicineCalendarReminders, here as local notifications)

enum CalReminders {
    private static let prefix = "bfm.cal."

    /// Plans a notification on the first reminder day, on the planned day and on the day after it.
    static func reschedule(_ events: [CalEvent]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map { $0.identifier }.filter { $0.hasPrefix(prefix) }
        if !old.isEmpty { center.removePendingNotificationRequests(withIdentifiers: old) }

        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let now = Date()
        var items: [(Date, String, CalEvent, Int)] = []
        for e in events where e.status == "PLANNED" {
            let planned = CalFmt.dayStart(e.plannedDateMillis)
            let before = min(max(e.remindDaysBefore, 0), 30)
            var days = [-before] + Array(0...7)
            days = Array(Set(days)).sorted()
            for offset in days {
                let day = DLDay.add(CalFmt.date(planned), days: offset)
                guard let fire = Calendar.current.date(byAdding: .minute, value: min(max(e.remindTimeMinutes, 0), 1439), to: day),
                      fire > now else { continue }
                items.append((fire, "\(prefix)\(e.clientEventId).\(offset)", e, DLDay.millis(day)))
            }
        }
        items.sort { $0.0 < $1.0 }

        for item in items.prefix(50) {
            let e = item.2
            let content = UNMutableNotificationContent()
            content.title = AL.f("cal_notif_single_title", CalFmt.whenLabel(e, today: item.3),
                                 CalFmt.kindLabel(e.kind).lowercased(), AL.f("house_value", e.houseNumber))
            var body = CalFmt.describe(e)
            if !e.disease.trimmingCharacters(in: .whitespaces).isEmpty { body += "\n" + e.disease }
            content.body = body
            content.sound = .default
            content.userInfo = e.notificationInfo
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.0)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.1, content: content, trigger: trigger))
        }
    }
}

// MARK: - State

@MainActor
final class CalendarVM: ObservableObject {
    let store: FarmStore

    @Published var events: [CalEvent] = []
    @Published var loaded = false
    @Published var toast: String?
    @Published var busy = false
    @Published var pharmacy: [StPharm] = []
    @Published var bundle = MedBundle()

    init(store: FarmStore) {
        self.store = store
    }

    func reload() async {
        do {
            let list: [CalEvent] = try await store.api.get("/api/medicine/calendar")
            events = list
            loaded = true
            await CalReminders.reschedule(list)
        } catch {
            if events.isEmpty { toast = AL.t("cal_err_offline") }
        }
    }

    func loadForm() async {
        if store.flocks.isEmpty && store.houses.isEmpty { await store.load() }
        if let snap: StSnapshot = try? await store.api.get("/api/storage") { pharmacy = snap.pharmacy }
        bundle = await MedBundle.load(store.api)
    }

    private func errorText(_ error: Error) -> String {
        if let e = error as? ApiError, e.status == 409 { return AL.t("cal_err_conflict") }
        return AL.t("cal_err_generic")
    }

    /// Runs one server action, then refreshes the list. Returns true on success.
    @discardableResult
    func run(_ okMessage: String, _ action: () async throws -> Void) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await action()
        } catch {
            toast = errorText(error)
            return false
        }
        toast = okMessage
        await reload()
        return true
    }

    func save(_ body: [String: Any]) async -> Bool {
        await run(AL.t("cal_saved")) {
            _ = try await store.api.sendJSON("PUT", "/api/medicine/calendar", body)
        }
    }

    func delete(_ e: CalEvent) async {
        await run(AL.t("cal_deleted")) {
            _ = try await store.api.send("DELETE", "/api/medicine/calendar/\(e.clientEventId)")
        }
    }

    func skip(_ e: CalEvent) async {
        await run(AL.t("cal_skipped")) {
            _ = try await store.api.send("POST", "/api/medicine/calendar/\(e.clientEventId)/skip")
        }
    }

    func reopen(_ e: CalEvent) async {
        await run(AL.t("cal_reopened")) {
            _ = try await store.api.send("POST", "/api/medicine/calendar/\(e.clientEventId)/reopen")
        }
    }

    /// The server creates the normal treatment / vaccination record and deducts the stock.
    func complete(_ e: CalEvent) async {
        let ok = await run(AL.t("cal_completed")) {
            let body: [String: Any] = ["dateMillis": DLDay.millis(Date())]
            _ = try await store.api.sendJSON("POST", "/api/medicine/calendar/\(e.clientEventId)/complete", body)
        }
        if ok { await store.load() }
    }
}

// MARK: - Screen

private enum CalC {
    static let bg = Color(hex: 0xF6F9F9)
    static let teal = Color(hex: 0x1FA99A)
    static let tealDark = Color(hex: 0x137B72)
    static let text = Color(hex: 0x16272E)
    static let grey = Color(hex: 0x6B7280)
    static let red = Color(hex: 0xA84A4A)
    static let line = Color(hex: 0xE3EBED)
}

struct CalGroup: Identifiable {
    let day: Int
    let items: [CalEvent]
    var id: Int { day }
}

struct CalFormSpec: Identifiable {
    let id = UUID()
    let event: CalEvent?
    let copy: Bool
}

private enum CalConfirm: Identifiable {
    case skip(CalEvent), delete(CalEvent), complete(CalEvent)

    var id: Int {
        switch self {
        case .skip(let e): return e.clientEventId &* 3 &+ 1
        case .delete(let e): return e.clientEventId &* 3 &+ 2
        case .complete(let e): return e.clientEventId &* 3 &+ 3
        }
    }
}

struct MedicineCalendarView: View {
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        MedicineCalendarScreen(store: store)
    }
}

struct MedicineCalendarScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: CalendarVM

    @State private var showAll = false
    @State private var form: CalFormSpec?
    @State private var confirm: CalConfirm?

    init(store: FarmStore) {
        _vm = StateObject(wrappedValue: CalendarVM(store: store))
    }

    private var today: Int { DLDay.millis(Date()) }

    private var visible: [CalEvent] {
        let list = vm.events.filter { showAll || $0.status == "PLANNED" }
        return showAll
            ? list.sorted { $0.plannedDateMillis > $1.plannedDateMillis }
            : list.sorted { $0.plannedDateMillis < $1.plannedDateMillis }
    }

    private var groups: [CalGroup] {
        var order: [Int] = []
        var map: [Int: [CalEvent]] = [:]
        for e in visible {
            let day = CalFmt.dayStart(e.plannedDateMillis)
            if map[day] == nil { order.append(day) }
            map[day, default: []].append(e)
        }
        return order.map { CalGroup(day: $0, items: map[$0] ?? []) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            controls
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if visible.isEmpty {
                        Text(AL.t("cal_empty"))
                            .font(.system(size: 15))
                            .foregroundColor(CalC.grey)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 16)
                            .padding(.top, 48)
                    } else {
                        ForEach(groups) { group in
                            dayHeader(group.day, group.items)
                            ForEach(group.items) { e in card(e) }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
            .refreshable { await vm.reload() }
        }
        .background(CalC.bg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($vm.toast)
        .task {
            _ = await Reminders.requestPermission()
            await vm.reload()
        }
        .sheet(item: $form) { spec in
            CalFormSheet(vm: vm, existing: spec.event, copy: spec.copy)
        }
        .alert(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            confirmButtons
        } message: {
            Text(confirmMessage)
        }
    }

    // MARK: confirm dialogs

    private var confirmEvent: CalEvent? {
        switch confirm {
        case .skip(let e), .delete(let e), .complete(let e): return e
        case nil: return nil
        }
    }

    private var confirmTitle: String { confirmEvent?.productName ?? "" }

    private var confirmMessage: String {
        guard let confirm else { return "" }
        switch confirm {
        case .skip: return AL.t("cal_confirm_skip")
        case .delete: return AL.t("cal_confirm_delete")
        case .complete(let e): return AL.f("cal_confirm_complete", CalFmt.amount(e.plannedAmount), e.unit)
        }
    }

    @ViewBuilder
    private var confirmButtons: some View {
        switch confirm {
        case .skip(let e):
            Button(AL.t("cal_btn_skip")) { Task { await vm.skip(e) } }
        case .delete(let e):
            Button(AL.t("cal_btn_delete"), role: .destructive) { Task { await vm.delete(e) } }
        case .complete(let e):
            Button(AL.t("cal_btn_done")) { Task { await vm.complete(e) } }
        case nil:
            EmptyView()
        }
        Button(AL.t("cancel"), role: .cancel) {}
    }

    // MARK: pieces

    private var header: some View {
        HStack(spacing: 0) {
            Button { dismiss() } label: {
                AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
            }
            Text(AL.t("cal_title"))
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(CalC.text)
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: 48, height: 48)
        }
    }

    private func pill(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(on ? .white : CalC.grey)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(on ? CalC.teal : Color.white))
                .overlay(Capsule().stroke(on ? CalC.teal : Color(hex: 0xDCE5E8), lineWidth: 1))
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            pill(AL.t("cal_tab_planned"), on: !showAll) { showAll = false }
            pill(AL.t("cal_tab_all"), on: showAll) { showAll = true }
            Spacer(minLength: 4)
            Button { form = CalFormSpec(event: nil, copy: false) } label: {
                Text("+  " + AL.t("cal_add"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Capsule().fill(CalC.teal))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func dayHeader(_ day: Int, _ items: [CalEvent]) -> some View {
        let open = items.contains { $0.status == "PLANNED" }
        let diff = CalFmt.daysBetween(today, day)
        let f = DateFormatter()
        f.locale = Locale(identifier: AL.code)
        f.dateFormat = "EEEE, dd.MM.yyyy"
        var label = f.string(from: CalFmt.date(day))
        if let first = label.first { label = first.uppercased() + label.dropFirst() }
        var rel = ""
        if open {
            if diff < 0 { rel = "  \u{2022}  " + AL.f("cal_overdue_days", -diff) }
            else if diff == 0 { rel = "  \u{2022}  " + AL.t("cal_when_today") }
            else if diff == 1 { rel = "  \u{2022}  " + AL.t("cal_when_tomorrow") }
            else { rel = "  \u{2022}  " + AL.f("cal_when_in_days", diff) }
        }
        let color: Color = (open && diff < 0) ? CalC.red : ((open && diff == 0) ? CalC.tealDark : CalC.grey)
        return Text(label + rel)
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 4)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }

    private func accent(_ state: CalState) -> Color {
        switch state {
        case .overdue: return Color(hex: 0xD06A6A)
        case .today: return CalC.teal
        case .done: return Color(hex: 0x8FCAA3)
        case .skipped: return Color(hex: 0xC8D1D4)
        case .planned: return Color(hex: 0xBCD9D5)
        }
    }

    private func stateText(_ state: CalState) -> String {
        switch state {
        case .overdue: return AL.t("cal_state_overdue")
        case .today: return AL.t("cal_state_today")
        case .done: return AL.t("cal_state_done")
        case .skipped: return AL.t("cal_state_skipped")
        case .planned: return AL.t("cal_state_planned")
        }
    }

    private func lines(_ e: CalEvent) -> [String] {
        var out: [String] = []
        if !e.disease.trimmingCharacters(in: .whitespaces).isEmpty { out.append(e.disease) }
        var place = AL.f("house_value", e.houseNumber)
        if let n = e.flockNo { place += " \u{2022} " + AL.f("flock_value", n) }
        out.append(place)

        var amount = "\(CalFmt.amount(e.plannedAmount)) \(e.unit)".trimmingCharacters(in: .whitespaces)
        if e.kind == "TREATMENT" && e.treatmentDays > 1 { amount += " \u{2022} \(e.treatmentDays) " + AL.t("cal_days_short") }
        if e.kind == "VACCINATION" && !e.method.trimmingCharacters(in: .whitespaces).isEmpty { amount += " \u{2022} " + e.method }
        if e.kind == "TREATMENT" && e.withdrawalDays > 0 {
            amount += " \u{2022} " + AL.t("cal_withdrawal_short") + ": \(e.withdrawalDays) " + AL.t("cal_days_short")
        }
        out.append(amount)

        var reminder = "\u{1F514} " + CalFmt.time(e.remindTimeMinutes)
        if e.remindDaysBefore > 0 { reminder += " \u{2022} " + AL.f("cal_days_before", e.remindDaysBefore) }
        out.append(reminder)

        if !e.note.trimmingCharacters(in: .whitespaces).isEmpty { out.append(e.note) }
        return out
    }

    private func actionButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(filled ? .white : CalC.tealDark)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(Capsule().fill(filled ? CalC.teal : Color.white))
                .overlay(Capsule().stroke(filled ? CalC.teal : Color(hex: 0xBFE3DF), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func textAction(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(color)
                .padding(.horizontal, 8)
                .frame(height: 36)
        }
        .buttonStyle(.plain)
    }

    private func card(_ e: CalEvent) -> some View {
        let state = CalFmt.state(e, today: today)
        let color = accent(state)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text((e.kind == "VACCINATION" ? "\u{1F489} " : "\u{1F48A} ") + e.productName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(CalC.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(stateText(state))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white))
                    .overlay(Capsule().stroke(color, lineWidth: 1))
            }

            Text(lines(e).joined(separator: "\n"))
                .font(.system(size: 13))
                .foregroundColor(CalC.grey)
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .padding(.bottom, 6)

            HStack(spacing: 8) {
                if e.status == "PLANNED" {
                    actionButton(AL.t("cal_btn_done"), filled: true) { confirm = .complete(e) }
                    actionButton(AL.t("cal_btn_skip"), filled: false) { confirm = .skip(e) }
                }
                if e.status == "SKIPPED" {
                    actionButton(AL.t("cal_btn_reopen"), filled: false) { Task { await vm.reopen(e) } }
                }
                Spacer(minLength: 0)
                if e.status != "DONE" {
                    textAction(AL.t("cal_btn_edit"), color: CalC.tealDark) { form = CalFormSpec(event: e, copy: false) }
                }
                textAction(AL.t("cal_btn_copy"), color: CalC.tealDark) { form = CalFormSpec(event: e, copy: true) }
                if e.status != "DONE" {
                    textAction(AL.t("cal_btn_delete"), color: CalC.red) { confirm = .delete(e) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CalC.line, lineWidth: 1))
        .opacity(state == .done || state == .skipped ? 0.85 : 1)
        .padding(.bottom, 8)
    }
}

// MARK: - Form (Android: showForm)

struct CalFormSheet: View {
    @ObservedObject var vm: CalendarVM
    let existing: CalEvent?
    let copy: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var kind: String
    @State private var date: Date
    @State private var house: String
    @State private var flockNo: Int?
    @State private var disease: String
    @State private var product: String
    @State private var method: String
    @State private var amount: String
    @State private var unit: String
    @State private var duration: String
    @State private var withdrawal: String
    @State private var remindTime: Date
    @State private var before: Int
    @State private var note: String
    @State private var errorText: String?
    @State private var ready = false

    private static let beforeValues = [0, 1, 2, 3, 7]

    /// Prefill for a new plan started from the vaccination / treatment screen.
    struct Prefill {
        var kind: String = "VACCINATION"
        var house: String = ""
        var flockNo: Int?
        var disease: String = ""
        var method: String = ""
        var date: Date?
    }

    init(vm: CalendarVM, existing: CalEvent?, copy: Bool, prefill: Prefill? = nil) {
        self.vm = vm
        self.existing = existing
        self.copy = copy
        let source = existing
        _kind = State(initialValue: source?.kind ?? prefill?.kind ?? "TREATMENT")
        let planned = source.map { CalFmt.date(CalFmt.dayStart($0.plannedDateMillis)) } ?? DLDay.start(prefill?.date ?? Date())
        _date = State(initialValue: planned)
        _house = State(initialValue: source?.houseNumber ?? prefill?.house ?? "")
        _flockNo = State(initialValue: source?.flockNo ?? prefill?.flockNo)
        _disease = State(initialValue: source?.disease ?? prefill?.disease ?? "")
        _product = State(initialValue: source?.productName ?? "")
        _method = State(initialValue: source?.method ?? prefill?.method ?? "")
        _amount = State(initialValue: source.map { CalFmt.amount($0.plannedAmount) } ?? "")
        _unit = State(initialValue: source?.unit ?? "")
        _duration = State(initialValue: String(source?.treatmentDays ?? 1))
        _withdrawal = State(initialValue: String(source?.withdrawalDays ?? 0))
        let minutes = source?.remindTimeMinutes ?? 420
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        parts.hour = minutes / 60
        parts.minute = minutes % 60
        _remindTime = State(initialValue: Calendar.current.date(from: parts) ?? Date())
        _before = State(initialValue: source?.remindDaysBefore ?? 0)
        _note = State(initialValue: source?.note ?? "")
    }

    private var editing: CalEvent? { copy ? nil : existing }
    private var isVaccination: Bool { kind == "VACCINATION" }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: lists

    private var activeFlocks: [Flock] {
        vm.store.flocks.filter { isActive($0) && houseExists($0.house, in: vm.store.houses) }
    }

    private var houses: [String] {
        var list = activeFlocks.map { $0.house }
        if let h = existing?.houseNumber { list.append(h) }
        var seen = Set<String>()
        let unique = list.map { trimmed($0) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        return unique.sorted { (Int($0) ?? Int.max) < (Int($1) ?? Int.max) }
    }

    private var flockNumbers: [Int] {
        var list = activeFlocks.filter { sameHouse($0.house, house) }.map { $0.flockNo }
        if let e = existing, sameHouse(e.houseNumber, house), let n = e.flockNo { list.append(n) }
        return Array(Set(list)).sorted(by: >)
    }

    private var cycleDay: Int? {
        guard let n = flockNo,
              let flock = vm.store.flocks.first(where: { sameHouse($0.house, house) && $0.flockNo == n && !$0.deleted }),
              let start = Days.parseDelivery(flock.deliveryDate) else { return nil }
        return Days.between(start, date)
    }

    private var diseaseOptions: [String] {
        CalFmt.merged([AL.list("treatment_disease_list"), AL.list("disease_list"),
                       CalFmt.custom("treat_diseases"), CalFmt.custom("diseases")])
    }

    private var methodOptions: [String] {
        CalFmt.merged([AL.list("vacc_method_list"), CalFmt.custom("methods")])
    }

    private var stockOptions: [StPharm] {
        var seen = Set<String>()
        var out: [StPharm] = []
        let sorted = vm.pharmacy
            .filter { sameHouse($0.houseNumber, house) }
            .filter { isVaccination ? $0.medicineType.lowercased() == "vaccine" : $0.target.lowercased() == "treatment" }
            .sorted { $0.dateDayMillis > $1.dateDayMillis }
        for item in sorted where seen.insert(item.medicineName.lowercased()).inserted { out.append(item) }
        return out
    }

    private var stockMatch: StPharm? {
        let typed = trimmed(product)
        return stockOptions.first { $0.medicineName.caseInsensitiveCompare(typed) == .orderedSame }
    }

    private var unitOptions: [String] {
        var list = AL.list("dosage_units_primary") + vm.pharmacy.map { $0.unit }
        if let u = existing?.unit { list.append(u) }
        var seen = Set<String>()
        return list.map { trimmed($0) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    private func beforeLabel(_ n: Int) -> String {
        n == 0 ? AL.t("cal_same_day") : AL.f("cal_days_before", n)
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            Text(AL.t(editing != nil ? "cal_form_edit" : "cal_form_new"))
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(CalC.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    kindRow
                    StDateField(label: AL.t("cal_f_date"), date: $date, pattern: "dd.MM.yyyy")
                        .padding(.top, 10)
                    if let day = cycleDay {
                        Text(AL.f("cal_f_cycle_day", day))
                            .font(.system(size: 12))
                            .foregroundColor(CalC.tealDark)
                            .padding(.top, 4)
                    }

                    StLabeled(label: AL.t("cal_f_house")) {
                        StPicker(placeholder: "-", value: house, options: houses) { picked in
                            house = picked
                            flockNo = flockNumbers.first
                        }
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_flock")) {
                        StPicker(placeholder: "-", value: flockNo.map { AL.f("flock_value", $0) } ?? "",
                                 options: flockNumbers.map { AL.f("flock_value", $0) }) { picked in
                            flockNo = flockNumbers.first { AL.f("flock_value", $0) == picked }
                        }
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_disease")) {
                        comboField(text: $disease, options: diseaseOptions)
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_product")) {
                        StPicker(placeholder: PY.t("p18_choose_product"), value: product,
                                 options: stockOptions.map { $0.medicineName }) { picked in
                            product = picked
                        }
                    }
                    .padding(.top, 10)
                    if stockOptions.isEmpty {
                        Text(PY.t(isVaccination ? "p18_no_stock_vaccine" : "p18_no_stock_medicine"))
                            .font(.system(size: 12))
                            .foregroundColor(CalC.red)
                            .padding(.top, 4)
                    } else if !trimmed(product).isEmpty && stockMatch == nil {
                        Text(AL.t("cal_not_in_stock"))
                            .font(.system(size: 12))
                            .foregroundColor(CalC.red)
                            .padding(.top, 4)
                    }
                    if let match = stockMatch {
                        Text(PY.f("p18_dose_from_stock", MedCalc.dosageUi(match)))
                            .font(.system(size: 12))
                            .foregroundColor(CalC.tealDark)
                            .padding(.top, 4)
                    }

                    if isVaccination {
                        StLabeled(label: AL.t("cal_f_method")) {
                            comboField(text: $method, options: methodOptions)
                        }
                        .padding(.top, 10)
                    }

                    StLabeled(label: AL.t(isVaccination ? "cal_f_amount_doses" : "cal_f_amount_med")) {
                        StTextBox(placeholder: "0", text: $amount, keyboard: .decimalPad)
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_unit")) {
                        StPicker(placeholder: "-", value: unit, options: unitOptions) { unit = $0 }
                    }
                    .padding(.top, 10)

                    if !isVaccination {
                        StLabeled(label: AL.t("cal_f_duration")) {
                            StTextBox(placeholder: "1", text: $duration, keyboard: .numberPad)
                        }
                        .padding(.top, 10)
                        StLabeled(label: AL.t("cal_f_withdrawal")) {
                            StTextBox(placeholder: "0", text: $withdrawal, keyboard: .numberPad)
                        }
                        .padding(.top, 10)
                    }

                    StLabeled(label: AL.t("cal_f_time")) {
                        DatePicker("", selection: $remindTime, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                            .environment(\.locale, Locale(identifier: "en_GB"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_before")) {
                        StPicker(placeholder: "-", value: beforeLabel(before),
                                 options: Self.beforeValues.map { beforeLabel($0) }) { picked in
                            before = Self.beforeValues.first { beforeLabel($0) == picked } ?? 0
                        }
                    }
                    .padding(.top, 10)

                    StLabeled(label: AL.t("cal_f_note")) {
                        StTextBox(placeholder: "", text: $note)
                    }
                    .padding(.top, 10)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()

            if let errorText {
                Text(errorText)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(CalC.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
            }

            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text(AL.t("cancel"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(CalC.tealDark)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xBFE3DF), lineWidth: 1))
                }
                Button { Task { await save() } } label: {
                    ZStack {
                        if vm.busy { ProgressView().tint(.white) } else {
                            Text(AL.t("save"))
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.save))
                }
                .disabled(vm.busy)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Color.white.ignoresSafeArea())
        .presentationBackground(Color.white)
        .presentationDetents([.large])
        .keyboardOKToolbar()
        .task {
            await vm.loadForm()
            if !ready {
                ready = true
                if house.isEmpty, let first = houses.first { house = first }
                if flockNo == nil { flockNo = flockNumbers.first }
                if unit.isEmpty, let first = unitOptions.first { unit = first }
            }
        }
        .onChange(of: product) { _, _ in applyStock() }
        .onChange(of: kind) { _, _ in keepProductValid(); applyStock() }
        .onChange(of: house) { _, _ in keepProductValid() }
        .onChange(of: date) { _, _ in if let m = stockMatch { applyAmount(m) } }
    }

    // MARK: pieces

    private var kindRow: some View {
        HStack(spacing: 8) {
            kindPill("cal_kind_treatment", value: "TREATMENT")
            kindPill("cal_kind_vaccination", value: "VACCINATION")
            Spacer(minLength: 0)
        }
    }

    private func kindPill(_ key: String, value: String) -> some View {
        let on = kind == value
        return Button {
            // The kind of an existing plan cannot change (Android: only when creating).
            if editing == nil { kind = value }
        } label: {
            Text(AL.t(key))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(on ? .white : CalC.grey)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(on ? CalC.teal : Color.white))
                .overlay(Capsule().stroke(on ? CalC.teal : Color(hex: 0xDCE5E8), lineWidth: 1))
        }
    }

    private func comboField(text: Binding<String>, options: [String]) -> some View {
        HStack(spacing: 8) {
            StTextBox(placeholder: "", text: text)
            if !options.isEmpty {
                Menu {
                    ForEach(options, id: \.self) { item in
                        Button(item) { text.wrappedValue = item }
                    }
                } label: {
                    AIcon(name: "ic_chevron_down", size: 20)
                        .frame(width: 44, height: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.stroke, lineWidth: 1))
                }
            }
        }
    }

    /// Android: refreshProduct - unit and withdrawal follow the stock item.
    private func applyStock() {
        guard let match = stockMatch else { return }
        if let u = unitOptions.first(where: { $0.caseInsensitiveCompare(match.unit) == .orderedSame }) { unit = u }
        if !isVaccination && editing == nil { withdrawal = String(match.withdrawalDays) }
        applyAmount(match)
    }

    /// Amount from the dose registered in the storage (birds / water / feed / body weight of the flock on the plan date).
    private func applyAmount(_ item: StPharm) {
        guard let dose = MedCalc.structured(item),
              let inputs = vm.bundle.doseInputs(house: trimmed(house), dayMillis: DLDay.millis(date)),
              let result = MedCalc.autoUsed(dose, inputs: inputs) else { return }
        let converted = MedCalc.convert(result.value, from: result.unit, to: item.unit)
        if converted.isFinite && converted > 0 { amount = CalFmt.amount(converted) }
    }

    /// The medicine must belong to the chosen house and kind; otherwise the choice is cleared.
    private func keepProductValid() {
        if !trimmed(product).isEmpty && stockMatch == nil { product = "" }
    }

    // MARK: save

    private func save() async {
        errorText = nil
        let d = trimmed(disease)
        let p = trimmed(product)
        let m = trimmed(method)
        let amountValue = DLNum.parseDouble(amount)
        let days = Int(trimmed(duration)) ?? 1
        let withdrawalValue = Int(trimmed(withdrawal)) ?? 0

        if trimmed(house).isEmpty || flockNo == nil || d.isEmpty || p.isEmpty || (isVaccination && m.isEmpty) {
            errorText = AL.t("cal_required")
            return
        }
        if stockMatch == nil && editing == nil {
            errorText = PY.t("p18_pick_from_list")
            return
        }
        guard let amountValue, amountValue > 0 else {
            errorText = AL.t("cal_positive")
            return
        }
        if !isVaccination && (days < 1 || days > 14) {
            errorText = AL.t("cal_max14")
            return
        }
        guard let flockNo else { return }

        let now = Int(Date().timeIntervalSince1970 * 1000)
        let plannedDay = DLDay.millis(date)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: remindTime)
        let minutes = (parts.hour ?? 7) * 60 + (parts.minute ?? 0)
        let stock = stockMatch
        let dosageText = trimmed(stock?.dosageText ?? "")

        var payload: [String: Any] = [
            "clientEventId": editing?.clientEventId ?? now,
            "kind": kind,
            "houseNumber": trimmed(house),
            "flockNo": flockNo,
            "plannedDateMillis": plannedDay,
            "disease": d,
            "productName": stock?.medicineName ?? p,
            "dosage": dosageText.isEmpty ? (existing?.dosage ?? "") : dosageText,
            "method": isVaccination ? m : "",
            "plannedAmount": amountValue,
            "unit": unit,
            "treatmentDays": isVaccination ? 1 : days,
            "withdrawalDays": isVaccination ? 0 : min(max(withdrawalValue, 0), 365),
            "remindTimeMinutes": minutes,
            "remindDaysBefore": before,
            "note": trimmed(note),
            "clientUpdatedAtMillis": now
        ]
        if let cycle = cycleDay, (0...400).contains(cycle) { payload["cycleDay"] = cycle }

        CalFmt.remember(isVaccination ? "diseases" : "treat_diseases", d)
        if isVaccination { CalFmt.remember("methods", m) }

        if await vm.save(payload) {
            dismiss()
        } else {
            errorText = vm.toast
        }
    }
}

// MARK: - Plan shared by the Daily Log banner (Android: MedicineCalendarBanner + MedicineCalendarRepository)

/// Skips a broken element instead of failing the whole list.
private struct LossyCalEvent: Decodable {
    let value: CalEvent?
    init(from decoder: Decoder) throws { value = try? CalEvent(from: decoder) }
}

/// The planned events the banner shows. Reloaded every time the Daily Log is shown, when the app comes back
/// and after a registration; an event closed on the phone disappears at once, even before the server confirms it.
@MainActor
final class CalendarPlan: ObservableObject {
    static let shared = CalendarPlan()

    @Published private(set) var events: [CalEvent] = []
    private var closedHere = Set<Int>()
    private var loading = false

    /// Planned events that are not registered yet.
    var open: [CalEvent] {
        let pending = MedCalendarLinks.pendingEventIds
        return events.filter { $0.status == "PLANNED" && !closedHere.contains($0.id) && !pending.contains($0.id) }
    }

    func refresh(_ api: ApiClient) async {
        if loading { return }
        loading = true
        defer { loading = false }
        await MedCalendarLinks.flush(api)
        if let list: [LossyCalEvent] = try? await api.get("/api/medicine/calendar") {
            events = list.compactMap { $0.value }
            closedHere = closedHere.filter { id in events.contains { $0.id == id && $0.status == "PLANNED" } }
        }
        await CalReminders.reschedule(open)
    }

    /// The event was registered: hide it and cancel its reminders.
    func markClosed(_ eventId: Int, api: ApiClient) {
        closedHere.insert(eventId)
        objectWillChange.send()
        let center = UNUserNotificationCenter.current()
        Task {
            let prefix = "bfm.cal.\(eventId)."
            let pending = await center.pendingNotificationRequests().map { $0.identifier }.filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: pending)
            let delivered = await center.deliveredNotifications().map { $0.request.identifier }.filter { $0.hasPrefix(prefix) }
            center.removeDeliveredNotifications(withIdentifiers: delivered)
            await refresh(api)
        }
    }
}

// MARK: - Banner (Android: MedicineCalendarBanner on the Daily Log screen)

struct CalendarBanner: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var plan = CalendarPlan.shared

    private let maxLines = 3

    private func line(_ e: CalEvent) -> String {
        let today = DLDay.millis(Date())
        return "\(CalFmt.whenLabel(e, today: today)): \(CalFmt.kindLabel(e.kind)) \u{2022} \(AL.f("house_value", e.houseNumber)) \u{2022} \(CalFmt.describe(e))"
    }

    var body: some View {
        let active = CalFmt.activeToday(plan.open)
        // The container always has a real child (the invisible line at the end): modifiers on an EMPTY group,
        // while nothing is shown yet, are never run by SwiftUI, and then the plan would never be loaded.
        VStack(spacing: 0) {
            if !active.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\u{1F514} " + AL.t("cal_banner_title"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(CalC.tealDark)
                    // Each planned item opens its registration form, filled in; saving it closes the item.
                    ForEach(active.prefix(maxLines)) { e in
                        NavigationLink(value: Route.medicineEvent(e.registrationPrefill)) {
                            Text(line(e) + "  \u{203A}")
                                .font(.system(size: 13))
                                .foregroundColor(CalC.text)
                                .lineSpacing(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if active.count > maxLines {
                        Text(AL.f("cal_banner_more", active.count - maxLines))
                            .font(.system(size: 13))
                            .foregroundColor(CalC.text)
                    }
                    NavigationLink(value: Route.medicineCalendar) {
                        Text(AL.t("cal_banner_open") + " \u{2192}")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(CalC.tealDark)
                            .padding(.top, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xE8F7F5)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xBFE3DF), lineWidth: 1))
                .padding(.bottom, 10)
            }
            Color.clear.frame(height: 1)
        }
        // Every time the screen is shown (also when coming back from the registration or the calendar).
        .onAppear { Task { await plan.refresh(store.api) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await plan.refresh(store.api) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Offline.synced)) { _ in
            Task { await plan.refresh(store.api) }
        }
    }
}
