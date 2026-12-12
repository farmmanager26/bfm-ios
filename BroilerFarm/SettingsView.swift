import SwiftUI
import UIKit
import CoreLocation

/// Android: SettingsActivity + activity_settings_new.xml.
struct SettingsView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("bfm.lang") private var lang = ""

    // profile
    @State private var userName = "-"
    @State private var email = "-"
    @State private var farmName = "-"
    @State private var address = ""
    @State private var ws: SWorkspace?

    // switches and flags (re-read when the screen appears)
    @State private var notifOn = NotifPrefs.enabled
    @State private var analyticsOn = SettingsFlags.analytics
    @State private var pinOn = false
    @State private var lastSync: Double = SettingsFlags.lastSync
    @State private var syncing = false

    // dialogs and navigation
    @State private var dialog: SDlg?
    @State private var toastMessage: String?
    @State private var showPin = false
    @State private var showNotif = false
    @State private var showPrivacy = false
    @State private var showPremium = false
    @State private var transferMembers: [SMember] = []
    @State private var deleteFarmToo = false
    @State private var deleteFarmName = ""
    @State private var deleting = false
    @State private var activeSubscription: SettingsApi.ActiveSubscription?
    @State private var deleteConfirmedSubscription = false

    // location
    @StateObject private var fetcher = LocationFetcher()
    @State private var locationErrors = true

    private enum SDlg: String {
        case support, editName, editFarm, editAddress, addressOptions, language
        case password, deleteConfirm, ownerOptions, transfer, deleteFarm, deletePassword
        case activeSubscription
    }

    private var uid: String { auth.session?.uid ?? "" }

    // MARK: body

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    STopBar(title: AL.t("settings")) { dismiss() }

                    profileCard
                        .padding(.top, 4)
                    subscriptionCard
                        .padding(.top, 10)

                    sections

                    Button(action: logOut) {
                        Text(AL.t("log_out"))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(SC.tealText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.tealButton, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 18)

                    Rectangle().fill(Color(hex: 0xE3E8E6)).frame(height: 1).padding(.top, 16)

                    Button(action: deleteTapped) {
                        Text(AL.t("delete_account"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(SC.danger)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)

                    Text(AL.t("settings_delete_hint"))
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0x8A9A96))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 28)
                }
                .padding(.horizontal, 12)
            }
        }
        .overlay { dialogLayer }
        .overlay {
            if deleting {
                ZStack {
                    Color.black.opacity(0.35).ignoresSafeArea()
                    ProgressView().controlSize(.large).tint(.white)
                }
            }
        }
        .toast($toastMessage)
        .animation(.easeInOut(duration: 0.15), value: dialog)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showNotif) { NotificationSettingsView() }
        .navigationDestination(isPresented: $showPrivacy) { PrivacyPolicyView() }
        .fullScreenCover(isPresented: $showPin) {
            PinFlowView(
                steps: pinSteps(),
                onDone: { pins in
                    showPin = false
                    if let newPin = pins.last, !uid.isEmpty {
                        PinStore.set(newPin, uid: uid)
                        PinStore.lastUid = uid
                        pinOn = true
                        toastMessage = AL.t("pin_updated")
                    }
                },
                onClose: { showPin = false }
            )
        }
        .sheet(isPresented: $showPremium, onDismiss: { Task { await loadRemote() } }) {
            SubscriptionView()
        }
        .onAppear { loadLocal() }
        .task { await loadRemote() }
        .onReceive(fetcher.$coordinate) { coordinate in
            guard let coordinate else { return }
            Task {
                let text = await PlaceSearch.address(for: coordinate)
                saveAddress(text)
            }
        }
        .onChange(of: fetcher.denied) { _, denied in
            if denied && locationErrors { toastMessage = AL.t("location_permission_denied") }
        }
        .onChange(of: fetcher.failed) { _, failed in
            if failed && locationErrors { toastMessage = AL.t("location_not_found") }
        }
    }

    private var sections: some View {
        VStack(spacing: 0) {
            SSectionLabel(text: AL.t("account"))
            accountGroup

            SSectionLabel(text: AL.t("farm"))
            farmGroup

            SSectionLabel(text: AL.t("settings_section_data"))
            dataGroup

            SSectionLabel(text: AL.t("settings_section_help"))
            helpGroup
        }
    }

    static let supportEmail = "farm.manager.support@gmail.com"

    /// The Android text is indented inside strings.xml; the indentation is dropped here.
    private var supportMessage: String {
        AL.t("support_text_full")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func copySupportEmail() {
        UIPasteboard.general.string = Self.supportEmail
        let texts = ["en": "Email copied", "uk": "Email \u{0441}\u{043A}\u{043E}\u{043F}\u{456}\u{439}\u{043E}\u{432}\u{430}\u{043D}\u{043E}",
                     "da": "E-mail kopieret", "pl": "Skopiowano adres e-mail", "es": "Correo copiado", "id": "Email disalin"]
        toastMessage = texts[AL.code] ?? texts["en"]
    }

    /// Opens the mail app; when no mail app can handle it the address is copied instead.
    private func openSupportMail() {
        guard let url = URL(string: "mailto:" + Self.supportEmail) else {
            copySupportEmail()
            return
        }
        openURL(url) { accepted in
            if !accepted { copySupportEmail() }
        }
    }

    private func deleteTapped() {
        deleteConfirmedSubscription = false
        // Deleting the account does NOT cancel a store subscription: warn first.
        // If the check cannot be made, continue - the server refuses on its own.
        Task { @MainActor in
            if let info = await SettingsApi.activeSubscription(store.api) {
                activeSubscription = info
                dialog = .activeSubscription
            } else {
                continueDeleteDialog()
            }
        }
    }

    private func continueDeleteDialog() {
        // Android: showDeleteAccountDialog - an organization owner gets the owner options.
        if let ws, ws.isOrganization, ws.isOwner {
            dialog = .ownerOptions
        } else {
            dialog = .deleteConfirm
        }
    }

    // MARK: profile + subscription

    private var profileCard: some View {
        Button { openEdit(.editName) } label: {
            HStack(spacing: 0) {
                Text(initial)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Color.white.opacity(0.22)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(userName)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(email)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: 0xE3F5F2))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)

                AIcon(name: "ic_edit", size: 20, tint: .white)
                    .padding(.leading, 8)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [SC.tealText, SC.tealLight], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
        }
        .buttonStyle(.plain)
    }

    private var initial: String {
        let name = userName.trimmingCharacters(in: .whitespaces)
        if let first = name.first, name != "-" { return String(first).uppercased() }
        return "?"
    }

    private var subscriptionText: String {
        guard let ws else { return AL.t("subscription_loading") }
        if ws.isTrialActive { return AL.f("settings_subscription_trial", ws.trialDaysLeft) }
        switch ws.plan.uppercased() {
        case "PERSONAL_PREMIUM": return AL.t("plan_personal_title")
        case "FARM_PREMIUM": return AL.t("plan_farm_title")
        default: return AL.t("plan_free_title")
        }
    }

    private var subscriptionCard: some View {
        let trial = ws?.isTrialActive ?? true
        return Button { if IAP.purchasesEnabled { showPremium = true } } label: {
            HStack(spacing: 0) {
                SIconBox(symbol: "gearshape.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(AL.t("settings_subscription_title"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(SC.ink)
                    Text(subscriptionText)
                        .font(.system(size: 12))
                        .foregroundColor(trial ? Color(hex: 0x8A6A10) : SC.tealText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
                if IAP.purchasesEnabled {
                    Text("\u{203A}")
                        .font(.system(size: 20))
                        .foregroundColor(SC.chevron)
                        .padding(.leading, 8)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(trial ? Color(hex: 0xFFF7E0) : Color(hex: 0xE8F6F3))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(trial ? Color(hex: 0xF3D98A) : Color(hex: 0xBFE3DC), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Without in-app purchases the row only shows the plan (nothing to tap).
        .allowsHitTesting(IAP.purchasesEnabled)
    }

    // MARK: groups

    private var languageLabel: String {
        switch AL.code {
        case "uk": return "\u{0423}\u{043A}\u{0440}\u{0430}\u{0457}\u{043D}\u{0441}\u{044C}\u{043A}\u{0430}"
        case "da": return "Dansk"
        case "pl": return "Polski"
        case "es": return "Espa\u{00F1}ol"
        case "id": return "Bahasa Indonesia"
        default: return "English"
        }
    }

    private var languageFlag: String {
        switch AL.code {
        case "uk": return "\u{1F1FA}\u{1F1E6}"
        case "da": return "\u{1F1E9}\u{1F1F0}"
        case "pl": return "\u{1F1F5}\u{1F1F1}"
        case "es": return "\u{1F1EA}\u{1F1F8}"
        case "id": return "\u{1F1EE}\u{1F1E9}"
        default: return "\u{1F1EC}\u{1F1E7}"
        }
    }

    private func rowButton<Content: View>(minHeight: CGFloat = 52, vertical: CGFloat = 6, action: @escaping () -> Void,
                                          @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            HStack(spacing: 0) { content() }
                .padding(.horizontal, 12)
                .padding(.vertical, vertical)
                .frame(minHeight: minHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func rowTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15))
            .foregroundColor(SC.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
    }

    private var chevron: some View {
        Text("\u{203A}")
            .font(.system(size: 20))
            .foregroundColor(SC.chevron)
            .padding(.leading, 8)
    }

    private var accountGroup: some View {
        SGroup {
            rowButton(action: { dialog = .password }) {
                SIconBox(symbol: "lock.fill")
                rowTitle(AL.t("password"))
                Text(AL.t("settings_change")).font(.system(size: 14)).foregroundColor(SC.sub).padding(.leading, 8)
                chevron
            }
            SDivider()
            rowButton(action: { showPin = true }) {
                SIconBox(symbol: "lock.open.fill")
                rowTitle(AL.t("pin_code"))
                Text(pinOn ? AL.t("settings_change") : AL.t("not_set"))
                    .font(.system(size: 14)).foregroundColor(SC.sub).padding(.leading, 8)
                chevron
            }
            SDivider()
            rowButton(action: { dialog = .language }) {
                SIconBox(asset: "ic_language")
                rowTitle(AL.t("language"))
                Text(languageFlag).font(.system(size: 18)).padding(.leading, 8)
                Text(languageLabel)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(SC.ink)
                    .padding(.leading, 8)
                Text("\u{25BE}").font(.system(size: 14)).foregroundColor(SC.chevron).padding(.leading, 6)
            }
        }
    }

    private var hasFarmId: Bool { (ws?.isOrganization ?? false) && !(ws?.joinCode.isEmpty ?? true) }

    private var farmGroup: some View {
        SGroup {
            rowButton(action: { openEdit(.editFarm) }) {
                SIconBox(asset: "ic_poultry_house")
                rowTitle(AL.t("farm_name"))
                Text(farmName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(SC.ink)
                    .lineLimit(1)
                    .padding(.leading, 8)
                AIcon(name: "ic_edit", size: 18, tint: SC.chevron).padding(.leading, 8)
            }
            SDivider()
            addressRow
            if hasFarmId {
                SDivider()
                rowButton(action: copyFarmId) {
                    SIconBox(symbol: "info.circle.fill")
                    rowTitle(AL.t("farm_id"))
                    Text(ws?.joinCode ?? "-")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(SC.ink)
                        .padding(.leading, 8)
                }
            }
            SDivider()
            notificationRow
        }
    }

    private var addressRow: some View {
        HStack(alignment: .center, spacing: 0) {
            SIconBox(asset: "ic_location")
            VStack(alignment: .leading, spacing: 0) {
                Text(AL.t("farm_address"))
                    .font(.system(size: 12))
                    .foregroundColor(SC.muted)
                Text(address.isEmpty ? "-" : address)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(SC.ink)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 1)
                Button { requestLocation(showErrors: true) } label: {
                    SMiniButton(title: AL.t("settings_use_location"))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
            AIcon(name: "ic_edit", size: 18, tint: SC.chevron).padding(.leading, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { dialog = .addressOptions }
    }

    private var notificationRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                SIconBox(asset: "ic_notification")
                VStack(alignment: .leading, spacing: 3) {
                    Text(AL.t("notification"))
                        .font(.system(size: 15))
                        .foregroundColor(SC.ink)
                    if notifOn {
                        HStack(spacing: 4) {
                            chip(AL.t("settings_chip_treatment"), on: NotifPrefs.treatment)
                            chip(AL.t("settings_chip_feed"), on: NotifPrefs.feed)
                            chip(AL.t("settings_chip_slaughter"), on: NotifPrefs.slaughter)
                        }
                    } else {
                        Text(AL.t("notifications_disabled"))
                            .font(.system(size: 12))
                            .foregroundColor(SC.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
            }
            .contentShape(Rectangle())
            .onTapGesture { showNotif = true }

            Toggle("", isOn: Binding(get: { notifOn }, set: { setNotifications($0) }))
                .labelsHidden()
                .tint(AT.teal)
                .padding(.leading, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
    }

    private func chip(_ text: String, on: Bool) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(on ? Color(hex: 0x12803A) : SC.sub)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Color(hex: 0xE4F6EA) : Color(hex: 0xECEEF0)))
    }

    private var syncText: String {
        if lastSync == 0 { return AL.t("sync_not_yet") }
        let date = Date(timeIntervalSince1970: lastSync / 1000)
        let locale = Locale(identifier: AL.code)
        if Calendar.current.isDateInToday(date) {
            let f = DateFormatter()
            f.locale = locale
            f.dateFormat = "HH:mm"
            return AL.f("settings_sync_today", f.string(from: date))
        }
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = "dd.MM.yyyy HH:mm"
        return AL.f("settings_sync_last", f.string(from: date))
    }

    private var syncDot: Color {
        if lastSync == 0 { return Color(hex: 0x9AA5A1) }
        let age = Date().timeIntervalSince1970 * 1000 - lastSync
        return age <= 24 * 3600 * 1000 ? Color(hex: 0x16A34A) : Color(hex: 0xE08A00)
    }

    private var dataGroup: some View {
        SGroup {
            rowButton(action: runSync) {
                SIconBox(asset: "ic_backup")
                VStack(alignment: .leading, spacing: 2) {
                    Text(AL.t("sync_farm_data"))
                        .font(.system(size: 15))
                        .foregroundColor(SC.ink)
                    HStack(spacing: 6) {
                        Circle().fill(syncDot).frame(width: 8, height: 8)
                        Text(syncText)
                            .font(.system(size: 12))
                            .foregroundColor(SC.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
                SMiniButton(title: AL.t("settings_sync_btn")).padding(.leading, 8)
            }
            .opacity(syncing ? 0.6 : 1)
            .disabled(syncing)
        }
    }

    private var helpGroup: some View {
        SGroup {
            rowButton(action: { dialog = .support }) {
                SIconBox(symbol: "phone.fill")
                rowTitle(AL.t("support_short_text"))
                chevron
            }
            if ws?.hasWebAccess == true {
                SDivider()
                rowButton(action: openPortal) {
                    SIconBox(symbol: "globe")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(AL.t("web_portal_settings_title"))
                            .font(.system(size: 15))
                            .foregroundColor(SC.ink)
                        Text(AL.t("web_portal_settings_hint"))
                            .font(.system(size: 12))
                            .foregroundColor(SC.muted)
                        Text(AL.t("web_portal_url"))
                            .font(.system(size: 12))
                            .foregroundColor(SC.tealText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                    Text("\u{2197}")
                        .font(.system(size: 18))
                        .foregroundColor(SC.chevron)
                        .padding(.leading, 8)
                }
            }
            SDivider()
            rowButton(action: { showPrivacy = true }) {
                SIconBox(symbol: "lock.shield.fill")
                rowTitle(AL.t("privacy_policy"))
                chevron
            }
            SDivider()
            HStack(spacing: 0) {
                SIconBox(symbol: "info.circle.fill")
                VStack(alignment: .leading, spacing: 1) {
                    Text(AL.t("settings_analytics"))
                        .font(.system(size: 15))
                        .foregroundColor(SC.ink)
                    Text(AL.t("settings_analytics_sub"))
                        .font(.system(size: 12))
                        .foregroundColor(SC.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
                Toggle("", isOn: Binding(get: { analyticsOn }, set: { value in
                    analyticsOn = value
                    SettingsFlags.analytics = value
                }))
                .labelsHidden()
                .tint(AT.teal)
                .padding(.leading, 8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .onTapGesture {
                analyticsOn.toggle()
                SettingsFlags.analytics = analyticsOn
            }
            SDivider()
            HStack(spacing: 0) {
                SIconBox(symbol: "info.circle.fill")
                rowTitle(AL.t("app_version"))
                Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    .font(.system(size: 14))
                    .foregroundColor(SC.sub)
                    .padding(.leading, 8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 52)
        }
    }

    // MARK: dialogs

    @ViewBuilder
    private var dialogLayer: some View {
        if let dialog {
            SDialogLayer(onDismiss: { if !deleting { self.dialog = nil } }) {
                dialogContent(dialog)
            }
        }
    }

    @ViewBuilder
    private func dialogContent(_ kind: SDlg) -> some View {
        switch kind {
        case .support:
            SDialogCard(title: AL.t("support_title"), message: supportMessage,
                        positive: AL.t("ok"), onPositive: { dialog = nil }, body: {
                VStack(spacing: 0) {
                    SOptionRow(icon: "\u{2709}", label: Self.supportEmail) { openSupportMail() }
                    SOptionRow(icon: "\u{29C9}", label: AL.t("cal_btn_copy")) { copySupportEmail() }
                }
            })

        case .editName:
            SEditDialog(title: AL.t("change_username"), initial: userName == "-" ? "" : userName,
                        onSave: { value in
                            ProfileStore.setUserName(value, uid: uid)
                            userName = value
                            dialog = nil
                            toastMessage = AL.t("username_updated")
                        },
                        onCancel: { dialog = nil })

        case .editFarm:
            SEditDialog(title: AL.t("change_farm_name"), initial: farmName == "-" ? "" : farmName,
                        onSave: { value in
                            ProfileStore.setFarmName(value, uid: uid)
                            farmName = value
                            dialog = nil
                            toastMessage = AL.t("farm_name_updated")
                        },
                        onCancel: { dialog = nil })

        case .editAddress:
            SEditDialog(title: AL.t("change_farm_address"), initial: address,
                        onSave: { value in
                            dialog = nil
                            saveAddress(value)
                        },
                        onCancel: { dialog = nil })

        case .addressOptions:
            SDialogCard(title: AL.t("change_farm_address"), negative: AL.t("cancel"),
                        onNegative: { dialog = nil }, body: {
                VStack(spacing: 0) {
                    SOptionRow(icon: "\u{270E}", label: AL.t("enter_address_manually")) {
                        openEdit(.editAddress)
                    }
                    SOptionRow(icon: "\u{1F4CD}", label: AL.t("use_current_location"), subtitle: AL.t("dlg_use_location_sub")) {
                        dialog = nil
                        requestLocation(showErrors: true)
                    }
                }
            })

        case .language:
            SDialogCard(title: AL.t("select_language"), negative: AL.t("cancel"),
                        onNegative: { dialog = nil }, body: {
                VStack(spacing: 0) {
                    languageRow("\u{1F1EC}\u{1F1E7}", "English", "en")
                    languageRow("\u{1F1FA}\u{1F1E6}", "\u{0423}\u{043A}\u{0440}\u{0430}\u{0457}\u{043D}\u{0441}\u{044C}\u{043A}\u{0430}", "uk")
                    languageRow("\u{1F1F5}\u{1F1F1}", "Polski", "pl")
                    languageRow("\u{1F1EA}\u{1F1F8}", "Espa\u{00F1}ol", "es")
                    languageRow("\u{1F1E9}\u{1F1F0}", "Dansk", "da")
                    languageRow("\u{1F1EE}\u{1F1E9}", "Bahasa Indonesia", "id")
                }
            })

        case .password:
            SPasswordDialog(
                onDone: {
                    dialog = nil
                    toastMessage = AL.t("password_updated")
                },
                onFailure: { text in toastMessage = text },
                onCancel: { dialog = nil }
            )

        case .deleteConfirm:
            SDialogCard(badge: "\u{1F5D1}", danger: true, title: AL.t("delete_account"),
                        message: AL.t("delete_account_confirm"),
                        positive: AL.t("delete"), negative: AL.t("cancel"),
                        onPositive: {
                            deleteFarmToo = false
                            dialog = .deletePassword
                        },
                        onNegative: { dialog = nil }, body: { EmptyView() })

        case .activeSubscription:
            SDialogCard(badge: "\u{26A0}", danger: true,
                        title: AL.t("delete_account_subscription_title"),
                        message: AL.f("delete_account_subscription_message",
                                      SettingsApi.subscriptionPlanName(activeSubscription?.plan ?? ""),
                                      SettingsApi.subscriptionDateText(activeSubscription?.validUntil ?? "")),
                        positive: AL.t("delete_account_anyway"), negative: AL.t("cancel"),
                        onPositive: {
                            deleteConfirmedSubscription = true
                            continueDeleteDialog()
                        },
                        onNegative: { dialog = nil }, body: {
                if activeSubscription?.provider == "APP_STORE",
                   let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                    SOptionRow(icon: "\u{25B6}", label: AL.t("delete_account_open_store")) { openURL(url) }
                }
            })

        case .ownerOptions:
            SDialogCard(title: AL.t("owner_delete_title"), message: AL.t("owner_delete_message"),
                        negative: AL.t("cancel"), onNegative: { dialog = nil }, body: {
                VStack(spacing: 0) {
                    SOptionRow(icon: "\u{21C4}", label: AL.t("transfer_ownership")) { startTransfer() }
                    SOptionRow(icon: "\u{1F5D1}", label: AL.t("delete_farm_and_account"), dangerous: true) {
                        deleteFarmName = ws?.name ?? farmName
                        dialog = .deleteFarm
                    }
                }
            })

        case .transfer:
            SDialogCard(title: AL.t("choose_new_owner"), negative: AL.t("cancel"),
                        onNegative: { dialog = nil }, body: {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(transferMembers.indices, id: \.self) { index in
                            let member = transferMembers[index]
                            SOptionRow(icon: member.title.first.map { String($0).uppercased() } ?? "?",
                                       label: member.title, subtitle: member.role) {
                                transfer(to: member)
                            }
                        }
                    }
                }
                .frame(maxHeight: min(CGFloat(max(transferMembers.count, 1)) * 66, 330))
            })

        case .deleteFarm:
            SDeleteFarmDialog(
                farmName: deleteFarmName,
                onConfirm: {
                    deleteFarmToo = true
                    dialog = .deletePassword
                },
                onCancel: { dialog = nil }
            )

        case .deletePassword:
            SDeletePasswordDialog(
                onConfirm: { password in
                    dialog = nil
                    Task { await deleteAccount(password: password) }
                },
                onCancel: { dialog = nil }
            )
        }
    }

    private func languageRow(_ flag: String, _ label: String, _ code: String) -> some View {
        SOptionRow(icon: flag, label: label, selected: AL.code == code, boxedIcon: false) {
            dialog = nil
            lang = code
        }
    }

    // MARK: actions

    private func openEdit(_ kind: SDlg) {
        dialog = kind
    }

    private func loadLocal() {
        guard let session = auth.session else { return }
        let fallbackName = session.displayName ?? String(session.email.split(separator: "@").first ?? "")
        userName = ProfileStore.userName(uid: session.uid, fallback: fallbackName.isEmpty ? "-" : fallbackName)
        email = session.email.isEmpty ? AL.t("email_not_available") : session.email
        farmName = ProfileStore.farmName(uid: session.uid, fallback: ws?.name ?? store.workspace?.name ?? "-")
        address = ProfileStore.farmAddress(uid: session.uid)
        pinOn = PinStore.isEnabled(uid: session.uid)
        notifOn = NotifPrefs.enabled
        analyticsOn = SettingsFlags.analytics
        lastSync = SettingsFlags.lastSync
    }

    @MainActor
    private func loadRemote() async {
        if let loaded = await SettingsApi.activeWorkspace(store.api, currentId: store.workspace?.id) {
            ws = loaded
            if let session = auth.session {
                farmName = ProfileStore.farmName(uid: session.uid, fallback: loaded.name)
            }
        }
        // Android: maybeAutoFillFarmAddress
        if address.isEmpty { autoFillAddress() }
    }

    private func autoFillAddress() {
        if fetcherAuthorized() {
            requestLocation(showErrors: false)
        } else if !SettingsFlags.askedLocation {
            SettingsFlags.askedLocation = true
            requestLocation(showErrors: false)
        }
    }

    private func fetcherAuthorized() -> Bool {
        let status = CLLocationManager().authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    private func requestLocation(showErrors: Bool) {
        locationErrors = showErrors
        fetcher.denied = false
        fetcher.failed = false
        fetcher.request()
    }

    private func saveAddress(_ text: String) {
        ProfileStore.setFarmAddress(text, uid: uid)
        address = text
        toastMessage = AL.t("farm_address_updated")
    }

    private func copyFarmId() {
        let value = ws?.joinCode.trimmingCharacters(in: .whitespaces) ?? ""
        guard !value.isEmpty else { return }
        UIPasteboard.general.string = value
        toastMessage = AL.t("farm_id_copied")
    }

    private func openPortal() {
        if let url = URL(string: AL.t("web_portal_url")) {
            openURL(url)
        } else {
            toastMessage = AL.t("web_portal_url")
        }
    }

    private func setNotifications(_ on: Bool) {
        notifOn = on
        NotifPrefs.enabled = on
        if on {
            Task {
                if await Reminders.requestPermission() {
                    await Reminders.refresh(api: store.api, force: true)
                } else {
                    toastMessage = AL.t("notification_permission_denied")
                }
            }
        } else {
            Reminders.cancelAll()
        }
    }

    /// Android: btnFarmSync. The data lives on the server, so the sync reloads it.
    private func runSync() {
        if syncing { return }
        syncing = true
        toastMessage = AL.t("syncing_farm_data")
        Task {
            await store.load()
            if let failure = store.error {
                toastMessage = AL.f("farm_sync_failed", failure)
            } else {
                let now = Date().timeIntervalSince1970 * 1000
                SettingsFlags.lastSync = now
                lastSync = now
                toastMessage = AL.t("farm_sync_success")
                if let loaded = await SettingsApi.activeWorkspace(store.api, currentId: store.workspace?.id) { ws = loaded }
                await Reminders.refresh(api: store.api, force: true)
            }
            syncing = false
        }
    }

    private func logOut() {
        Reminders.cancelAll()
        app.notice = AL.t("logged_out")
        app.stage = .login
        auth.signOut()
    }

    private func pinSteps() -> [PinFlowStep] {
        let id = uid
        guard !id.isEmpty else { return [] }
        let hint = AL.t("enter_4_digit_pin")
        let had = PinStore.isEnabled(uid: id)
        var steps: [PinFlowStep] = []
        if had {
            steps.append(PinFlowStep(title: AL.t("old_pin"), subtitle: hint) { pin, _ in
                PinStore.verify(pin, uid: id) ? nil : AL.t("wrong_old_pin")
            })
        }
        steps.append(PinFlowStep(title: AL.t("new_pin"), subtitle: hint) { pin, _ in
            (had && PinStore.verify(pin, uid: id)) ? AL.t("new_pin_must_be_different") : nil
        })
        steps.append(PinFlowStep(title: AL.t("repeat_new_pin"), subtitle: hint) { pin, earlier in
            pin == earlier.last ? nil : AL.t("new_pins_do_not_match")
        })
        return steps
    }

    // MARK: owner / delete flow

    private func startTransfer() {
        guard let ws else { return }
        let me = uid
        Task {
            do {
                let all = try await SettingsApi.members(store.api, workspaceId: ws.id)
                let candidates = all.filter { $0.firebaseUid != me }
                if candidates.isEmpty {
                    dialog = nil
                    toastMessage = AL.t("no_transfer_candidates")
                } else {
                    transferMembers = candidates
                    dialog = .transfer
                }
            } catch {
                dialog = nil
                toastMessage = AL.f("delete_failed", SettingsApi.failureText(error))
            }
        }
    }

    private func transfer(to member: SMember) {
        guard let ws else { return }
        dialog = nil
        Task {
            do {
                try await SettingsApi.transferOwnership(store.api, workspaceId: ws.id, targetUid: member.firebaseUid)
                toastMessage = AL.t("ownership_transferred")
                deleteFarmToo = false
                if let loaded = await SettingsApi.activeWorkspace(store.api, currentId: ws.id) { self.ws = loaded }
                dialog = .deletePassword
            } catch {
                toastMessage = AL.f("delete_failed", SettingsApi.failureText(error))
            }
        }
    }

    /// Android: deleteAccount() - password check, farm delete (owner), server data, Firebase user.
    @MainActor
    private func deleteAccount(password: String) async {
        guard let session = auth.session else {
            toastMessage = AL.t("firebase_user_not_found")
            return
        }
        let id = session.uid
        let farm = deleteFarmToo
        let confirmName = deleteFarmName
        deleting = true
        defer { deleting = false }
        do {
            try await auth.verifyPassword(password)
            Reminders.cancelAll()
            if farm {
                guard let ws else { throw AuthFailure.network("No active workspace") }
                try await SettingsApi.deleteWorkspace(store.api, workspaceId: ws.id, confirmName: confirmName)
            }
            try await SettingsApi.deleteAccountData(store.api, confirmActiveSubscription: deleteConfirmedSubscription)
            try await auth.deleteFirebaseUser()

            // Android: clearApplicationUserData() - everything of this user is removed.
            PinStore.clear(uid: id)
            PinStore.lastUid = nil
            ProfileStore.clear(uid: id)
            NotifPrefs.reset()
            SettingsFlags.lastSync = 0
            SettingsFlags.analytics = false
            app.notice = AL.t("account_deleted")
            app.stage = .login
            auth.signOut()
        } catch AuthFailure.wrongCredentials {
            toastMessage = AL.t("wrong_password")
        } catch {
            toastMessage = AL.f("delete_failed", SettingsApi.failureText(error))
        }
    }
}

// MARK: - Dialog bodies with their own state

private struct SEditDialog: View {
    let title: String
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var text: String
    @State private var error: String?

    init(title: String, initial: String, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.title = title
        self.onSave = onSave
        self.onCancel = onCancel
        _text = State(initialValue: initial)
    }

    var body: some View {
        SDialogCard(title: title, positive: AL.t("save"), negative: AL.t("cancel"),
                    onPositive: {
                        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if value.isEmpty {
                            error = AL.t("field_cannot_be_empty")
                        } else {
                            onSave(value)
                        }
                    },
                    onNegative: onCancel, body: {
            SField(label: title, text: $text, error: error, autoFocus: true)
        })
        .onChange(of: text) { _, _ in error = nil }
    }
}

private struct SPasswordDialog: View {
    @EnvironmentObject private var auth: AuthService
    let onDone: () -> Void
    let onFailure: (String) -> Void
    let onCancel: () -> Void

    @State private var oldValue = ""
    @State private var newValue = ""
    @State private var repeatValue = ""
    @State private var oldError: String?
    @State private var newError: String?
    @State private var repeatError: String?
    @State private var busy = false

    var body: some View {
        SDialogCard(title: AL.t("change_password"), positive: AL.t("save"), negative: AL.t("cancel"),
                    busy: busy, onPositive: submit, onNegative: onCancel, body: {
            VStack(spacing: 0) {
                SField(label: AL.t("old_password"), text: $oldValue, secure: true, error: oldError, autoFocus: true)
                SField(label: AL.t("new_password"), text: $newValue, secure: true, error: newError)
                SField(label: AL.t("repeat_new_password"), text: $repeatValue, secure: true, error: repeatError)
            }
        })
        .onChange(of: oldValue) { _, _ in oldError = nil }
        .onChange(of: newValue) { _, _ in newError = nil }
        .onChange(of: repeatValue) { _, _ in repeatError = nil }
    }

    private func submit() {
        if oldValue.trimmingCharacters(in: .whitespaces).isEmpty {
            oldError = AL.t("enter_old_password")
            return
        }
        if newValue.count < 6 {
            newError = AL.t("password_min_6")
            return
        }
        if newValue != repeatValue {
            repeatError = AL.t("passwords_do_not_match")
            return
        }
        if oldValue == newValue {
            newError = AL.t("new_password_must_differ")
            return
        }
        busy = true
        Task {
            do {
                try await auth.changePassword(old: oldValue, new: newValue)
                busy = false
                onDone()
            } catch AuthFailure.wrongCredentials {
                busy = false
                oldError = AL.t("wrong_old_password")
            } catch {
                busy = false
                onFailure(AL.f("password_update_failed", SettingsApi.failureText(error)))
            }
        }
    }
}

private struct SDeleteFarmDialog: View {
    let farmName: String
    let onConfirm: () -> Void
    let onCancel: () -> Void

    @State private var typed = ""
    @State private var error: String?

    var body: some View {
        SDialogCard(badge: "\u{26A0}", danger: true, title: AL.t("delete_farm_and_account"),
                    message: AL.t("type_farm_name_to_confirm") + "\n\n" + farmName,
                    positive: AL.t("delete"), negative: AL.t("cancel"),
                    onPositive: {
                        if typed.trimmingCharacters(in: .whitespacesAndNewlines) != farmName {
                            error = AL.t("farm_name_confirmation_mismatch")
                        } else {
                            onConfirm()
                        }
                    },
                    onNegative: onCancel, body: {
            SField(label: farmName, text: $typed, error: error, autoFocus: true)
        })
        .onChange(of: typed) { _, _ in error = nil }
    }
}

private struct SDeletePasswordDialog: View {
    let onConfirm: (String) -> Void
    let onCancel: () -> Void

    @State private var password = ""
    @State private var error: String?

    var body: some View {
        SDialogCard(badge: "\u{1F512}", danger: true, title: AL.t("confirm_deletion"),
                    message: AL.t("enter_password_to_delete_account"),
                    positive: AL.t("delete"), negative: AL.t("cancel"),
                    onPositive: {
                        let value = password.trimmingCharacters(in: .whitespacesAndNewlines)
                        if value.isEmpty {
                            error = AL.t("enter_password")
                        } else {
                            onConfirm(value)
                        }
                    },
                    onNegative: onCancel, body: {
            SField(label: AL.t("enter_password"), text: $password, secure: true, error: error, autoFocus: true)
        })
        .onChange(of: password) { _, _ in error = nil }
    }
}
