import SwiftUI

/// Android: PrivacyPolicyActivity + activity_privacy_policy.xml (title and the full policy text).
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            VStack(spacing: 0) {
                STopBar(title: AL.t("privacy_policy"), centered: true) { dismiss() }
                    .padding(.horizontal, 6)

                ScrollView {
                    Text(AL.t("privacy_policy_full_text"))
                        .font(.system(size: 14))
                        .lineSpacing(4)
                        .foregroundColor(Color(hex: 0x333333))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .padding(.bottom, 20)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }
}
