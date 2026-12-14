import SwiftUI

/// Texts for plan limits, locked screens and the subscription screen.
enum PG {
    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    private static let table: [String: [String: String]] = [
        "en": [
            "pg_locked_title": "Premium feature",
            "pg_locked_text": "Productivity is part of the Premium plans. Choose a plan to unlock it.",
            "pg_view_plans": "View plans",
            "pg_house_limit_title": "Poultry house limit reached",
            "pg_house_limit": "Your current plan allows %d poultry house(s). Choose a Premium plan to add more.",
            "pg_house_limit_generic": "A new poultry house cannot be added. The limit of your plan may be reached, or your role does not allow it. Check your plan.",
            "pg_forbidden": "This action is not available for your plan or role.",
            "pg_house_duplicate": "A poultry house with number %@ already exists. Enter another number.",
            "pg_cancel_sub": "Cancel or manage subscription",
            "pg_cancel_hint": "Opens your Apple subscriptions. To stop renewal, cancel at least 24 hours before the renewal date.",
            "pg_trial": "Trial",
            "pg_personal_features": "1 user \u{00B7} up to 6 poultry houses\nProductivity \u{00B7} analytics \u{00B7} PDF reports \u{00B7} custom norms \u{00B7} economy \u{00B7} alerts \u{00B7} cloud backup",
            "pg_farm_features": "Up to 5 users \u{00B7} up to 15 poultry houses\nEverything in Personal + team \u{00B7} roles \u{00B7} invitations \u{00B7} activity log \u{00B7} multi-user synchronization"
        ],
        "uk": [
            "pg_locked_title": "Premium-функція",
            "pg_locked_text": "Продуктивність входить у Premium-плани. Оберіть план, щоб відкрити її.",
            "pg_view_plans": "Переглянути плани",
            "pg_house_limit_title": "Ліміт пташників досягнуто",
            "pg_house_limit": "Ваш поточний план дозволяє %d пташник(ів). Оберіть Premium-план, щоб додати більше.",
            "pg_house_limit_generic": "Новий пташник додати неможливо. Можливо, досягнуто ліміт вашого плану або ваша роль не дозволяє цього. Перевірте свій план.",
            "pg_forbidden": "Ця дія недоступна для вашого плану або ролі.",
            "pg_house_duplicate": "Пташник з номером %@ уже існує. Введіть інший номер.",
            "pg_cancel_sub": "Скасувати або керувати підпискою",
            "pg_cancel_hint": "Відкриває ваші підписки Apple. Щоб підписка не продовжилась, скасуйте її щонайменше за 24 години до дати продовження.",
            "pg_trial": "Пробний період",
            "pg_personal_features": "1 користувач \u{00B7} до 6 пташників\nПродуктивність \u{00B7} аналітика \u{00B7} PDF-звіти \u{00B7} власні норми \u{00B7} економіка \u{00B7} сповіщення \u{00B7} хмарні резервні копії",
            "pg_farm_features": "До 5 користувачів \u{00B7} до 15 пташників\nУсе з Personal + команда \u{00B7} ролі \u{00B7} запрошення \u{00B7} журнал активності \u{00B7} багатокористувацька синхронізація"
        ],
        "da": [
            "pg_locked_title": "Premium-funktion",
            "pg_locked_text": "Produktivitet er en del af Premium-abonnementerne. Vælg et abonnement for at åbne den.",
            "pg_view_plans": "Se abonnementer",
            "pg_house_limit_title": "Grænsen for fjerkræstalde er nået",
            "pg_house_limit": "Dit nuværende abonnement tillader %d fjerkræstald(e). Vælg et Premium-abonnement for at tilføje flere.",
            "pg_house_limit_generic": "Der kan ikke tilføjes en ny fjerkræstald. Grænsen for dit abonnement kan være nået, eller din rolle tillader det ikke. Tjek dit abonnement.",
            "pg_forbidden": "Denne handling er ikke tilgængelig for dit abonnement eller din rolle.",
            "pg_house_duplicate": "En fjerkræstald med nummer %@ findes allerede. Indtast et andet nummer.",
            "pg_cancel_sub": "Opsig eller administrer abonnement",
            "pg_cancel_hint": "Åbner dine Apple-abonnementer. For at undgå fornyelse skal du opsige mindst 24 timer før fornyelsesdatoen.",
            "pg_trial": "Prøveperiode",
            "pg_personal_features": "1 bruger \u{00B7} op til 6 fjerkræstalde\nProduktivitet \u{00B7} analyse \u{00B7} PDF-rapporter \u{00B7} egne normer \u{00B7} økonomi \u{00B7} alarmer \u{00B7} cloud-backup",
            "pg_farm_features": "Op til 5 brugere \u{00B7} op til 15 fjerkræstalde\nAlt i Personal + team \u{00B7} roller \u{00B7} invitationer \u{00B7} aktivitetslog \u{00B7} synkronisering mellem brugere"
        ],
        "pl": [
            "pg_locked_title": "Funkcja Premium",
            "pg_locked_text": "Produktywność jest częścią planów Premium. Wybierz plan, aby ją odblokować.",
            "pg_view_plans": "Zobacz plany",
            "pg_house_limit_title": "Osiągnięto limit kurników",
            "pg_house_limit": "Twój obecny plan pozwala na %d kurnik(ów). Wybierz plan Premium, aby dodać więcej.",
            "pg_house_limit_generic": "Nie można dodać nowego kurnika. Limit planu może być wyczerpany lub Twoja rola na to nie pozwala. Sprawdź swój plan.",
            "pg_forbidden": "Ta czynność jest niedostępna w Twoim planie lub roli.",
            "pg_house_duplicate": "Kurnik o numerze %@ już istnieje. Wpisz inny numer.",
            "pg_cancel_sub": "Anuluj lub zarządzaj subskrypcją",
            "pg_cancel_hint": "Otwiera Twoje subskrypcje Apple. Aby uniknąć odnowienia, anuluj co najmniej 24 godziny przed datą odnowienia.",
            "pg_trial": "Okres próbny",
            "pg_personal_features": "1 użytkownik \u{00B7} do 6 kurników\nProduktywność \u{00B7} analityka \u{00B7} raporty PDF \u{00B7} własne normy \u{00B7} ekonomia \u{00B7} alerty \u{00B7} kopia w chmurze",
            "pg_farm_features": "Do 5 użytkowników \u{00B7} do 15 kurników\nWszystko z Personal + zespół \u{00B7} role \u{00B7} zaproszenia \u{00B7} dziennik aktywności \u{00B7} synchronizacja wielu użytkowników"
        ],
        "es": [
            "pg_locked_title": "Función Premium",
            "pg_locked_text": "Productividad forma parte de los planes Premium. Elige un plan para desbloquearla.",
            "pg_view_plans": "Ver planes",
            "pg_house_limit_title": "Límite de gallineros alcanzado",
            "pg_house_limit": "Tu plan actual permite %d gallinero(s). Elige un plan Premium para añadir más.",
            "pg_house_limit_generic": "No se puede añadir un nuevo gallinero. Puede que se haya alcanzado el límite de tu plan o que tu rol no lo permita. Revisa tu plan.",
            "pg_forbidden": "Esta acción no está disponible para tu plan o tu rol.",
            "pg_house_duplicate": "Ya existe un gallinero con el número %@. Introduce otro número.",
            "pg_cancel_sub": "Cancelar o gestionar suscripción",
            "pg_cancel_hint": "Abre tus suscripciones de Apple. Para evitar la renovación, cancela al menos 24 horas antes de la fecha de renovación.",
            "pg_trial": "Prueba",
            "pg_personal_features": "1 usuario \u{00B7} hasta 6 gallineros\nProductividad \u{00B7} analítica \u{00B7} informes PDF \u{00B7} normas propias \u{00B7} economía \u{00B7} alertas \u{00B7} copia en la nube",
            "pg_farm_features": "Hasta 5 usuarios \u{00B7} hasta 15 gallineros\nTodo lo de Personal + equipo \u{00B7} roles \u{00B7} invitaciones \u{00B7} registro de actividad \u{00B7} sincronización multiusuario"
        ],
        "id": [
            "pg_locked_title": "Fitur Premium",
            "pg_locked_text": "Produktivitas adalah bagian dari paket Premium. Pilih paket untuk membukanya.",
            "pg_view_plans": "Lihat paket",
            "pg_house_limit_title": "Batas kandang tercapai",
            "pg_house_limit": "Paket Anda saat ini mengizinkan %d kandang ayam. Pilih paket Premium untuk menambah lebih banyak.",
            "pg_house_limit_generic": "Kandang ayam baru tidak dapat ditambahkan. Batas paket Anda mungkin tercapai, atau peran Anda tidak mengizinkannya. Periksa paket Anda.",
            "pg_forbidden": "Tindakan ini tidak tersedia untuk paket atau peran Anda.",
            "pg_house_duplicate": "Kandang ayam dengan nomor %@ sudah ada. Masukkan nomor lain.",
            "pg_cancel_sub": "Batalkan atau kelola langganan",
            "pg_cancel_hint": "Membuka langganan Apple Anda. Agar tidak diperpanjang, batalkan paling lambat 24 jam sebelum tanggal perpanjangan.",
            "pg_trial": "Uji coba",
            "pg_personal_features": "1 pengguna \u{00B7} hingga 6 kandang ayam\nProduktivitas \u{00B7} analitik \u{00B7} laporan PDF \u{00B7} norma khusus \u{00B7} ekonomi \u{00B7} peringatan \u{00B7} cadangan cloud",
            "pg_farm_features": "Hingga 5 pengguna \u{00B7} hingga 15 kandang ayam\nSemua yang ada di Personal + tim \u{00B7} peran \u{00B7} undangan \u{00B7} log aktivitas \u{00B7} sinkronisasi multi-pengguna"
        ]
    ]
}

/// What the farm's current plan allows. The server hides its error texts, so the phone checks
/// the plan itself: `features` and `maxHouses` come from GET /api/v1/workspaces.
enum PlanGate {
    /// Fresh plan data. nil when it cannot be loaded (offline): then nothing is locked.
    static func load(_ store: FarmStore) async -> SWorkspace? {
        await SettingsApi.activeWorkspace(store.api, currentId: store.workspace?.id)
    }
}

/// Shows a screen only when the plan includes `feature`; otherwise a calm lock screen with a way to the plans.
struct PremiumGate<Content: View>: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    let feature: String
    let titleKey: String
    let content: Content

    init(feature: String, titleKey: String, @ViewBuilder content: () -> Content) {
        self.feature = feature
        self.titleKey = titleKey
        self.content = content()
    }

    @State private var checked = false
    @State private var locked = false
    @State private var showPlans = false

    var body: some View {
        Group {
            if !checked {
                ZStack {
                    AT.screenBg.ignoresSafeArea()
                    ProgressView()
                }
            } else if locked {
                lockScreen
            } else {
                content
            }
        }
        .task {
            let ws = await PlanGate.load(store)
            locked = ws?.lacksFeature(feature) ?? false
            checked = true
        }
    }

    private var lockScreen: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()
            VStack(spacing: 0) {
                STopBar(title: AL.t(titleKey), centered: true) { dismiss() }
                    .padding(.horizontal, 6)
                Spacer()
                VStack(spacing: 14) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 44))
                        .foregroundColor(SC.tealText)
                    Text(PG.t("pg_locked_title"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(SC.ink)
                    Text(PG.t("pg_locked_text"))
                        .font(.system(size: 15))
                        .foregroundColor(SC.sub)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { showPlans = true } label: {
                        Text(PG.t("pg_view_plans"))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SC.tealButton))
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 28)
                Spacer()
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPlans, onDismiss: {
            Task {
                let ws = await PlanGate.load(store)
                locked = ws?.lacksFeature(feature) ?? false
            }
        }) {
            SubscriptionView()
        }
    }
}
