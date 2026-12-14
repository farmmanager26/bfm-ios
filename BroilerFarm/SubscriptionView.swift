import SwiftUI
import StoreKit

/// Subscription screen: Personal Premium / Farm Premium, monthly or yearly, paid with Apple.
/// Prices and period come from the App Store (never typed in by hand).
struct SubscriptionView: View {
    @EnvironmentObject private var store: FarmStore
    @ObservedObject private var sub = SubscriptionStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var status: SubscriptionApi.Status?
    @State private var showTerms = false
    @State private var showPrivacy = false

    private var messageShown: Binding<Bool> {
        Binding(get: { sub.message != nil }, set: { if !$0 { sub.message = nil } })
    }

    /// A plan that is paid through ANOTHER store must not be paid a second time here:
    /// the server would refuse it after Apple had already charged.
    private var paidElsewhere: Bool {
        guard let status, status.paidActive, !status.trial else { return false }
        return status.billingProvider.uppercased() != "APP_STORE"
    }

    private var currentPlan: String { (status?.plan ?? store.workspace?.plan ?? "").uppercased() }
    private var paidHere: Bool {
        guard let status, status.paidActive, !status.trial else { return false }
        return status.billingProvider.uppercased() == "APP_STORE"
    }

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            VStack(spacing: 0) {
                STopBar(title: SK.t("sk_title"), centered: true) { dismiss() }
                    .padding(.horizontal, 6)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        currentCard

                        if paidHere { cancelCard }

                        if paidElsewhere {
                            note(SK.f("sk_other_store", providerName(status?.billingProvider ?? "")))
                        } else if sub.loadingProducts {
                            note(SK.t("sk_loading"))
                        } else if sub.productsFailed {
                            note(SK.t("sk_unavailable"))
                        } else {
                            if !paidHere {
                                planCard(title: AL.t("plan_personal_title"), features: PG.t("pg_personal_features"),
                                         monthly: SubscriptionStore.personalMonthly, yearly: SubscriptionStore.personalYearly)
                            }
                            if !(paidHere && currentPlan == "FARM_PREMIUM") {
                                planCard(title: AL.t("plan_farm_title"), features: PG.t("pg_farm_features"),
                                         monthly: SubscriptionStore.farmMonthly, yearly: SubscriptionStore.farmYearly)
                            }
                        }

                        Button { Task { await sub.restore(store: store) } } label: {
                            Text(SK.t("sk_restore"))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(SC.tealText)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .disabled(sub.busy)

                        if !paidHere {
                            Button { openSubscriptions() } label: {
                                Text(SK.t("sk_manage"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(SC.tealText)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                        }

                        Text(SK.t("sk_legal"))
                            .font(.system(size: 12))
                            .foregroundColor(SC.sub)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 18) {
                            Button(AL.t("terms")) { showTerms = true }
                            Button(AL.t("privacy_policy")) { showPrivacy = true }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(SC.tealText)
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
            }

            if sub.busy {
                Color.black.opacity(0.15).ignoresSafeArea()
                ProgressView()
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            sub.startListening(store: store)
            await sub.loadProducts()
            status = await SubscriptionApi.status(store.api)
        }
        .onChange(of: sub.busy) { _, busy in
            if !busy { Task { status = await SubscriptionApi.status(store.api) } }
        }
        .alert(SK.t("sk_title"), isPresented: messageShown) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(sub.message ?? "")
        }
        .sheet(isPresented: $showTerms) {
            TextDocSheet(title: AL.t("terms"), text: AL.t("terms_of_service_full_text"))
        }
        .sheet(isPresented: $showPrivacy) {
            TextDocSheet(title: AL.t("privacy_policy"), text: AL.t("privacy_policy_full_text"))
        }
    }

    // MARK: pieces

    private var currentCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(SK.t("sk_current"))
                .font(.system(size: 12))
                .foregroundColor(SC.sub)
            Text(planTitle)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(SC.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.groupStroke, lineWidth: 1))
    }

    private func openSubscriptions() {
        if let url = URL(string: "https://apps.apple.com/account/subscriptions") { openURL(url) }
    }

    /// Cancel / manage: a big button right under the current plan, so nobody has to look for it.
    private var cancelCard: some View {
        VStack(spacing: 8) {
            Button { openSubscriptions() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 17, weight: .semibold))
                    Text(PG.t("pg_cancel_sub"))
                        .font(.system(size: 16, weight: .bold))
                }
                .foregroundColor(SC.danger)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(SC.danger, lineWidth: 1.5))
            }
            Text(PG.t("pg_cancel_hint"))
                .font(.system(size: 12))
                .foregroundColor(SC.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var planTitle: String {
        if status?.trial == true { return AL.t("settings_subscription_title") + " \u{00B7} " + PG.t("pg_trial") }
        switch currentPlan {
        case "PERSONAL_PREMIUM": return AL.t("plan_personal_title")
        case "FARM_PREMIUM": return AL.t("plan_farm_title")
        default: return AL.t("plan_free_title")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundColor(SC.dialogText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.groupStroke, lineWidth: 1))
    }

    private func planCard(title: String, features: String, monthly: String, yearly: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(SC.ink)
            Text(features)
                .font(.system(size: 13))
                .foregroundColor(SC.sub)
                .fixedSize(horizontal: false, vertical: true)

            offerButton(id: monthly, periodKey: "sk_per_month", label: SK.t("sk_monthly"))
            offerButton(id: yearly, periodKey: "sk_per_year", label: SK.t("sk_yearly"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.groupStroke, lineWidth: 1))
    }

    @ViewBuilder
    private func offerButton(id: String, periodKey: String, label: String) -> some View {
        if let product = sub.products[id] {
            Button {
                Task { await sub.purchase(product, store: store) }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label)
                            .font(.system(size: 15, weight: .bold))
                        Text(SK.f(periodKey, product.displayPrice))
                            .font(.system(size: 13))
                    }
                    Spacer()
                    Text(SK.t("sk_subscribe"))
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SC.tealButton))
            }
            .disabled(sub.busy)
        }
    }

    private func providerName(_ raw: String) -> String {
        switch raw.uppercased() {
        case "GOOGLE_PLAY": return "Google Play"
        case "APP_STORE": return "App Store"
        default: return raw.isEmpty ? "-" : raw
        }
    }
}
