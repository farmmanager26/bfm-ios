import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var store: FarmStore

    var body: some View {
        List {
            Section(L.t("account")) {
                row(L.t("email"), auth.session?.email ?? "-")
            }

            Section(L.t("farm")) {
                row(L.t("farm"), store.workspace?.name ?? "-")
            }

            Section {
                Button(role: .destructive) {
                    auth.signOut()
                } label: {
                    Text(L.t("signout"))
                }
            }

            Section {
                row(L.t("version"), Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
            }
        }
        .navigationTitle(L.t("settings"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(Theme.muted)
        }
    }
}
