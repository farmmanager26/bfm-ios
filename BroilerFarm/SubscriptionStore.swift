import Foundation
import StoreKit

/// Switch for buying Premium inside the iPhone app.
///
/// OFF until the Apple agreements are signed and the four subscriptions exist in App Store
/// Connect: the subscription screen would otherwise show "not available" to App Review.
/// Premium bought elsewhere (Google Play, website) still shows as the plan of the farm.
/// To turn the purchase screen on, set this to true.
enum IAP {
    static let purchasesEnabled = false
}

// MARK: - Texts of the subscription screen (en / uk / da / pl / es)

enum SK {
    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    private static let table: [String: [String: String]] = [
        "id": [
            "sk_title": "Langganan",
            "sk_current": "Paket saat ini",
            "sk_monthly": "Bulanan",
            "sk_yearly": "Tahunan",
            "sk_per_month": "%@ / bulan",
            "sk_per_year": "%@ / tahun",
            "sk_subscribe": "Berlangganan",
            "sk_restore": "Pulihkan pembelian",
            "sk_manage": "Kelola langganan",
            "sk_loading": "Memuat harga\u{2026}",
            "sk_unavailable": "Langganan tidak tersedia saat ini. Silakan coba lagi nanti.",
            "sk_success": "Langganan diaktifkan. Terima kasih!",
            "sk_restored": "Pembelian dipulihkan.",
            "sk_nothing_to_restore": "Tidak ditemukan langganan aktif untuk Apple ID ini.",
            "sk_pending": "Pembelian menunggu persetujuan.",
            "sk_error_server": "Pembelian belum dapat dikonfirmasi dengan server. Akan dicoba lagi otomatis. Jika Premium tidak muncul, ketuk Pulihkan pembelian.",
            "sk_error_forbidden": "Pembelian ini milik peternakan atau akun lain, atau hanya pemilik peternakan yang dapat mengelola langganan.",
            "sk_error_conflict": "Langganan ini sudah terhubung ke peternakan lain, atau peternakan ini sudah memiliki paket aktif.",
            "sk_other_store": "Peternakan ini sudah memiliki paket aktif yang dibeli di platform lain (%@). Kelola atau batalkan di toko tersebut.",
            "sk_legal": "Pembayaran dibebankan ke akun Apple ID Anda saat Anda mengonfirmasi pembelian. Langganan diperpanjang otomatis dengan harga yang ditampilkan kecuali dibatalkan minimal 24 jam sebelum akhir periode berjalan. Anda dapat mengelola atau membatalkannya di pengaturan Apple ID (Pengaturan > nama Anda > Langganan).",
        ],
        "en": [
            "sk_title": "Subscription",
            "sk_current": "Current plan",
            "sk_monthly": "Monthly",
            "sk_yearly": "Yearly",
            "sk_per_month": "%@ / month",
            "sk_per_year": "%@ / year",
            "sk_subscribe": "Subscribe",
            "sk_restore": "Restore purchases",
            "sk_manage": "Manage subscription",
            "sk_loading": "Loading prices\u{2026}",
            "sk_unavailable": "Subscriptions are not available right now. Please try again later.",
            "sk_success": "Subscription activated. Thank you!",
            "sk_restored": "Purchases restored.",
            "sk_nothing_to_restore": "No active subscription was found for this Apple ID.",
            "sk_pending": "The purchase is waiting for approval.",
            "sk_error_server": "The purchase could not be confirmed with the server yet. It will be retried automatically. If Premium does not appear, tap Restore purchases.",
            "sk_error_forbidden": "This purchase belongs to another farm or account, or only the farm owner can manage the subscription.",
            "sk_error_conflict": "This subscription is already linked to another farm, or this farm already has an active plan.",
            "sk_other_store": "This farm already has an active plan bought on another platform (%@). Manage or cancel it in that store.",
            "sk_legal": "Payment is charged to your Apple ID account when you confirm the purchase. The subscription renews automatically at the price shown unless it is cancelled at least 24 hours before the end of the current period. You can manage or cancel it in your Apple ID settings (Settings > your name > Subscriptions).",
        ],
        "uk": [
            "sk_title": "Підписка",
            "sk_current": "Поточний план",
            "sk_monthly": "Щомісяця",
            "sk_yearly": "Щороку",
            "sk_per_month": "%@ / місяць",
            "sk_per_year": "%@ / рік",
            "sk_subscribe": "Підписатися",
            "sk_restore": "Відновити покупки",
            "sk_manage": "Керувати підпискою",
            "sk_loading": "Завантаження цін\u{2026}",
            "sk_unavailable": "Підписки зараз недоступні. Спробуйте пізніше.",
            "sk_success": "Підписку активовано. Дякуємо!",
            "sk_restored": "Покупки відновлено.",
            "sk_nothing_to_restore": "Для цього Apple ID активної підписки не знайдено.",
            "sk_pending": "Покупка очікує підтвердження.",
            "sk_error_server": "Покупку поки не вдалося підтвердити на сервері. Спроба повториться автоматично. Якщо Premium не з'явився, натисніть «Відновити покупки».",
            "sk_error_forbidden": "Ця покупка належить іншій фермі чи акаунту, або керувати підпискою може лише власник ферми.",
            "sk_error_conflict": "Ця підписка вже привʼязана до іншої ферми, або в цієї ферми вже є активний план.",
            "sk_other_store": "У цієї ферми вже є активний план, придбаний на іншій платформі (%@). Керуйте ним або скасуйте його в тому магазині.",
            "sk_legal": "Оплата списується з вашого облікового запису Apple ID після підтвердження покупки. Підписка продовжується автоматично за вказаною ціною, якщо її не скасувати щонайменше за 24 години до завершення поточного періоду. Керувати підпискою або скасувати її можна в налаштуваннях Apple ID (Налаштування > ваше імʼя > Підписки).",
        ],
        "da": [
            "sk_title": "Abonnement",
            "sk_current": "Nuværende plan",
            "sk_monthly": "Månedligt",
            "sk_yearly": "Årligt",
            "sk_per_month": "%@ / måned",
            "sk_per_year": "%@ / år",
            "sk_subscribe": "Abonnér",
            "sk_restore": "Gendan køb",
            "sk_manage": "Administrer abonnement",
            "sk_loading": "Henter priser\u{2026}",
            "sk_unavailable": "Abonnementer er ikke tilgængelige lige nu. Prøv igen senere.",
            "sk_success": "Abonnementet er aktiveret. Tak!",
            "sk_restored": "Køb er gendannet.",
            "sk_nothing_to_restore": "Der blev ikke fundet noget aktivt abonnement for dette Apple ID.",
            "sk_pending": "Købet venter på godkendelse.",
            "sk_error_server": "Købet kunne endnu ikke bekræftes på serveren. Det prøves automatisk igen. Hvis Premium ikke vises, tryk på Gendan køb.",
            "sk_error_forbidden": "Dette køb tilhører en anden farm eller konto, eller kun farmens ejer kan administrere abonnementet.",
            "sk_error_conflict": "Dette abonnement er allerede knyttet til en anden farm, eller denne farm har allerede en aktiv plan.",
            "sk_other_store": "Denne farm har allerede en aktiv plan købt på en anden platform (%@). Administrer eller opsig den i den butik.",
            "sk_legal": "Betalingen trækkes fra din Apple ID-konto, når du bekræfter købet. Abonnementet fornyes automatisk til den viste pris, medmindre det opsiges mindst 24 timer før udgangen af den aktuelle periode. Du kan administrere eller opsige det i dine Apple ID-indstillinger (Indstillinger > dit navn > Abonnementer).",
        ],
        "pl": [
            "sk_title": "Subskrypcja",
            "sk_current": "Obecny plan",
            "sk_monthly": "Miesięcznie",
            "sk_yearly": "Rocznie",
            "sk_per_month": "%@ / miesiąc",
            "sk_per_year": "%@ / rok",
            "sk_subscribe": "Subskrybuj",
            "sk_restore": "Przywróć zakupy",
            "sk_manage": "Zarządzaj subskrypcją",
            "sk_loading": "Wczytywanie cen\u{2026}",
            "sk_unavailable": "Subskrypcje są teraz niedostępne. Spróbuj ponownie później.",
            "sk_success": "Subskrypcja aktywowana. Dziękujemy!",
            "sk_restored": "Zakupy przywrócone.",
            "sk_nothing_to_restore": "Nie znaleziono aktywnej subskrypcji dla tego Apple ID.",
            "sk_pending": "Zakup czeka na zatwierdzenie.",
            "sk_error_server": "Zakupu nie udało się jeszcze potwierdzić na serwerze. Próba zostanie powtórzona automatycznie. Jeśli Premium się nie pojawi, dotknij Przywróć zakupy.",
            "sk_error_forbidden": "Ten zakup należy do innej farmy lub konta albo subskrypcją może zarządzać tylko właściciel farmy.",
            "sk_error_conflict": "Ta subskrypcja jest już powiązana z inną farmą albo ta farma ma już aktywny plan.",
            "sk_other_store": "Ta farma ma już aktywny plan kupiony na innej platformie (%@). Zarządzaj nim lub anuluj go w tym sklepie.",
            "sk_legal": "Płatność jest pobierana z konta Apple ID po potwierdzeniu zakupu. Subskrypcja odnawia się automatycznie po podanej cenie, chyba że zostanie anulowana co najmniej 24 godziny przed końcem bieżącego okresu. Możesz nią zarządzać lub ją anulować w ustawieniach Apple ID (Ustawienia > Twoje imię > Subskrypcje).",
        ],
        "es": [
            "sk_title": "Suscripción",
            "sk_current": "Plan actual",
            "sk_monthly": "Mensual",
            "sk_yearly": "Anual",
            "sk_per_month": "%@ / mes",
            "sk_per_year": "%@ / año",
            "sk_subscribe": "Suscribirse",
            "sk_restore": "Restaurar compras",
            "sk_manage": "Gestionar suscripción",
            "sk_loading": "Cargando precios\u{2026}",
            "sk_unavailable": "Las suscripciones no están disponibles ahora. Inténtalo más tarde.",
            "sk_success": "Suscripción activada. ¡Gracias!",
            "sk_restored": "Compras restauradas.",
            "sk_nothing_to_restore": "No se encontró ninguna suscripción activa para este Apple ID.",
            "sk_pending": "La compra está pendiente de aprobación.",
            "sk_error_server": "Aún no se pudo confirmar la compra con el servidor. Se reintentará automáticamente. Si Premium no aparece, toca Restaurar compras.",
            "sk_error_forbidden": "Esta compra pertenece a otra granja o cuenta, o solo el propietario de la granja puede gestionar la suscripción.",
            "sk_error_conflict": "Esta suscripción ya está vinculada a otra granja, o esta granja ya tiene un plan activo.",
            "sk_other_store": "Esta granja ya tiene un plan activo comprado en otra plataforma (%@). Gestiónalo o cancélalo en esa tienda.",
            "sk_legal": "El pago se carga a tu cuenta de Apple ID al confirmar la compra. La suscripción se renueva automáticamente al precio indicado, salvo que se cancele al menos 24 horas antes del final del periodo actual. Puedes gestionarla o cancelarla en los ajustes de tu Apple ID (Ajustes > tu nombre > Suscripciones).",
        ],
    ]
}

// MARK: - Server calls

enum SubscriptionApi {
    /// What the server knows about this farm's plan (GET api/v1/subscription/status).
    struct Status {
        var plan = ""
        var trial = false
        var paidActive = false
        var billingProvider = ""
    }

    static func status(_ api: ApiClient) async -> Status? {
        guard let data = try? await api.send("GET", "/api/v1/subscription/status"),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return nil }
        return Status(
            plan: object["plan"] as? String ?? "",
            trial: object["trial"] as? Bool ?? false,
            paidActive: object["paidActive"] as? Bool ?? false,
            billingProvider: object["billingProvider"] as? String ?? ""
        )
    }

    /// The server asks Apple what this transaction really is - the phone's word is not trusted.
    static func verify(_ api: ApiClient, transactionId: UInt64) async throws {
        try await api.sendJSON(
            "POST",
            "/api/v1/subscription/app-store/verify",
            ["transactionId": String(transactionId)]
        )
    }
}

// MARK: - StoreKit 2

/// Auto-renewable subscriptions bought with Apple. The farm id is attached to every
/// purchase (appAccountToken), so the server can tell whose purchase it is.
@MainActor
final class SubscriptionStore: ObservableObject {
    static let shared = SubscriptionStore()

    static let personalMonthly = "personal_premium_monthly"
    static let personalYearly = "personal_premium_yearly"
    static let farmMonthly = "farm_premium_monthly"
    static let farmYearly = "farm_premium_yearly"
    static let productIds = [personalMonthly, personalYearly, farmMonthly, farmYearly]

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var loadingProducts = false
    @Published private(set) var productsFailed = false
    @Published private(set) var busy = false
    @Published var message: String?

    private var listener: Task<Void, Never>?

    func loadProducts() async {
        guard products.isEmpty else { return }
        loadingProducts = true
        productsFailed = false
        defer { loadingProducts = false }
        do {
            let list = try await Product.products(for: Self.productIds)
            products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
            productsFailed = list.isEmpty
        } catch {
            productsFailed = true
        }
    }

    /// Renewals, purchases made outside the app (offer codes, Family) and purchases that
    /// could not be confirmed earlier arrive here. Started once, as early as possible.
    func startListening(store: FarmStore) {
        guard IAP.purchasesEnabled, listener == nil else { return }
        listener = Task {
            for await update in Transaction.updates {
                _ = await handle(update, store: store, quiet: true)
            }
        }
    }

    func purchase(_ product: Product, store: FarmStore) async {
        guard let workspaceId = store.workspace?.id, let token = UUID(uuidString: workspaceId) else {
            message = SK.t("sk_error_server")
            return
        }
        busy = true
        defer { busy = false }
        do {
            let result = try await product.purchase(options: [.appAccountToken(token)])
            switch result {
            case .success(let verification):
                if await handle(verification, store: store, quiet: false) {
                    message = SK.t("sk_success")
                }
            case .pending:
                message = SK.t("sk_pending")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    /// Required by App Review: bring back a subscription bought on another device.
    func restore(store: FarmStore) async {
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
        } catch {
            message = error.localizedDescription
            return
        }
        var found = false
        var restored = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIds.contains(transaction.productID) else { continue }
            found = true
            if await handle(result, store: store, quiet: false) { restored = true }
        }
        if restored {
            message = SK.t("sk_restored")
        } else if !found {
            message = SK.t("sk_nothing_to_restore")
        }
    }

    /// True when the server accepted the transaction.
    private func handle(_ result: VerificationResult<Transaction>, store: FarmStore, quiet: Bool) async -> Bool {
        guard case .verified(let transaction) = result else { return false }

        guard Self.productIds.contains(transaction.productID) else {
            await transaction.finish()
            return false
        }

        // A refunded or expired transaction unlocks nothing; the server hears about it from Apple.
        if transaction.revocationDate != nil {
            await transaction.finish()
            return false
        }

        do {
            try await SubscriptionApi.verify(store.api, transactionId: transaction.id)
            await transaction.finish()
            await store.load()
            return true
        } catch {
            if let api = error as? ApiError, [400, 403, 404, 409].contains(api.status) {
                // The server will never accept this one: stop StoreKit from redelivering it.
                await transaction.finish()
                if !quiet { message = Self.failureText(api) }
            } else if !quiet {
                // Network or server trouble: NOT finished, StoreKit delivers it again.
                message = SK.t("sk_error_server")
            }
            return false
        }
    }

    private static func failureText(_ error: ApiError) -> String {
        switch error.status {
        case 403: return SK.t("sk_error_forbidden")
        case 409: return SK.t("sk_error_conflict")
        default: return SK.t("sk_error_server")
        }
    }
}
