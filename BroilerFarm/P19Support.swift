import Foundation

/// Strings of patch 19 (menu customization).
enum PZ {
    private static let table: [String: [String: String]] = [
        "id": [
            "p19_menu_customize": "Sesuaikan menu",
            "p19_menu_customize_title": "Sesuaikan menu",
            "p19_menu_customize_hint": "Matikan ubin untuk menyembunyikannya. Seret pegangan untuk mengubah urutan. Ubin menyesuaikan ukuran agar memenuhi layar.",
            "p19_menu_reset": "Atur ulang ke bawaan",
            "p19_done": "Selesai",
            "p19_menu_all_hidden": "Semua ubin disembunyikan. Ketuk “Sesuaikan menu” untuk memunculkannya kembali.",
        ],
        "en": [
            "p19_menu_customize": "Customize menu",
            "p19_menu_customize_title": "Customize menu",
            "p19_menu_customize_hint": "Switch a tile off to hide it. Drag the handle to change the order. The tiles resize to fill the screen.",
            "p19_menu_reset": "Reset to default",
            "p19_done": "Done",
            "p19_menu_all_hidden": "All tiles are hidden. Tap “Customize menu” to bring them back."
        ],
        "uk": [
            "p19_menu_customize": "Налаштувати меню",
            "p19_menu_customize_title": "Налаштування меню",
            "p19_menu_customize_hint": "Вимкніть плитку, щоб сховати її. Потягніть за ручку, щоб змінити порядок. Розмір плиток підлаштовується під екран.",
            "p19_menu_reset": "Скинути до стандартного",
            "p19_done": "Готово",
            "p19_menu_all_hidden": "Усі плитки сховано. Натисніть «Налаштувати меню», щоб повернути їх."
        ],
        "da": [
            "p19_menu_customize": "Tilpas menu",
            "p19_menu_customize_title": "Tilpas menu",
            "p19_menu_customize_hint": "Slå en flise fra for at skjule den. Træk i håndtaget for at ændre rækkefølgen. Fliserne tilpasser størrelsen til skærmen.",
            "p19_menu_reset": "Nulstil til standard",
            "p19_done": "Færdig",
            "p19_menu_all_hidden": "Alle fliser er skjult. Tryk på “Tilpas menu” for at få dem tilbage."
        ],
        "pl": [
            "p19_menu_customize": "Dostosuj menu",
            "p19_menu_customize_title": "Dostosuj menu",
            "p19_menu_customize_hint": "Wyłącz kafelek, aby go ukryć. Przeciągnij uchwyt, aby zmienić kolejność. Rozmiar kafelków dopasowuje się do ekranu.",
            "p19_menu_reset": "Przywróć domyślne",
            "p19_done": "Gotowe",
            "p19_menu_all_hidden": "Wszystkie kafelki są ukryte. Dotknij „Dostosuj menu”, aby je przywrócić."
        ],
        "es": [
            "p19_menu_customize": "Personalizar menú",
            "p19_menu_customize_title": "Personalizar menú",
            "p19_menu_customize_hint": "Desactive un icono para ocultarlo. Arrastre el asa para cambiar el orden. Los iconos se ajustan al tamaño de la pantalla.",
            "p19_menu_reset": "Restablecer",
            "p19_done": "Hecho",
            "p19_menu_all_hidden": "Todos los iconos están ocultos. Pulse «Personalizar menú» para recuperarlos."
        ]
    ]

    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}
