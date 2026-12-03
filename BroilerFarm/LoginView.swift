import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var auth: AuthService

    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 60)

                Image(systemName: "bird.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white)
                    .frame(width: 88, height: 88)
                    .background(Theme.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                Text("Broiler Farm Manager")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.ink)

                Text(L.t("signin_sub"))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 24)

                VStack(spacing: 12) {
                    TextField(L.t("email"), text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1.5))

                    SecureField(L.t("password"), text: $password)
                        .textContentType(.password)
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1.5))
                }
                .padding(.horizontal, 20)

                if !message.isEmpty {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(Theme.red)
                        .padding(.horizontal, 20)
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task { await submit() }
                } label: {
                    Text(busy ? L.t("signing_in") : L.t("signin"))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Theme.tealDeep.opacity(canSubmit ? 1 : 0.45))
                        .clipShape(Capsule())
                }
                .disabled(!canSubmit)
                .padding(.horizontal, 20)
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var canSubmit: Bool {
        !busy && email.contains("@") && password.count >= 6
    }

    private func submit() async {
        busy = true
        message = ""
        do {
            try await auth.signIn(email: email, password: password)
        } catch AuthFailure.wrongCredentials {
            message = L.t("signin_failed")
        } catch AuthFailure.network(let text) {
            message = text
        } catch {
            message = error.localizedDescription
        }
        busy = false
    }
}
