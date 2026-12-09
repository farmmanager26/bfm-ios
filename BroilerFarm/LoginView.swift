import SwiftUI

/// Android: activity_sign_in_new + SignInActivity.
struct LoginView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState

    @State private var email = ""
    @State private var password = ""
    @State private var emailError: String?
    @State private var passwordError: String?
    @State private var busy = false
    @State private var toastMessage: String?
    @State private var showReset = false
    @State private var resetEmail = ""
    @State private var invitations: [PendingInvitation] = []
    @State private var showInvitations = false

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { app.stage = .welcome } label: {
                        AIcon(name: "ic_back", size: 28)
                            .frame(width: 48, height: 40, alignment: .leading)
                    }
                    .padding(.top, -8)

                    Image("main_logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 44, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)

                    Text(AL.t("signin_title"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(AT.text)
                        .padding(.top, 28)

                    Text(AL.t("signin_subtitle"))
                        .font(.system(size: 15))
                        .foregroundColor(AT.subText)
                        .padding(.top, 4)

                    AField(label: AL.t("email"), placeholder: "farm20@gmail.com", text: $email,
                           icon: "ic_email", keyboard: .emailAddress, errorText: emailError)
                        .padding(.top, 26)

                    AField(label: AL.t("password"), placeholder: "********", text: $password,
                           secure: true, errorText: passwordError)
                        .padding(.top, 14)

                    Button {
                        resetEmail = email
                        showReset = true
                    } label: {
                        Text(AL.t("forgot_password"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AT.tealText)
                            .padding(4)
                    }
                    .padding(.top, 8)

                    AFilledButton(title: AL.t("sign_in"), busy: busy) { Task { await signIn() } }
                        .padding(.top, 20)

                    HStack(spacing: 6) {
                        Text(AL.t("signin_no_account"))
                            .font(.system(size: 15))
                            .foregroundColor(AT.subText)
                        Button {
                            app.stage = .register
                        } label: {
                            Text(AL.t("greate_account"))
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(AT.tealText)
                                .padding(6)
                        }
                    }
                    .padding(.top, 16)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
        }
        .toast($toastMessage)
        .onAppear {
            if let notice = app.notice {
                toastMessage = notice
                app.notice = nil
            }
        }
        .alert(AL.t("forgot_password"), isPresented: $showReset) {
            TextField(AL.t("email"), text: $resetEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
            Button(AL.t("ok")) { Task { await sendReset() } }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text(AL.t("enter_email_for_password_reset"))
        }
        .confirmationDialog(AL.t("multiple_invitations_title"), isPresented: $showInvitations, titleVisibility: .visible) {
            ForEach(invitations) { invitation in
                Button(invitation.workspaceName + " · " + invitation.role) {
                    Task { await accept(invitation) }
                }
            }
            Button(AL.t("cancel"), role: .cancel) {
                auth.signOut()
            }
        } message: {
            Text(AL.t("multiple_invitations_message"))
        }
    }

    // MARK: actions

    private func isValidEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !value.contains(" ")
    }

    private func signIn() async {
        emailError = nil
        passwordError = nil
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanEmail.isEmpty { emailError = AL.t("error_required_field") }
        else if !isValidEmail(cleanEmail) { emailError = AL.t("error_invalid_email") }
        if password.isEmpty { passwordError = AL.t("error_required_field") }
        else if password.count < 6 { passwordError = AL.t("error_password_short") }
        if emailError != nil || passwordError != nil {
            toastMessage = AL.t("fix_form_errors")
            return
        }

        busy = true
        defer { busy = false }

        do {
            try await auth.signIn(email: cleanEmail, password: password)

            // Android: reload() + isEmailVerified, otherwise sign out again.
            guard await auth.isEmailVerified() else {
                auth.signOut()
                toastMessage = AL.t("verify_email_first")
                return
            }

            switch try await store.resolveAfterLogin(email: cleanEmail) {
            case .ready:
                complete()
            case .chooseInvitation(let list):
                invitations = list
                showInvitations = true
            case .missing(let key):
                auth.signOut()
                toastMessage = AL.t(key)
            }
        } catch AuthFailure.wrongCredentials {
            auth.signOut()
            toastMessage = AL.t("error_auth")
        } catch {
            auth.signOut()
            toastMessage = AL.f("error_with_message", error.localizedDescription)
        }
    }

    private func accept(_ invitation: PendingInvitation) async {
        busy = true
        defer { busy = false }
        do {
            try await store.accept(invitation)
            complete()
        } catch {
            auth.signOut()
            toastMessage = AL.f("error_with_message", error.localizedDescription)
        }
    }

    /// Android completeLogin: no PIN yet -> security set-up, otherwise the menu.
    private func complete() {
        guard let uid = auth.session?.uid else { return }
        PinStore.lastUid = uid
        app.stage = PinStore.isEnabled(uid: uid) ? .main : .securitySetup
    }

    private func sendReset() async {
        let value = resetEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidEmail(value) else {
            toastMessage = AL.t("error_invalid_email")
            return
        }
        do {
            try await auth.sendPasswordReset(email: value)
            toastMessage = AL.t("password_reset_email_sent")
        } catch {
            toastMessage = AL.f("error_with_message", error.localizedDescription)
        }
    }
}
