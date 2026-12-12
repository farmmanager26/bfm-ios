import Foundation

/// Strings of patch 18 (planning from the vaccination / treatment screens, medicine picked from the storage).
enum PY {
    private static let table: [String: [String: String]] = [
        "id": [
            "p18_plan_vaccination": "Rencanakan vaksinasi",
            "p18_plan_treatment": "Rencanakan pengobatan",
            "p18_choose_product": "Pilih dari gudang",
            "p18_no_stock_vaccine": "Tidak ada vaksin di gudang kandang ini. Daftarkan vaksin di Gudang terlebih dahulu.",
            "p18_no_stock_medicine": "Tidak ada obat di gudang kandang ini. Daftarkan obat di Gudang terlebih dahulu.",
            "p18_dose_from_stock": "Dosis dari gudang: %@",
            "p18_pick_from_list": "Pilih obat dari daftar gudang.",
        ],
        "en": [
            "p18_plan_vaccination": "Plan vaccination",
            "p18_plan_treatment": "Plan treatment",
            "p18_choose_product": "Choose from storage",
            "p18_no_stock_vaccine": "There are no vaccines in the storage of this house. Register the vaccine in the Storage first.",
            "p18_no_stock_medicine": "There are no medicines in the storage of this house. Register the medicine in the Storage first.",
            "p18_dose_from_stock": "Dose from storage: %@",
            "p18_pick_from_list": "Choose the medicine from the storage list."
        ],
        "uk": [
            "p18_plan_vaccination": "Запланувати вакцинацію",
            "p18_plan_treatment": "Запланувати лікування",
            "p18_choose_product": "Оберіть зі складу",
            "p18_no_stock_vaccine": "На складі цього пташника немає вакцин. Спочатку зареєструйте вакцину на складі.",
            "p18_no_stock_medicine": "На складі цього пташника немає препаратів. Спочатку зареєструйте препарат на складі.",
            "p18_dose_from_stock": "Дозування зі складу: %@",
            "p18_pick_from_list": "Оберіть препарат зі списку складу."
        ],
        "da": [
            "p18_plan_vaccination": "Planlæg vaccination",
            "p18_plan_treatment": "Planlæg behandling",
            "p18_choose_product": "Vælg fra lageret",
            "p18_no_stock_vaccine": "Der er ingen vacciner på lageret for denne stald. Registrer vaccinen på lageret først.",
            "p18_no_stock_medicine": "Der er ingen medicin på lageret for denne stald. Registrer medicinen på lageret først.",
            "p18_dose_from_stock": "Dosering fra lageret: %@",
            "p18_pick_from_list": "Vælg medicinen fra lagerlisten."
        ],
        "pl": [
            "p18_plan_vaccination": "Zaplanuj szczepienie",
            "p18_plan_treatment": "Zaplanuj leczenie",
            "p18_choose_product": "Wybierz z magazynu",
            "p18_no_stock_vaccine": "W magazynie tego kurnika nie ma szczepionek. Najpierw zarejestruj szczepionkę w magazynie.",
            "p18_no_stock_medicine": "W magazynie tego kurnika nie ma leków. Najpierw zarejestruj lek w magazynie.",
            "p18_dose_from_stock": "Dawkowanie z magazynu: %@",
            "p18_pick_from_list": "Wybierz lek z listy magazynu."
        ],
        "es": [
            "p18_plan_vaccination": "Planificar vacunación",
            "p18_plan_treatment": "Planificar tratamiento",
            "p18_choose_product": "Elegir del almacén",
            "p18_no_stock_vaccine": "No hay vacunas en el almacén de esta nave. Registre primero la vacuna en el almacén.",
            "p18_no_stock_medicine": "No hay medicamentos en el almacén de esta nave. Registre primero el medicamento en el almacén.",
            "p18_dose_from_stock": "Dosificación del almacén: %@",
            "p18_pick_from_list": "Elija el medicamento de la lista del almacén."
        ]
    ]

    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}
