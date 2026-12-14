import SwiftUI
import UserNotifications

// MARK: - Design tokens (Android: activity_settings_new.xml, bg_set_*.xml)

enum SC {
    static let tealText = Color(hex: 0x0E7C6E)
    static let tealButton = Color(hex: 0x00A79D)
    static let tealLight = Color(hex: 0x12A08F)
    static let ink = Color(hex: 0x1F2937)
    static let sub = Color(hex: 0x6B7A77)
    static let muted = Color(hex: 0x7A8A86)
    static let chevron = Color(hex: 0x9FB0AB)
    static let divider = Color(hex: 0xEDF2F0)
    static let groupStroke = Color(hex: 0xDCE5E2)
    static let iconBg = Color(hex: 0xE3F5F2)
    static let fieldStroke = Color(hex: 0xC5D3CF)
    static let danger = Color(hex: 0xC62828)
    static let dialogText = Color(hex: 0x5B6B67)
}

// MARK: - Profile (Android: the local users row - username, farmName, farmAddress)

enum ProfileStore {
    private static func key(_ uid: String, _ field: String) -> String { "bfm.profile." + uid + "." + field }

    private static func read(_ uid: String, _ field: String) -> String {
        UserDefaults.standard.string(forKey: key(uid, field)) ?? ""
    }

    static func userName(uid: String, fallback: String) -> String {
        let value = read(uid, "name")
        return value.isEmpty ? fallback : value
    }

    static func setUserName(_ value: String, uid: String) {
        UserDefaults.standard.set(value, forKey: key(uid, "name"))
    }

    static func farmName(uid: String, fallback: String) -> String {
        let value = read(uid, "farm")
        return value.isEmpty ? fallback : value
    }

    static func setFarmName(_ value: String, uid: String) {
        UserDefaults.standard.set(value, forKey: key(uid, "farm"))
    }

    static func farmAddress(uid: String) -> String { read(uid, "address") }

    static func setFarmAddress(_ value: String, uid: String) {
        UserDefaults.standard.set(value, forKey: key(uid, "address"))
    }

    static func clear(uid: String) {
        for field in ["name", "farm", "address"] {
            UserDefaults.standard.removeObject(forKey: key(uid, field))
        }
    }
}

// MARK: - Local switches (Android: SettingsNotificationPrefs, ConsentManager, farm_sync_prefs)

enum NotifPrefs {
    private static let d = UserDefaults.standard

    static var enabled: Bool {
        get { d.object(forKey: "bfm.notif.enabled") as? Bool ?? false }
        set { d.set(newValue, forKey: "bfm.notif.enabled") }
    }

    static var treatment: Bool {
        get { d.object(forKey: "bfm.notif.treatment") as? Bool ?? true }
        set { d.set(newValue, forKey: "bfm.notif.treatment") }
    }

    static var feed: Bool {
        get { d.object(forKey: "bfm.notif.feed") as? Bool ?? true }
        set { d.set(newValue, forKey: "bfm.notif.feed") }
    }

    static var slaughter: Bool {
        get { d.object(forKey: "bfm.notif.slaughter") as? Bool ?? true }
        set { d.set(newValue, forKey: "bfm.notif.slaughter") }
    }

    static var feedThresholdKg: Int {
        get { d.object(forKey: "bfm.notif.feedKg") as? Int ?? 1000 }
        set { d.set(newValue, forKey: "bfm.notif.feedKg") }
    }

    static var slaughterDay: Int {
        get { d.object(forKey: "bfm.notif.slaughterDay") as? Int ?? 35 }
        set { d.set(newValue, forKey: "bfm.notif.slaughterDay") }
    }

    static var slaughterBeforeDays: Int {
        get { d.object(forKey: "bfm.notif.beforeDays") as? Int ?? 3 }
        set { d.set(newValue, forKey: "bfm.notif.beforeDays") }
    }

    static func reset() {
        for key in ["enabled", "treatment", "feed", "slaughter", "feedKg", "slaughterDay", "beforeDays"] {
            d.removeObject(forKey: "bfm.notif." + key)
        }
    }
}

enum SettingsFlags {
    /// Android: ConsentManager.isGranted / set (analytics and crash reports; off until allowed).
    static var analytics: Bool {
        get { UserDefaults.standard.bool(forKey: "bfm.analytics") }
        set { UserDefaults.standard.set(newValue, forKey: "bfm.analytics") }
    }

    /// Android: farm_sync_prefs / last_farm_sync_time (milliseconds, 0 = never).
    static var lastSync: Double {
        get { UserDefaults.standard.double(forKey: "bfm.lastFarmSync") }
        set { UserDefaults.standard.set(newValue, forKey: "bfm.lastFarmSync") }
    }

    /// Android: farm_address_auto / location_permission_requested.
    static var askedLocation: Bool {
        get { UserDefaults.standard.bool(forKey: "bfm.askedLocation") }
        set { UserDefaults.standard.set(newValue, forKey: "bfm.askedLocation") }
    }
}

// MARK: - Server models (Android: WorkspaceResponse, WorkspaceMemberResponse)

struct SWorkspace: Decodable {
    let id: String
    let name: String
    let type: String
    let joinCode: String
    let role: String
    let plan: String
    let subscriptionStatus: String
    let trialEndsAt: String
    let webAccessEnabled: Bool
    /// Features of the plan that works right now (nil = the server did not say; nothing is locked then).
    let features: [String]?
    /// How many poultry houses the plan allows (nil = unknown).
    let maxHouses: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, type, joinCode, role, plan, subscriptionStatus, trialEndsAt, webAccessEnabled, features, maxHouses
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id)
        name = c.str(.name)
        type = c.str(.type)
        joinCode = c.str(.joinCode)
        role = c.str(.role)
        plan = c.str(.plan)
        subscriptionStatus = c.str(.subscriptionStatus)
        trialEndsAt = c.str(.trialEndsAt)
        webAccessEnabled = c.flag(.webAccessEnabled)
        features = try? c.decode([String].self, forKey: .features)
        maxHouses = try? c.decode(Int.self, forKey: .maxHouses)
    }

    /// True only when the server listed the plan's features and this one is not among them.
    func lacksFeature(_ feature: String) -> Bool {
        guard let features else { return false }
        return !features.contains { $0.caseInsensitiveCompare(feature) == .orderedSame }
    }

    var isOrganization: Bool { type.caseInsensitiveCompare("ORGANIZATION") == .orderedSame }
    var isOwner: Bool { role.caseInsensitiveCompare("OWNER") == .orderedSame }

    /// Android: WorkspaceSession.isWebAccessEnabled (the owner always has web access).
    var hasWebAccess: Bool { isOwner || webAccessEnabled }

    /// Android: Instant.parse(trialEndsAt)
    var trialEndMillis: Double {
        if trialEndsAt.isEmpty { return 0 }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: trialEndsAt) { return date.timeIntervalSince1970 * 1000 }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: trialEndsAt) { return date.timeIntervalSince1970 * 1000 }
        // Instants with 6-9 fraction digits: cut the fraction to milliseconds.
        if let dot = trialEndsAt.firstIndex(of: "."), let zone = trialEndsAt.firstIndex(where: { $0 == "Z" || $0 == "+" }) {
            let fraction = String(trialEndsAt[trialEndsAt.index(after: dot)..<zone].prefix(3))
            let rebuilt = String(trialEndsAt[..<dot]) + "." + fraction + String(trialEndsAt[zone...])
            if let date = withFraction.date(from: rebuilt) { return date.timeIntervalSince1970 * 1000 }
        }
        return 0
    }

    /// Android: WorkspaceSession.isTrialActive
    var isTrialActive: Bool {
        subscriptionStatus.caseInsensitiveCompare("TRIAL") == .orderedSame
            && trialEndMillis > Date().timeIntervalSince1970 * 1000
    }

    /// Android: AccessManager.trialDaysLeft
    var trialDaysLeft: Int {
        let remaining = trialEndMillis - Date().timeIntervalSince1970 * 1000
        if !isTrialActive || remaining <= 0 { return 0 }
        return Int((remaining / 86_400_000).rounded(.up))
    }
}

struct SMember: Decodable {
    let firebaseUid: String
    let email: String
    let displayName: String
    let role: String
    let status: String

    enum CodingKeys: String, CodingKey { case firebaseUid, email, displayName, role, status }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        firebaseUid = c.str(.firebaseUid)
        email = c.str(.email)
        displayName = c.str(.displayName)
        role = c.str(.role)
        status = c.str(.status)
    }

    /// Android: displayName, else email, else the uid.
    var title: String {
        if !displayName.trimmingCharacters(in: .whitespaces).isEmpty { return displayName }
        if !email.isEmpty { return email }
        return firebaseUid
    }
}

enum SettingsApi {
    private static func escape(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// Android: WorkspaceRepository.refreshActiveWorkspace (the workspace the app is using).
    static func activeWorkspace(_ api: ApiClient, currentId: String?) async -> SWorkspace? {
        guard let all: [SWorkspace] = try? await api.get("/api/v1/workspaces", includeWorkspace: false) else { return nil }
        return all.first(where: { $0.id == currentId }) ?? all.first
    }

    /// Android: WorkspaceRepository.listActiveFarmMembers
    static func members(_ api: ApiClient, workspaceId: String) async throws -> [SMember] {
        let all: [SMember] = try await api.get("/api/v1/workspaces/\(workspaceId)/team/members")
        return all.filter { $0.status.caseInsensitiveCompare("ACTIVE") == .orderedSame }
    }

    static func transferOwnership(_ api: ApiClient, workspaceId: String, targetUid: String) async throws {
        try await api.sendJSON("POST", "/api/v1/workspaces/\(workspaceId)/transfer-ownership", ["targetUid": targetUid])
    }

    static func deleteWorkspace(_ api: ApiClient, workspaceId: String, confirmName: String) async throws {
        try await api.send("DELETE", "/api/v1/workspaces/\(workspaceId)?confirmName=\(escape(confirmName))")
    }

    /// Android: ServerBackupRepository.deleteAccountData -> DELETE api/v1/account
    /// `confirmActiveSubscription`: the person was told that a store subscription is still running.
    static func deleteAccountData(_ api: ApiClient, confirmActiveSubscription: Bool = false) async throws {
        let path = confirmActiveSubscription
            ? "/api/v1/account?confirmActiveSubscription=true"
            : "/api/v1/account"
        try await api.send("DELETE", path, includeWorkspace: false)
    }

    /// A paid store subscription that is still being billed on a farm this person owns.
    struct ActiveSubscription {
        let plan: String
        let provider: String
        let validUntil: String
    }

    /// Android: ServerBackupRepository.accountDeletionCheck -> GET api/v1/account/deletion-check.
    /// Nil when there is none, or when the check could not be made (the server then refuses on its own).
    static func activeSubscription(_ api: ApiClient) async -> ActiveSubscription? {
        guard let data = try? await api.send("GET", "/api/v1/account/deletion-check", includeWorkspace: false),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (object["activeSubscription"] as? Bool) == true
        else { return nil }
        return ActiveSubscription(
            plan: object["plan"] as? String ?? "",
            provider: object["billingProvider"] as? String ?? "",
            validUntil: object["validUntil"] as? String ?? ""
        )
    }

    /// "2026-12-31T10:00:00Z" (with or without fractions) -> a medium date in the app language.
    static func subscriptionDateText(_ iso: String) -> String {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = fractional.date(from: iso) ?? plain.date(from: iso) else { return "\u{2014}" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AL.code)
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    static func subscriptionPlanName(_ plan: String) -> String {
        switch plan {
        case "FARM_PREMIUM": return "Farm Premium"
        case "PERSONAL_PREMIUM": return "Personal Premium"
        default: return plan.isEmpty ? "Premium" : plan
        }
    }

    /// Android: `Server HTTP <code>` for server errors, otherwise the message.
    static func failureText(_ error: Error) -> String {
        if let api = error as? ApiError { return "Server HTTP \(api.status)" }
        if case AuthFailure.network(let message) = error { return message }
        return error.localizedDescription
    }
}

// MARK: - Dialog pieces (Android: StyledAlert)

/// Dim background and a centered card. A tap outside the card closes it, like an Android AlertDialog.
struct SDialogLayer<Content: View>: View {
    let onDismiss: () -> Void
    let content: Content

    init(onDismiss: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.onDismiss = onDismiss
        self.content = content()
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            content
                .frame(maxWidth: 420)
                .padding(.horizontal, 20)
        }
        .transition(.opacity)
    }
}

/// The white rounded card: optional round badge, title, message, body and two buttons.
struct SDialogCard<Inner: View>: View {
    var badge: String? = nil
    var danger = false
    var title: String? = nil
    var message: String? = nil
    var positive: String? = nil
    var negative: String? = nil
    var busy = false
    var onPositive: () -> Void = {}
    var onNegative: () -> Void = {}
    let bodyContent: Inner

    init(badge: String? = nil, danger: Bool = false, title: String? = nil, message: String? = nil,
         positive: String? = nil, negative: String? = nil, busy: Bool = false,
         onPositive: @escaping () -> Void = {}, onNegative: @escaping () -> Void = {},
         @ViewBuilder body: () -> Inner) {
        self.badge = badge
        self.danger = danger
        self.title = title
        self.message = message
        self.positive = positive
        self.negative = negative
        self.busy = busy
        self.onPositive = onPositive
        self.onNegative = onNegative
        self.bodyContent = body()
    }

    private var accent: Color { danger ? Color(hex: 0xD32F2F) : SC.tealButton }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let badge {
                Text(badge)
                    .font(.system(size: 18))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(danger ? Color(hex: 0xFDECEA) : SC.iconBg))
                    .padding(.bottom, 10)
            }
            if let title {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(SC.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message {
                Text(message)
                    .font(.system(size: 14))
                    .lineSpacing(2)
                    .foregroundColor(SC.dialogText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }

            bodyContent

            if positive != nil || negative != nil {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    if let negative {
                        Button(action: onNegative) {
                            Text(negative)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(SC.dialogText)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 42)
                        }
                        .buttonStyle(.plain)
                    }
                    if let positive {
                        Button(action: onPositive) {
                            ZStack {
                                Text(positive)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                    .opacity(busy ? 0 : 1)
                                if busy { ProgressView().tint(.white) }
                            }
                            .padding(.horizontal, 18)
                            .frame(minHeight: 42)
                            .background(Capsule().fill(accent))
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
                .padding(.top, 16)
            }
        }
        .padding(.top, 20)
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white))
    }
}

/// A rounded row used for choices: [icon] title / subtitle and a chevron or a check mark.
struct SOptionRow: View {
    var icon: String? = nil
    let label: String
    var subtitle: String? = nil
    var selected = false
    var dangerous = false
    var boxedIcon = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if let icon {
                    if boxedIcon {
                        Text(icon)
                            .font(.system(size: 14))
                            .foregroundColor(dangerous ? SC.danger : SC.tealText)
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(dangerous ? Color(hex: 0xFDECEA) : SC.iconBg))
                    } else {
                        Text(icon)
                            .font(.system(size: 22))
                            .frame(width: 34, height: 34)
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(label)
                        .font(.system(size: 15))
                        .foregroundColor(dangerous ? SC.danger : SC.ink)
                        .multilineTextAlignment(.leading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundColor(SC.muted)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, icon != nil ? 11 : 4)

                Text(selected ? "\u{2713}" : "\u{203A}")
                    .font(.system(size: selected ? 17 : 20, weight: selected ? .bold : .regular))
                    .foregroundColor(selected ? SC.tealButton : (dangerous ? SC.danger : SC.chevron))
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color(hex: 0xE9F8F5) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? SC.tealButton : SC.groupStroke, lineWidth: selected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }
}

/// Outlined text field with a floating label and an error line (Android: AlertField / TextInputLayout).
struct SField: View {
    let label: String
    @Binding var text: String
    var secure = false
    var keyboard: UIKeyboardType = .default
    var maxLength = 0
    var error: String? = nil
    var autoFocus = false

    @FocusState private var focused: Bool
    @State private var reveal = false

    private var floating: Bool { focused || !text.isEmpty }
    private var stroke: Color {
        if error != nil { return AT.error }
        return focused ? SC.tealButton : Color(hex: 0x8C9A96)
    }
    private var labelColor: Color {
        if error != nil { return AT.error }
        return focused ? SC.tealText : SC.sub
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(stroke, lineWidth: (focused || error != nil) ? 2 : 1)

                HStack(spacing: 6) {
                    Group {
                        if secure && !reveal {
                            SecureField("", text: $text)
                        } else {
                            TextField("", text: $text)
                                .keyboardType(keyboard)
                        }
                    }
                    .focused($focused)
                    .font(.system(size: 16))
                    .foregroundColor(SC.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    if secure {
                        Button { reveal.toggle() } label: {
                            AIcon(name: reveal ? "eye_open" : "eye_closed", size: 22, tint: AT.subText)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)

                Text(label)
                    .font(.system(size: floating ? 12 : 16))
                    .foregroundColor(labelColor)
                    .lineLimit(1)
                    .padding(.horizontal, floating ? 4 : 0)
                    .background(floating ? Color.white : Color.clear)
                    .offset(x: floating ? 10 : 14, y: floating ? -28 : 0)
                    .allowsHitTesting(false)
            }
            .frame(height: 56)
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .animation(.easeOut(duration: 0.12), value: floating)

            if let error {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundColor(AT.error)
                    .padding(.leading, 14)
            }
        }
        .padding(.top, 10)
        .onChange(of: text) { _, value in
            if maxLength > 0, value.count > maxLength { text = String(value.prefix(maxLength)) }
        }
        .task {
            if autoFocus {
                try? await Task.sleep(nanoseconds: 250_000_000)
                focused = true
            }
        }
    }
}

// MARK: - Settings screen rows

struct SIconBox: View {
    var asset: String? = nil
    var symbol: String? = nil
    var emoji: String? = nil
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(SC.iconBg)
            if let asset {
                AIcon(name: asset, size: size - 14, tint: SC.tealText)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size - 16, weight: .medium))
                    .foregroundColor(SC.tealText)
            } else if let emoji {
                Text(emoji).font(.system(size: 15))
            }
        }
        .frame(width: size, height: size)
    }
}

struct SGroup<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.groupStroke, lineWidth: 1))
    }
}

struct SSectionLabel: View {
    let text: String
    var top: CGFloat = 14

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.66)
            .foregroundColor(SC.tealText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.top, top)
            .padding(.bottom, 5)
    }
}

struct SDivider: View {
    var leading: CGFloat = 56
    var body: some View {
        Rectangle().fill(SC.divider).frame(height: 1).padding(.leading, leading)
    }
}

/// The small outlined teal button used inside rows.
struct SMiniButton: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(SC.tealText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(SC.tealButton, lineWidth: 1))
    }
}

struct STopBar: View {
    let title: String
    var centered = false
    let onBack: () -> Void

    var body: some View {
        ZStack {
            HStack {
                Button(action: onBack) {
                    AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
                }
                Spacer()
            }
            if centered {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.black)
            } else {
                HStack {
                    Text(title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(SC.ink)
                        .padding(.leading, 52)
                    Spacer()
                }
            }
        }
        .frame(height: 48)
    }
}

// MARK: - Reminders (Android: SettingsReminderWorker, here as local notifications)

enum Reminders {
    private static let feedId = "bfm.reminder.feed"
    private static let slaughterId = "bfm.reminder.slaughter"
    private static let treatmentId = "bfm.reminder.treatment"
    private static var lastRun = Date.distantPast

    /// Android: POST_NOTIFICATIONS request. True when notifications are allowed.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings()
        switch current.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// Android: WorkManager.cancelUniqueWork("settings_reminder_worker")
    static func cancelAll() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [feedId, slaughterId, treatmentId])
    }

    /// The next 08:00 (today when it is still before 08:00).
    private static func nextDelivery() -> Date {
        let calendar = Calendar.current
        let now = Date()
        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = 8
        parts.minute = 0
        let today = calendar.date(from: parts) ?? now.addingTimeInterval(3600)
        if today > now { return today }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)
    }

    private static func schedule(id: String, title: String, text: String, at date: Date,
                                 info: [AnyHashable: Any] = [:]) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        content.sound = .default
        content.userInfo = info
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// One immediate notification per day for a key (so it does not repeat every time the app is opened).
    private static func announceNow(key: String, title: String, text: String, info: [AnyHashable: Any]) async {
        let defaults = UserDefaults.standard
        let storeKey = "bfm.notif.announced." + key
        let today = DLDay.millis(Date())
        if defaults.integer(forKey: storeKey) == today { return }
        defaults.set(today, forKey: storeKey)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        content.sound = .default
        content.userInfo = info
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: "bfm.reminder.now." + key, content: content, trigger: trigger))
    }

    static func sendTest() async {
        let content = UNMutableNotificationContent()
        content.title = AL.t("notif_test_title")
        content.body = AL.t("notif_test_text")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: "bfm.reminder.test", content: content, trigger: trigger))
    }

    private static func remove(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Recomputes the three reminders from the server data and schedules them for the next morning.
    /// A reminder whose data could not be loaded keeps the notification that is already waiting.
    static func refresh(api: ApiClient, force: Bool = false) async {
        guard NotifPrefs.enabled else {
            cancelAll()
            return
        }
        // The app calls this every time it becomes active; the data is only reloaded every 10 minutes.
        if !force, Date().timeIntervalSince(lastRun) < 600 { return }
        lastRun = Date()
        let allowed = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard allowed == .authorized || allowed == .provisional || allowed == .ephemeral else { return }

        let when = nextDelivery()
        let day = DLDay.millis(when)

        // 1. Low feed (Android: checkLowFeed)
        if NotifPrefs.feed {
            // The silo content comes from the server: the same figure the Storage screen shows.
            // The local calculation is only used when the server cannot be reached.
            var items: [String]?
            let balance: StSiloBalanceSnapshot? = try? await api.get("/api/storage/silo-balance?toDayMillis=\(DLDay.millis(Date()))")
            if let balance, !balance.houses.isEmpty {
                items = lowFeedFromServer(balance)
            } else {
                let storage: StSnapshot? = try? await api.get("/api/storage")
                let daily: DLSnapshot? = try? await api.get("/api/daily-log")
                if let storage, let daily { items = lowFeed(feed: storage.feed, logs: daily.logs) }
            }
            if let items {
                if items.isEmpty {
                    remove(feedId)
                } else {
                    await schedule(id: feedId, title: AL.t("notif_low_feed_title"), text: items.joined(separator: "; "),
                                   at: when, info: ["bfm_target": "storage_feed"])
                    // An iPhone cannot run the check by itself at 08:00 like the Android app, so the shortage is also
                    // announced right away, once a day, when the app is opened.
                    await announceNow(key: "feed", title: AL.t("notif_low_feed_title"),
                                      text: items.joined(separator: "; "), info: ["bfm_target": "storage_feed"])
                }
            }
        } else {
            remove(feedId)
        }

        // 2. Slaughter soon (Android: checkSlaughterSoon)
        if NotifPrefs.slaughter {
            let flocks: [Flock]? = try? await api.get("/api/v1/flock-states?includeDeleted=false")
            if let flocks {
                let items = slaughterSoon(flocks: flocks.filter { !$0.deleted }, on: when)
                if items.isEmpty {
                    remove(slaughterId)
                } else {
                    await schedule(id: slaughterId, title: AL.t("notif_slaughter_title"), text: items.joined(separator: "; "), at: when)
                }
            }
        } else {
            remove(slaughterId)
        }

        // 3. Treatments running that day (Android: checkTreatments)
        if NotifPrefs.treatment {
            let treatments: [MedTreatment]? = try? await api.get("/api/medicine/treatments")
            if let treatments {
                let items = activeTreatments(treatments, day: day)
                if items.isEmpty {
                    remove(treatmentId)
                } else {
                    await schedule(id: treatmentId, title: AL.t("notif_treatment_title"), text: items.joined(separator: "; "), at: when)
                }
            }
        } else {
            remove(treatmentId)
        }
    }

    private static func lowFeedFromServer(_ snapshot: StSiloBalanceSnapshot) -> [String] {
        var result: [String] = []
        for house in snapshot.houses {
            for silo in house.silos where silo.contentKg < Double(NotifPrefs.feedThresholdKg) {
                let houseText = AL.f("house_value", house.houseNumber)
                let siloText = AL.f("silo_label_storage", silo.siloNo)
                result.append(AL.f("notif_feed_item_format", houseText + " \u{2022} " + siloText, max(0, silo.contentKg)))
            }
        }
        return result
    }

    /// Silo balance = everything delivered - everything the daily records took from that silo.
    private static func lowFeed(feed: [StFeed], logs: [DLEntry]) -> [String] {
        var order: [String] = []
        var groups: [String: [StFeed]] = [:]
        for item in feed {
            let key = item.houseNumber.lowercased() + "|" + item.siloNo
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(item)
        }
        var result: [String] = []
        for key in order {
            guard let items = groups[key], let first = items.first else { continue }
            let income = items.reduce(0) { $0 + $1.quantityKg }
            let consumed = logs
                .filter { sameHouse($0.houseNumber, first.houseNumber) && $0.siloNo == first.siloNo }
                .reduce(0) { $0 + $1.feedKg }
            let balance = income - consumed
            if balance < Double(NotifPrefs.feedThresholdKg) {
                let houseText = AL.f("house_value", first.houseNumber)
                let siloText = AL.f("silo_label_storage", first.siloNo)
                result.append(AL.f("notif_feed_item_format", houseText + " \u{2022} " + siloText, balance))
            }
        }
        return result
    }

    private static func slaughterSoon(flocks: [Flock], on date: Date) -> [String] {
        let slaughterDay = NotifPrefs.slaughterDay
        let before = NotifPrefs.slaughterBeforeDays
        let active = flocks.filter { FO.isActive($0.status) && $0.currentBirdCount > 0 }
        let houses = Array(Set(active.map { $0.house })).sorted()
        var result: [String] = []
        for house in houses {
            for flock in active.filter({ $0.house == house }).sorted(by: { $0.flockNo > $1.flockNo }) {
                guard let delivery = Days.parseDelivery(flock.deliveryDate) else { continue }
                let growDay = max(1, Days.between(delivery, date) + 1)
                if growDay >= slaughterDay - before && growDay <= slaughterDay {
                    result.append(AL.f("notif_slaughter_item_format", house, String(flock.flockNo), growDay))
                }
            }
        }
        return result
    }

    private static func activeTreatments(_ list: [MedTreatment], day: Int) -> [String] {
        var result: [String] = []
        for item in list {
            let last = item.startDateMillis + (item.treatmentDays - 1) * 86_400_000
            guard item.startDateMillis <= day, last >= day else { continue }
            let houseText = AL.f("house_value", item.houseNumber)
            if let flockNo = item.flockNo {
                result.append(houseText + " \u{2022} " + AL.f("flock_value", flockNo) + ": " + item.medicineName)
            } else {
                result.append(houseText + ": " + item.medicineName)
            }
        }
        return result
    }
}
