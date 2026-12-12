import SwiftUI

/// Small building blocks shared by the storage screens (Android: Med* field styles, bg_med_card, bg_med_toggle).

enum StX {
    /// Messages that exist only in Ukrainian on Android; here in all three languages.
    private static let table: [String: [String: String]] = [
        "id": [
            "silo_max": "Tidak dapat menyimpan %@ kg. Maksimum untuk silo No.%@: %@ kg",
            "silo_free": "Ruang di silo No.%@ tidak cukup. Tersedia: %@ kg, kosong: %@ kg",
            "edit_qty_title": "Ubah jumlah",
            "period_title": "Periode",
            "period_from": "Dari",
            "period_to": "Sampai",
            "any_period": "Semua periode",
        ],
        "en": [
            "silo_max": "Cannot save %@ kg. Maximum for silo No.%@: %@ kg",
            "silo_free": "Not enough space in silo No.%@. In stock: %@ kg, free: %@ kg",
            "edit_qty_title": "Edit quantity",
            "period_title": "Period",
            "period_from": "From",
            "period_to": "To",
            "any_period": "Any period"
        ],
        "uk": [
            "silo_max": "Не можна зберегти %@ кг. Максимум для силосу №%@: %@ кг",
            "silo_free": "Недостатньо місця в силосі №%@. Залишок: %@ кг, вільно: %@ кг",
            "edit_qty_title": "Редагувати кількість",
            "period_title": "Період",
            "period_from": "Від",
            "period_to": "До",
            "any_period": "Увесь період"
        ],
        "da": [
            "silo_max": "Kan ikke gemme %@ kg. Maks. for silo nr.%@: %@ kg",
            "silo_free": "Ikke nok plads i silo nr.%@. Beholdning: %@ kg, ledig: %@ kg",
            "edit_qty_title": "Rediger mængde",
            "period_title": "Periode",
            "period_from": "Fra",
            "period_to": "Til",
            "any_period": "Hele perioden"
        ],
        "pl": [
            "silo_max": "Nie mo\u{017C}na zapisa\u{0107} %@ kg. Maksimum dla silosu nr %@: %@ kg",
            "silo_free": "Za ma\u{0142}o miejsca w silosie nr %@. Stan: %@ kg, wolne: %@ kg",
            "edit_qty_title": "Edytuj ilo\u{015B}\u{0107}",
            "period_title": "Okres",
            "period_from": "Od",
            "period_to": "Do",
            "any_period": "Ca\u{0142}y okres"
        ],
        "es": [
            "silo_max": "No se pueden guardar %@ kg. M\u{00E1}ximo del silo n.\u{00BA}%@: %@ kg",
            "silo_free": "No hay espacio suficiente en el silo n.\u{00BA}%@. Existencias: %@ kg, libre: %@ kg",
            "edit_qty_title": "Editar cantidad",
            "period_title": "Per\u{00ED}odo",
            "period_from": "Desde",
            "period_to": "Hasta",
            "any_period": "Todo el per\u{00ED}odo"
        ]
    ]

    static func t(_ key: String) -> String {
        table[AL.code]?[key] ?? table["en"]?[key] ?? key
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}

// MARK: - Fields

struct StLabeled<Content: View>: View {
    let label: String
    var error: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundColor(MC.sub)
                    .lineLimit(1)
                    .padding(.bottom, 4)
            }
            content()
            if let error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(AT.error)
                    .padding(.top, 3)
            }
        }
    }
}

struct StTextBox: View {
    var placeholder: String = ""
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var error = false

    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .focused($focused)
            .font(.system(size: 15))
            .foregroundColor(MC.text)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(error ? AT.error : (focused ? MC.teal : MC.stroke),
                            lineWidth: (error || focused) ? 2 : 1)
            )
    }
}

/// The closed state of a dropdown: text + chevron (use as the label of a Menu).
struct StFieldBox: View {
    let value: String
    var placeholder: String = ""
    var icon: String = "ic_chevron_down"
    var error = false

    var body: some View {
        HStack {
            Text(value.isEmpty ? placeholder : value)
                .font(.system(size: 15))
                .foregroundColor(value.isEmpty ? Color(hex: 0x9AA5A1) : MC.text)
                .lineLimit(1)
            Spacer(minLength: 4)
            AIcon(name: icon, size: icon == "ic_calendar" ? 20 : 18)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(error ? AT.error : MC.stroke, lineWidth: error ? 2 : 1)
        )
    }
}

/// Plain dropdown: a Menu with the given options.
struct StPicker: View {
    var placeholder: String = ""
    let value: String
    let options: [String]
    var error = false
    let onPick: (String) -> Void

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { item in
                Button(item) { onPick(item) }
            }
        } label: {
            StFieldBox(value: value, placeholder: placeholder, error: error)
        }
    }
}

/// Date field with a calendar sheet (Android: DatePickerDialog).
struct StDateField: View {
    var label: String = ""
    @Binding var date: Date
    var pattern = "dd.MM.yy"
    var maxDate: Date? = nil

    @State private var showSheet = false

    var body: some View {
        StLabeled(label: label) {
            Button { showSheet = true } label: {
                StFieldBox(value: DLDay.format(date, pattern), icon: "ic_calendar")
            }
        }
        .sheet(isPresented: $showSheet) {
            VStack {
                let pick = Binding<Date>(
                    get: { date },
                    set: { value in
                        date = value
                        showSheet = false
                    }
                )
                if let maxDate {
                    DatePicker("", selection: pick, in: ...maxDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(MC.teal)
                        .padding()
                } else {
                    DatePicker("", selection: pick, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(MC.teal)
                        .padding()
                }
                Spacer(minLength: 0)
            }
            .presentationDetents([.medium])
        }
    }
}

/// "+" button next to a dropdown (Android: btnAdd*, bg_med_add).
struct StAddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AIcon(name: "ic_add", size: 24)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.addFill))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.addStroke, lineWidth: 1))
        }
    }
}

// MARK: - Buttons / cards

/// White card button with the storage icon (Android: btnViewFeed / btnViewPharmacy).
struct StCardLink: View {
    let title: String
    var icon = "ic_storage_btn"

    var body: some View {
        HStack(spacing: 10) {
            AIcon(name: icon, size: 24)
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(MC.text)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xE5EBEA), lineWidth: 1))
    }
}

struct StSaveButton: View {
    let title: String
    var enabled = true
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if busy { ProgressView().tint(.white) }
                else { Text(title).font(.system(size: 16, weight: .bold)).foregroundColor(.white) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.save))
        }
        .disabled(!enabled || busy)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// Two-state pill (Android: MaterialButtonToggleGroup + bg_med_toggle).
struct StToggle: View {
    let left: String
    let right: String
    @Binding var isLeft: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(left, selected: isLeft) { isLeft = true }
            segment(right, selected: !isLeft) { isLeft = false }
        }
        .padding(3)
        .frame(height: 46)
        .background(Capsule().fill(Color(hex: 0xE5E7EB)))
    }

    private func segment(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(selected ? .white : MC.sub)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(selected ? MC.teal : Color.clear))
        }
    }
}

extension View {
    /// Keyboard "OK" button used on every form.
    func keyboardOKToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(AL.t("ok")) {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}
