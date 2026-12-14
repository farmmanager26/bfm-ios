import Foundation

/// Texts that exist only in the iOS app (patch 16): daily-log limits, house / flock / sale rules.
enum PX {
    private static let table: [String: [String: String]] = [
        "id": [
            "p22_offline": "Tidak ada internet. Catatan disimpan di ponsel dan akan dikirim otomatis.",
            "p22_offline_pending": "Tidak ada internet. Menunggu dikirim: %d.",
            "p22_syncing": "Mengirim perubahan: %d…",
            "p22_pending": "Belum terkirim: %d.",
            "p22_send_now": "Kirim",
            "p22_rejected": "Server tidak menerima %d perubahan. Periksa catatan Anda.",
            "p22_ok": "OK",
            "p21_shortage_title": "Stok tidak cukup",
            "p20_load_offline": "Tidak ada koneksi ke server. Periksa internet lalu buka layar ini lagi.",
            "p20_load_session": "Sesi Anda telah berakhir. Keluar lalu masuk kembali.",
            "p20_load_server": "Server sedang tidak tersedia. Coba lagi dalam semenit.",
            "p20_load_other": "Tidak dapat memuat catatan harian. Tutup layar lalu buka lagi.",
            "p16_next": "Lanjut",
            "p16_verify_title": "Periksa email Anda",
            "p16_verify_message": "Kami mengirim email verifikasi ke %@.\n\n1. Buka email tersebut.\n2. Ketuk tautan verifikasi di dalamnya.\n3. Kembali dan masuk.\n\nTidak menemukannya? Periksa folder Spam / Sampah. Tanpa verifikasi Anda tidak dapat masuk.",
            "p16_verify_open_mail": "Buka Email",
            "p16_verify_first": "Harap verifikasi email Anda terlebih dahulu: buka email yang kami kirim lalu ketuk tautannya (periksa juga Spam).",
            "p16_dl_before_placement": "Flok belum ada di kandang pada tanggal ini. Hanya iklim yang dapat dicatat.",
            "p16_dl_weight_limit": "Bobot %1$@ g di luar rentang yang diizinkan untuk umur ini (%2$@ g; norma %3$@ g). Periksa angkanya: gram, bukan kilogram.",
            "p16_dl_feed_limit": "Pakan hari ini (%1$@ %3$@) terlalu tinggi. Batas maksimal untuk flok ini adalah %2$@ %3$@ (150 % dari norma).",
            "p16_dl_water_limit": "Air hari ini (%1$@ %3$@) terlalu tinggi. Batas maksimal untuk flok ini adalah %2$@ %3$@ (150 % dari norma).",
            "p16_house_delete_confirm": "Yakin? Semua data kandang No. %@ akan dihapus!",
            "p16_house_delete_blocked_title": "Kandang tidak dapat dihapus",
            "p16_house_delete_blocked": "Kandang No. %@ memiliki flok aktif. Selesaikan atau hapus flok terlebih dahulu, lalu hapus kandang.",
            "p16_fr_finished_conflict": "Kandang %1$@ sudah memiliki flok aktif No. %2$ld. Flok yang sudah selesai tidak dapat diubah selama ada flok lain di kandang.",
            "p16_fr_date_future": "Tanggal kedatangan tidak boleh di masa depan.",
            "p16_fr_date_old": "Tanggal kedatangan lebih dari 120 hari lalu. Periksa tanggalnya.",
            "p16_fr_date_before_prev": "Flok baru harus ditempatkan setelah flok No. %1$ld (ditempatkan %2$@).",
            "p16_fr_date_after_logs": "Ada catatan harian sejak %@. Tanggal kedatangan tidak boleh lebih akhir dari catatan pertama.",
            "p16_fr_chicks_below_removed": "Flok sudah kehilangan atau menjual %ld ekor. Jumlah anak ayam tidak boleh lebih rendah.",
            "p16_fr_density": "Terlalu banyak anak ayam untuk kandang %1$@ m²: maksimal %2$ld ekor (40 per m²).",
            "p16_fr_weight_range": "Bobot anak ayam harus 20–120 g (anak ayam umur sehari beratnya sekitar 35–50 g).",
            "p16_sell_future": "Tanggal penjualan tidak boleh di masa depan.",
            "p16_sell_before_placement": "Tanggal penjualan sebelum flok ditempatkan (%@).",
            "p16_sell_weight_low": "Bobot rata-rata %1$@ g per ekor terlalu rendah untuk umur %2$ld hari (norma sekitar %3$@ g). Periksa total bobot dalam kg.",
            "p16_sell_weight_high": "Bobot rata-rata %1$@ g per ekor terlalu tinggi untuk umur %2$ld hari (norma sekitar %3$@ g). Periksa total bobot dalam kg.",
        ],
        "en": [
            "p22_offline": "No internet. Records are kept on the phone and will be sent automatically.",
            "p22_offline_pending": "No internet. Waiting to be sent: %d.",
            "p22_syncing": "Sending changes: %d…",
            "p22_pending": "Not sent yet: %d.",
            "p22_send_now": "Send",
            "p22_rejected": "The server did not accept %d change(s). Check your records.",
            "p22_ok": "OK",
            "p21_shortage_title": "Not enough in stock",
            "p20_load_offline": "No connection with the server. Check the internet and open the screen again.",
            "p20_load_session": "Your session has expired. Sign out and sign in again.",
            "p20_load_server": "The server is temporarily unavailable. Try again in a minute.",
            "p20_load_other": "Could not load the daily records. Close the screen and open it again.",
            "p16_next": "Next",
            "p16_verify_title": "Check your email",
            "p16_verify_message": "We sent a verification email to %@.\n\n1. Open the email.\n2. Tap the verification link in it.\n3. Come back and sign in.\n\nCan't find it? Check the Spam / Junk folder. Without verification you will not be able to sign in.",
            "p16_verify_open_mail": "Open Mail",
            "p16_verify_first": "Please verify your email first: open the email we sent you and tap the link (check Spam too).",
            "p16_dl_before_placement": "The flock was not in the house on this date. Only the climate can be recorded.",
            "p16_dl_weight_limit": "Weight %1$@ g is outside the allowed range for this age (%2$@ g; norm %3$@ g). Check the number: grams, not kilograms.",
            "p16_dl_feed_limit": "Feed for the day (%1$@ %3$@) is too high. The most allowed for this flock is %2$@ %3$@ (150 % of the norm).",
            "p16_dl_water_limit": "Water for the day (%1$@ %3$@) is too high. The most allowed for this flock is %2$@ %3$@ (150 % of the norm).",
            "p16_house_delete_confirm": "Are you sure? All data of house No. %@ will be deleted!",
            "p16_house_delete_blocked_title": "House cannot be deleted",
            "p16_house_delete_blocked": "House No. %@ has an active flock. Finish or delete the flock first, then delete the house.",
            "p16_fr_finished_conflict": "House %1$@ already has an active flock No. %2$ld. A finished flock cannot be changed while another flock is in the house.",
            "p16_fr_date_future": "Delivery date cannot be in the future.",
            "p16_fr_date_old": "Delivery date is more than 120 days ago. Check the date.",
            "p16_fr_date_before_prev": "The new flock must be placed after flock No. %1$ld (placed %2$@).",
            "p16_fr_date_after_logs": "There are daily records from %@. The delivery date cannot be later than the first record.",
            "p16_fr_chicks_below_removed": "The flock has already lost or sold %ld birds. The number of chicks cannot be lower.",
            "p16_fr_density": "Too many chicks for a house of %1$@ m²: at most %2$ld birds (40 per m²).",
            "p16_fr_weight_range": "Chick weight must be 20–120 g (a day-old chick weighs about 35–50 g).",
            "p16_sell_future": "Sale date cannot be in the future.",
            "p16_sell_before_placement": "The sale date is before the flock was placed (%@).",
            "p16_sell_weight_low": "Average weight %1$@ g per bird is too low for age %2$ld days (norm about %3$@ g). Check the total weight in kg.",
            "p16_sell_weight_high": "Average weight %1$@ g per bird is too high for age %2$ld days (norm about %3$@ g). Check the total weight in kg."
        ],
        "uk": [
            "p22_offline": "Немає інтернету. Записи зберігаються на телефоні й відправляться самі.",
            "p22_offline_pending": "Немає інтернету. Чекає відправки: %d.",
            "p22_syncing": "Відправляю зміни: %d…",
            "p22_pending": "Ще не відправлено: %d.",
            "p22_send_now": "Надіслати",
            "p22_rejected": "Сервер не прийняв змін: %d. Перевірте свої записи.",
            "p22_ok": "OK",
            "p21_shortage_title": "Недостатньо на складі",
            "p20_load_offline": "Немає зв'язку із сервером. Перевірте інтернет і відкрийте екран ще раз.",
            "p20_load_session": "Сесія завершилась. Вийдіть із облікового запису й увійдіть знову.",
            "p20_load_server": "Сервер тимчасово недоступний. Спробуйте ще раз за хвилину.",
            "p20_load_other": "Не вдалося завантажити щоденні записи. Закрийте екран і відкрийте його знову.",
            "p16_next": "Далі",
            "p16_verify_title": "Перевірте пошту",
            "p16_verify_message": "Ми надіслали лист для підтвердження на %@.\n\n1. Відкрийте лист.\n2. Натисніть у ньому посилання для підтвердження.\n3. Поверніться в застосунок і увійдіть.\n\nНе знайшли лист? Перевірте папку «Спам». Без підтвердження пошти увійти не вийде.",
            "p16_verify_open_mail": "Відкрити пошту",
            "p16_verify_first": "Спочатку підтвердіть пошту: відкрийте лист від нас і натисніть посилання (перевірте також «Спам»).",
            "p16_dl_before_placement": "На цю дату стада ще не було в пташнику. Можна записати лише клімат.",
            "p16_dl_weight_limit": "Вага %1$@ г поза допустимим діапазоном для цього віку (%2$@ г; норма %3$@ г). Перевірте число: у грамах, не в кілограмах.",
            "p16_dl_feed_limit": "Корм за добу (%1$@ %3$@) завеликий. Максимум для цього стада: %2$@ %3$@ (150 % від норми).",
            "p16_dl_water_limit": "Вода за добу (%1$@ %3$@) завелика. Максимум для цього стада: %2$@ %3$@ (150 % від норми).",
            "p16_house_delete_confirm": "Ви впевнені? Всі дані пташника № %@ будуть видалені!",
            "p16_house_delete_blocked_title": "Пташник не можна видалити",
            "p16_house_delete_blocked": "У пташнику № %@ є активне стадо. Спочатку завершіть або видаліть стадо, потім видаліть пташник.",
            "p16_fr_finished_conflict": "У пташнику %1$@ вже є активне стадо № %2$ld. Завершене стадо не можна змінювати, поки в пташнику інше стадо.",
            "p16_fr_date_future": "Дата завезення не може бути в майбутньому.",
            "p16_fr_date_old": "Дата завезення була понад 120 днів тому. Перевірте дату.",
            "p16_fr_date_before_prev": "Нове стадо має бути завезене після стада № %1$ld (завезене %2$@).",
            "p16_fr_date_after_logs": "Є щоденні записи з %@. Дата завезення не може бути пізніше за перший запис.",
            "p16_fr_chicks_below_removed": "Зі стада вже вибуло або продано %ld голів. Кількість курчат не може бути меншою.",
            "p16_fr_density": "Забагато курчат для пташника %1$@ м²: максимум %2$ld голів (40 на м²).",
            "p16_fr_weight_range": "Вага курчати має бути 20–120 г (добове курча важить близько 35–50 г).",
            "p16_sell_future": "Дата продажу не може бути в майбутньому.",
            "p16_sell_before_placement": "Дата продажу раніше за завезення стада (%@).",
            "p16_sell_weight_low": "Середня вага %1$@ г на голову замала для віку %2$ld дн. (норма близько %3$@ г). Перевірте загальну вагу в кг.",
            "p16_sell_weight_high": "Середня вага %1$@ г на голову завелика для віку %2$ld дн. (норма близько %3$@ г). Перевірте загальну вагу в кг."
        ],
        "da": [
            "p22_offline": "Ingen internet. Registreringer gemmes på telefonen og sendes automatisk.",
            "p22_offline_pending": "Ingen internet. Venter på at blive sendt: %d.",
            "p22_syncing": "Sender ændringer: %d…",
            "p22_pending": "Endnu ikke sendt: %d.",
            "p22_send_now": "Send",
            "p22_rejected": "Serveren afviste %d ændring(er). Tjek dine registreringer.",
            "p22_ok": "OK",
            "p21_shortage_title": "Ikke nok på lager",
            "p20_load_offline": "Ingen forbindelse til serveren. Tjek internettet, og åbn skærmen igen.",
            "p20_load_session": "Din session er udløbet. Log ud, og log ind igen.",
            "p20_load_server": "Serveren er midlertidigt utilgængelig. Prøv igen om et øjeblik.",
            "p20_load_other": "Dagsregistreringerne kunne ikke indlæses. Luk skærmen, og åbn den igen.",
            "p16_next": "Næste",
            "p16_verify_title": "Tjek din e-mail",
            "p16_verify_message": "Vi har sendt en bekræftelsesmail til %@.\n\n1. Åbn mailen.\n2. Tryk på bekræftelseslinket i den.\n3. Kom tilbage og log ind.\n\nKan du ikke finde den? Tjek mappen Spam / Uønsket post. Uden bekræftelse kan du ikke logge ind.",
            "p16_verify_open_mail": "Åbn Mail",
            "p16_verify_first": "Bekræft først din e-mail: åbn mailen vi sendte, og tryk på linket (tjek også Spam).",
            "p16_dl_before_placement": "Holdet var ikke i stalden på denne dato. Kun klima kan registreres.",
            "p16_dl_weight_limit": "Vægten %1$@ g er uden for det tilladte interval for denne alder (%2$@ g; norm %3$@ g). Kontroller tallet: gram, ikke kilo.",
            "p16_dl_feed_limit": "Foder for dagen (%1$@ %3$@) er for højt. Maksimum for dette hold er %2$@ %3$@ (150 % af normen).",
            "p16_dl_water_limit": "Vand for dagen (%1$@ %3$@) er for højt. Maksimum for dette hold er %2$@ %3$@ (150 % af normen).",
            "p16_house_delete_confirm": "Er du sikker? Alle data for stald nr. %@ bliver slettet!",
            "p16_house_delete_blocked_title": "Stalden kan ikke slettes",
            "p16_house_delete_blocked": "Stald nr. %@ har et aktivt hold. Afslut eller slet holdet først, og slet derefter stalden.",
            "p16_fr_finished_conflict": "Stald %1$@ har allerede et aktivt hold nr. %2$ld. Et afsluttet hold kan ikke ændres, mens et andet hold er i stalden.",
            "p16_fr_date_future": "Leveringsdatoen kan ikke ligge i fremtiden.",
            "p16_fr_date_old": "Leveringsdatoen ligger mere end 120 dage tilbage. Kontroller datoen.",
            "p16_fr_date_before_prev": "Det nye hold skal indsættes efter hold nr. %1$ld (indsat %2$@).",
            "p16_fr_date_after_logs": "Der er daglige registreringer fra %@. Leveringsdatoen kan ikke være senere end den første registrering.",
            "p16_fr_chicks_below_removed": "Holdet har allerede mistet eller solgt %ld dyr. Antallet af kyllinger kan ikke være lavere.",
            "p16_fr_density": "For mange kyllinger til en stald på %1$@ m²: højst %2$ld dyr (40 pr. m²).",
            "p16_fr_weight_range": "Kyllingens vægt skal være 20–120 g (en daggammel kylling vejer ca. 35–50 g).",
            "p16_sell_future": "Salgsdatoen kan ikke ligge i fremtiden.",
            "p16_sell_before_placement": "Salgsdatoen ligger før holdet blev indsat (%@).",
            "p16_sell_weight_low": "Gennemsnitsvægten %1$@ g pr. dyr er for lav for alderen %2$ld dage (norm ca. %3$@ g). Kontroller samlet vægt i kg.",
            "p16_sell_weight_high": "Gennemsnitsvægten %1$@ g pr. dyr er for høj for alderen %2$ld dage (norm ca. %3$@ g). Kontroller samlet vægt i kg."
        ],
        "pl": [
            "p22_offline": "Brak internetu. Wpisy są zapisane w telefonie i zostaną wysłane automatycznie.",
            "p22_offline_pending": "Brak internetu. Czeka na wysłanie: %d.",
            "p22_syncing": "Wysyłam zmiany: %d…",
            "p22_pending": "Jeszcze nie wysłano: %d.",
            "p22_send_now": "Wyślij",
            "p22_rejected": "Serwer nie przyjął zmian: %d. Sprawdź swoje wpisy.",
            "p22_ok": "OK",
            "p21_shortage_title": "Za mało w magazynie",
            "p20_load_offline": "Brak połączenia z serwerem. Sprawdź internet i otwórz ekran ponownie.",
            "p20_load_session": "Sesja wygasła. Wyloguj się i zaloguj ponownie.",
            "p20_load_server": "Serwer jest chwilowo niedostępny. Spróbuj ponownie za minutę.",
            "p20_load_other": "Nie udało się wczytać zapisów dziennych. Zamknij ekran i otwórz go ponownie.",
            "p16_next": "Dalej",
            "p16_verify_title": "Sprawdź pocztę",
            "p16_verify_message": "Wysłaliśmy e-mail weryfikacyjny na adres %@.\n\n1. Otwórz wiadomość.\n2. Kliknij w niej link weryfikacyjny.\n3. Wróć do aplikacji i zaloguj się.\n\nNie widzisz wiadomości? Sprawdź folder Spam. Bez weryfikacji nie można się zalogować.",
            "p16_verify_open_mail": "Otwórz pocztę",
            "p16_verify_first": "Najpierw zweryfikuj e-mail: otwórz wiadomość od nas i kliknij link (sprawdź też Spam).",
            "p16_dl_before_placement": "W tym dniu stada nie było jeszcze w kurniku. Można zapisać tylko klimat.",
            "p16_dl_weight_limit": "Waga %1$@ g jest poza dozwolonym zakresem dla tego wieku (%2$@ g; norma %3$@ g). Sprawdź liczbę: gramy, nie kilogramy.",
            "p16_dl_feed_limit": "Pasza na dobę (%1$@ %3$@) jest za duża. Maksimum dla tego stada to %2$@ %3$@ (150 % normy).",
            "p16_dl_water_limit": "Woda na dobę (%1$@ %3$@) jest za duża. Maksimum dla tego stada to %2$@ %3$@ (150 % normy).",
            "p16_house_delete_confirm": "Na pewno? Wszystkie dane kurnika nr %@ zostaną usunięte!",
            "p16_house_delete_blocked_title": "Nie można usunąć kurnika",
            "p16_house_delete_blocked": "W kurniku nr %@ jest aktywne stado. Najpierw zakończ lub usuń stado, potem usuń kurnik.",
            "p16_fr_finished_conflict": "W kurniku %1$@ jest już aktywne stado nr %2$ld. Zakończonego stada nie można zmieniać, gdy w kurniku stoi inne stado.",
            "p16_fr_date_future": "Data dostawy nie może być w przyszłości.",
            "p16_fr_date_old": "Data dostawy była ponad 120 dni temu. Sprawdź datę.",
            "p16_fr_date_before_prev": "Nowe stado musi być wstawione po stadzie nr %1$ld (wstawione %2$@).",
            "p16_fr_date_after_logs": "Istnieją dzienne wpisy od %@. Data dostawy nie może być późniejsza niż pierwszy wpis.",
            "p16_fr_chicks_below_removed": "Ze stada ubyło lub sprzedano już %ld sztuk. Liczba piskląt nie może być mniejsza.",
            "p16_fr_density": "Za dużo piskląt jak na kurnik %1$@ m²: maksymalnie %2$ld sztuk (40 na m²).",
            "p16_fr_weight_range": "Waga pisklęcia musi wynosić 20–120 g (jednodniowe pisklę waży ok. 35–50 g).",
            "p16_sell_future": "Data sprzedaży nie może być w przyszłości.",
            "p16_sell_before_placement": "Data sprzedaży jest wcześniejsza niż wstawienie stada (%@).",
            "p16_sell_weight_low": "Średnia waga %1$@ g na sztukę jest za niska dla wieku %2$ld dni (norma ok. %3$@ g). Sprawdź łączną wagę w kg.",
            "p16_sell_weight_high": "Średnia waga %1$@ g na sztukę jest za wysoka dla wieku %2$ld dni (norma ok. %3$@ g). Sprawdź łączną wagę w kg."
        ],
        "es": [
            "p22_offline": "Sin internet. Los registros se guardan en el teléfono y se enviarán solos.",
            "p22_offline_pending": "Sin internet. Pendientes de enviar: %d.",
            "p22_syncing": "Enviando cambios: %d…",
            "p22_pending": "Aún sin enviar: %d.",
            "p22_send_now": "Enviar",
            "p22_rejected": "El servidor no aceptó %d cambio(s). Revisa tus registros.",
            "p22_ok": "OK",
            "p21_shortage_title": "No hay suficiente en el almacén",
            "p20_load_offline": "Sin conexión con el servidor. Comprueba internet y abre la pantalla de nuevo.",
            "p20_load_session": "La sesión ha caducado. Cierra sesión e inicia sesión de nuevo.",
            "p20_load_server": "El servidor no está disponible temporalmente. Inténtalo de nuevo en un minuto.",
            "p20_load_other": "No se pudieron cargar los registros diarios. Cierra la pantalla y ábrela de nuevo.",
            "p16_next": "Siguiente",
            "p16_verify_title": "Revise su correo",
            "p16_verify_message": "Hemos enviado un correo de verificación a %@.\n\n1. Abra el correo.\n2. Pulse el enlace de verificación.\n3. Vuelva a la aplicación e inicie sesión.\n\n¿No lo encuentra? Revise la carpeta de Spam / Correo no deseado. Sin verificación no podrá iniciar sesión.",
            "p16_verify_open_mail": "Abrir Correo",
            "p16_verify_first": "Primero verifique su correo: abra el mensaje que le enviamos y pulse el enlace (revise también Spam).",
            "p16_dl_before_placement": "En esta fecha la manada aún no estaba en la nave. Solo se puede registrar el clima.",
            "p16_dl_weight_limit": "El peso %1$@ g está fuera del rango permitido para esta edad (%2$@ g; norma %3$@ g). Compruebe el número: gramos, no kilogramos.",
            "p16_dl_feed_limit": "El pienso del día (%1$@ %3$@) es demasiado alto. El máximo para esta manada es %2$@ %3$@ (150 % de la norma).",
            "p16_dl_water_limit": "El agua del día (%1$@ %3$@) es demasiado alta. El máximo para esta manada es %2$@ %3$@ (150 % de la norma).",
            "p16_house_delete_confirm": "¿Está seguro? ¡Se eliminarán todos los datos de la nave n.º %@!",
            "p16_house_delete_blocked_title": "No se puede eliminar la nave",
            "p16_house_delete_blocked": "La nave n.º %@ tiene una manada activa. Primero termine o elimine la manada y después elimine la nave.",
            "p16_fr_finished_conflict": "La nave %1$@ ya tiene una manada activa n.º %2$ld. No se puede modificar una manada terminada mientras haya otra en la nave.",
            "p16_fr_date_future": "La fecha de entrega no puede estar en el futuro.",
            "p16_fr_date_old": "La fecha de entrega fue hace más de 120 días. Compruebe la fecha.",
            "p16_fr_date_before_prev": "La nueva manada debe entrar después de la manada n.º %1$ld (entró el %2$@).",
            "p16_fr_date_after_logs": "Hay registros diarios desde %@. La fecha de entrega no puede ser posterior al primer registro.",
            "p16_fr_chicks_below_removed": "La manada ya ha perdido o vendido %ld aves. El número de pollitos no puede ser menor.",
            "p16_fr_density": "Demasiados pollitos para una nave de %1$@ m²: máximo %2$ld aves (40 por m²).",
            "p16_fr_weight_range": "El peso del pollito debe ser de 20–120 g (un pollito de un día pesa unos 35–50 g).",
            "p16_sell_future": "La fecha de venta no puede estar en el futuro.",
            "p16_sell_before_placement": "La fecha de venta es anterior a la entrada de la manada (%@).",
            "p16_sell_weight_low": "El peso medio %1$@ g por ave es demasiado bajo para la edad de %2$ld días (norma aprox. %3$@ g). Compruebe el peso total en kg.",
            "p16_sell_weight_high": "El peso medio %1$@ g por ave es demasiado alto para la edad de %2$ld días (norma aprox. %3$@ g). Compruebe el peso total en kg."
        ]
    ]

    /// A readable reason for a failed load (instead of the raw endpoint name).
    static func loadFailure(_ error: Error?) -> String {
        if let api = error as? ApiError {
            if api.status == 401 { return t("p20_load_session") }
            if api.status == 403 { return PG.t("pg_forbidden") }
            if api.status >= 500 || api.status == 0 { return t("p20_load_server") }
        }
        if error is URLError { return t("p20_load_offline") }
        return t("p20_load_other")
    }

    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}

// MARK: - Houses

/// A flock whose house no longer exists (data left over from an older delete) must not show up anywhere.
func houseExists(_ houseNumber: String, in houses: [House]) -> Bool {
    houses.contains { !$0.deleted && sameHouse($0.houseNumber, houseNumber) }
}

// MARK: - Sale rules (the Android app only blocks an average above 8 kg)

enum SellRules {
    /// Typical broiler live weight by age (g); used when the farm has no norm profile for the cross.
    private static let fallback: [(day: Int, grams: Double)] = [
        (0, 42), (7, 180), (14, 450), (21, 900), (28, 1500), (35, 2200), (42, 2900), (49, 3600), (56, 4200), (70, 5200)
    ]

    private static func fallbackWeight(_ day: Int) -> Double {
        let d = Double(max(0, day))
        guard let last = fallback.last else { return 0 }
        if d >= Double(last.day) { return last.grams }
        for i in 1..<fallback.count where d <= Double(fallback[i].day) {
            let a = fallback[i - 1], b = fallback[i]
            let t = (d - Double(a.day)) / Double(b.day - a.day)
            return a.grams + (b.grams - a.grams) * t
        }
        return last.grams
    }

    static func normWeight(bundle: SellBundle, flock: Flock, day: Int) -> (grams: Double, fromFarm: Bool) {
        let profile = NormEngine.effectiveProfile(bundle.profiles, cross: flock.cross)
        if let n = NormEngine.interpolate(profile, metric: "weight", day: day) {
            var target = n.targetValue
            if target == nil, let lo = n.warningMin, let hi = n.warningMax { target = (lo + hi) / 2 }
            if let target, target > 0 { return (target, true) }
        }
        return (fallbackWeight(day), false)
    }

    /// Returns the message of the first broken rule, nil when the sale looks possible.
    static func check(bundle: SellBundle, flock: Flock, saleDate: Date, sold: Int, totalKg: Double) -> String? {
        let today = Days.start(Date())
        let day = Days.start(saleDate)
        if day > today { return PX.t("p16_sell_future") }

        guard let start = Days.parseDelivery(flock.deliveryDate) else { return nil }
        if day < Days.start(start) { return PX.f("p16_sell_before_placement", Days.shortDayYear(start)) }

        guard sold > 0, totalKg > 0 else { return nil }
        let age = Days.between(start, day)
        let norm = normWeight(bundle: bundle, flock: flock, day: age)
        let average = totalKg * 1000 / Double(sold)
        let low = norm.fromFarm ? 0.6 : 0.5
        let high = norm.fromFarm ? 1.5 : 1.6
        let shown = DLNum.fmt(average.rounded())
        let normShown = DLNum.fmt(norm.grams.rounded())
        if average < norm.grams * low { return PX.f("p16_sell_weight_low", shown, age, normShown) }
        if average > norm.grams * high { return PX.f("p16_sell_weight_high", shown, age, normShown) }
        return nil
    }
}
