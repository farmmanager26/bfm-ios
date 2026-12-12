import SwiftUI

/// Android: RegistrUser + registr_user_new.xml
struct UserRegistrationView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState

    @State private var mode: RegistrationMode = .privateProfile
    @State private var username = ""
    @State private var joinCode = ""
    @State private var farmName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var agree = false
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var showVerifyInfo = false
    @State private var registeredEmail = ""
    @State private var resolvedJoinCode = ""
    @State private var lookupStatus = ""
    @State private var showTerms = false
    @State private var showPrivacy = false

    // MARK: validation (Android: getUsernameError ...)

    private func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    private var cleanUsername: String { username.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanFarm: String { farmName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var usernameError: String? {
        if cleanUsername.isEmpty { return AL.t("error_required_field") }
        return matches(cleanUsername, "^[\\p{L}0-9 _-]{3,}$") ? nil : AL.t("error_invalid_username")
    }

    private var farmError: String? {
        if mode == .invited { return cleanFarm.isEmpty ? AL.t("farm_id_not_found") : nil }
        if cleanFarm.isEmpty { return AL.t("error_required_field") }
        return matches(cleanFarm, "^[\\p{L}0-9 _-]{2,}$") ? nil : AL.t("error_invalid_farm_name")
    }

    private var emailError: String? {
        if cleanEmail.isEmpty { return AL.t("error_required_field") }
        let parts = cleanEmail.split(separator: "@", omittingEmptySubsequences: false)
        let ok = parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !parts[1].hasSuffix(".") && !cleanEmail.contains(" ")
        return ok ? nil : AL.t("error_invalid_email")
    }

    private var passwordError: String? {
        if password.isEmpty { return AL.t("error_required_field") }
        return password.count < 6 ? AL.t("error_password_short") : nil
    }

    private var confirmError: String? {
        if confirm.isEmpty { return AL.t("error_required_field") }
        return password != confirm ? AL.t("error_passwords_not_match") : nil
    }

    private var formValid: Bool {
        usernameError == nil && farmError == nil && emailError == nil && passwordError == nil && confirmError == nil && agree
    }

    /// Errors appear once the user has typed something (Android shows them on EditText).
    private func visible(_ message: String?, _ value: String) -> String? {
        value.isEmpty ? nil : message
    }

    // MARK: body

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { app.stage = .welcome } label: {
                        AIcon(name: "ic_back", size: 28).frame(width: 48, height: 40, alignment: .leading)
                    }
                    .padding(.top, -8)

                    Text(AL.t("registration"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(AT.text)

                    Text(AL.t("account_type_title"))
                        .font(.system(size: 15))
                        .foregroundColor(AT.subText)
                        .padding(.top, 4)

                    HStack(spacing: 6) {
                        typeCard("account_type_private", .privateProfile)
                        typeCard("account_type_company", .company)
                        typeCard("account_type_join_existing", .invited)
                    }
                    .padding(.top, 14)

                    Text(descriptionText)
                        .font(.system(size: 13))
                        .foregroundColor(AT.subText)
                        .lineSpacing(2)
                        .padding(.leading, 4)
                        .padding(.top, 10)

                    AField(label: AL.t("username"), placeholder: "", text: $username, icon: "ic_user_profile",
                           errorText: visible(usernameError, username))
                        .padding(.top, 14)

                    if mode == .invited {
                        VStack(alignment: .leading, spacing: 0) {
                            AField(label: AL.t("farm_id"), placeholder: "BFM-7K4P2Q8A", text: $joinCode)
                            Text(lookupStatus.isEmpty ? AL.t("farm_id_enter_email_and_code") : lookupStatus)
                                .font(.system(size: 12))
                                .foregroundColor(AT.subText)
                                .padding(.leading, 4)
                                .padding(.top, 5)
                        }
                        .padding(.top, 14)
                    }

                    AField(label: AL.t("farm_name"), placeholder: "", text: $farmName, icon: "icon_farm",
                           errorText: mode == .invited ? nil : visible(farmError, farmName))
                        .disabled(mode == .invited)
                        .opacity(mode == .invited ? 0.75 : 1)
                        .padding(.top, 14)

                    AField(label: AL.t("email"), placeholder: "", text: $email, icon: "ic_email",
                           keyboard: .emailAddress, errorText: visible(emailError, email))
                        .padding(.top, 14)

                    AField(label: AL.t("password"), placeholder: "", text: $password, secure: true,
                           errorText: visible(passwordError, password))
                        .padding(.top, 14)

                    AField(label: AL.t("confirm_password"), placeholder: "", text: $confirm, secure: true,
                           errorText: visible(confirmError, confirm))
                        .padding(.top, 14)

                    HStack(alignment: .center, spacing: 8) {
                        Button { agree.toggle() } label: {
                            AIcon(name: agree ? "ic_checkbox_checked" : "ic_checkbox_unchecked", size: 26)
                                .frame(width: 44, height: 44)
                        }
                        Text(agreeText)
                            .font(.system(size: 14))
                            .lineSpacing(3)
                            .environment(\.openURL, OpenURLAction { url in
                                if url.host == "terms" { showTerms = true }
                                if url.host == "privacy" { showPrivacy = true }
                                return .handled
                            })
                    }
                    .padding(.top, 14)

                    AFilledButton(title: AL.t("register"), busy: busy, enabled: formValid) {
                        Task { await register() }
                    }
                    .padding(.top, 16)

                    Button { app.stage = .login } label: {
                        alreadyText
                            .font(.system(size: 15))
                            .multilineTextAlignment(.center)
                            .padding(6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()
        }
        .toast($toastMessage)
        .alert(PX.t("p16_verify_title"), isPresented: $showVerifyInfo) {
            Button(PX.t("p16_verify_open_mail")) {
                if let url = URL(string: "message://") { UIApplication.shared.open(url) }
                app.stage = .login
            }
            Button(AL.t("ok"), role: .cancel) { app.stage = .login }
        } message: {
            Text(PX.f("p16_verify_message", registeredEmail))
        }
        .onChange(of: joinCode) { _, value in
            let upper = value.uppercased()
            if upper != value { joinCode = upper }
        }
        .onChange(of: mode) { _, _ in
            if mode != .invited {
                resolvedJoinCode = ""
                lookupStatus = ""
            }
        }
        .task(id: "\(mode.rawValue)|\(joinCode)") { await lookupFarm() }
        .sheet(isPresented: $showTerms) {
            TextDocSheet(title: AL.t("terms"), text: AL.t("terms_of_service_full_text"))
        }
        .sheet(isPresented: $showPrivacy) {
            TextDocSheet(title: AL.t("privacy_policy_short"), text: AL.t("privacy_policy_full_text"))
        }
    }

    // MARK: pieces

    private var descriptionText: String {
        switch mode {
        case .privateProfile: return AL.t("account_type_private_description")
        case .company: return AL.t("account_type_company_description")
        case .invited: return AL.t("register_as_invited_employee_active")
        }
    }

    private func typeCard(_ key: String, _ value: RegistrationMode) -> some View {
        let on = mode == value
        return Button { mode = value } label: {
            Text(AL.t(key))
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundColor(on ? AT.tealText : AT.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 76)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Color(hex: 0xE9F8F5) : Color.white))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(on ? AT.tealButton : Color(hex: 0xDCE5E2), lineWidth: on ? 2 : 1)
                )
        }
    }

    private var agreeText: AttributedString {
        let terms = AL.t("terms")
        let privacy = AL.t("privacy_policy_short")
        var text = AttributedString(AL.f("agree_terms_privacy", terms, privacy))
        text.foregroundColor = AT.text
        if let r = text.range(of: terms) {
            text[r].link = URL(string: "bfm://terms")
            text[r].foregroundColor = AT.tealText
        }
        if let r = text.range(of: privacy) {
            text[r].link = URL(string: "bfm://privacy")
            text[r].foregroundColor = AT.tealText
        }
        return text
    }

    private var alreadyText: Text {
        let full = AL.t("terms_text_2")
        if let r = full.range(of: "? ") {
            let head = String(full[..<r.upperBound])
            let tail = String(full[r.upperBound...])
            return Text(head).foregroundColor(AT.subText) + Text(tail).foregroundColor(AT.tealText).bold()
        }
        return Text(full).foregroundColor(AT.tealText).bold()
    }

    // MARK: actions

    /// Android: scheduleFarmLookup (550 ms after the last key press).
    private func lookupFarm() async {
        guard mode == .invited else { return }
        let code = joinCode.trimmingCharacters(in: .whitespacesAndNewlines)
        resolvedJoinCode = ""
        if code.count < 6 {
            farmName = ""
            lookupStatus = AL.t("farm_id_enter_code")
            return
        }
        lookupStatus = AL.t("farm_id_checking")
        try? await Task.sleep(nanoseconds: 550_000_000)
        if Task.isCancelled { return }

        let encoded = code.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? code
        do {
            let farm: PublicFarm = try await store.api.getPublic("/api/v1/public/workspaces/join/\(encoded)")
            if Task.isCancelled || mode != .invited { return }
            resolvedJoinCode = farm.joinCode
            farmName = farm.workspaceName
            lookupStatus = AL.f("farm_id_found_format", farm.workspaceName)
        } catch {
            if Task.isCancelled { return }
            resolvedJoinCode = ""
            farmName = ""
            if let api = error as? ApiError {
                lookupStatus = AL.f("farm_id_lookup_error_format", api.status)
            } else {
                lookupStatus = AL.t("farm_id_not_found")
            }
        }
    }

    private func register() async {
        guard formValid else {
            toastMessage = AL.t("fix_form_errors")
            return
        }
        if mode == .invited && (resolvedJoinCode.isEmpty || cleanFarm.isEmpty) {
            toastMessage = AL.t("farm_id_not_found")
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await auth.register(email: cleanEmail, password: password, displayName: cleanUsername)
            RegistrationProfileStore.save(email: cleanEmail, mode: mode, farmName: cleanFarm,
                                          joinCode: mode == .invited ? resolvedJoinCode : "")
            // Explain what to do next; the login screen opens when the person closes the message.
            registeredEmail = cleanEmail
            showVerifyInfo = true
        } catch AuthFailure.network(let message) {
            toastMessage = AL.f("registration_failed", message)
        } catch {
            toastMessage = AL.f("registration_failed", error.localizedDescription)
        }
    }
}

/// Terms / Privacy Policy text (Android: TermsActivity, PrivacyPolicyActivity).
struct TextDocSheet: View {
    let title: String
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 14))
                    .foregroundColor(AT.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .background(AT.screenBg.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AL.t("ok")) { dismiss() }
                }
            }
        }
    }
}
