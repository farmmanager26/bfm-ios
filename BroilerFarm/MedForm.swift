import SwiftUI

/// Shared look of the Android "Med*" forms (house / flock registration):
/// MedFieldStyle (48dp, radius 12), MedLabelStyle, bg_med_summary, MedSaveButton, top bar.
enum MC {
    static let teal = Color(hex: 0x1FA99A)
    static let sub = Color(hex: 0x6B7280)
    static let text = Color(hex: 0x1F2937)
    static let stroke = Color(hex: 0xD1D5DB)
    static let save = Color(hex: 0x0E7C6E)
    static let addFill = Color(hex: 0xE3F6F3)
    static let addStroke = Color(hex: 0xBFE8E2)
    static let summaryFill = Color(hex: 0xFEF3C7)
    static let summaryStroke = Color(hex: 0xF6D77A)
    static let summaryTitle = Color(hex: 0x92400E)
}

struct MedTopBar: View {
    let title: String
    let onBack: () -> Void
    let onHelp: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
            }
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(MC.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            Button(action: onHelp) {
                AIcon(name: "ic_question", size: 38).frame(width: 48, height: 48)
            }
        }
        .padding(.horizontal, 6)
    }
}

struct MedSectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.9)
            .foregroundColor(MC.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Label + 48dp text field + red error line.
struct MedField: View {
    let label: String
    var placeholder: String = ""
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var error: String? = nil
    var disabled = false

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(MC.sub)
                .lineLimit(1)
                .padding(.bottom, 4)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .focused($focused)
                .font(.system(size: 15))
                .foregroundColor(MC.text)
                .autocorrectionDisabled()
                .disabled(disabled)
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(error != nil ? AT.error : (focused ? MC.teal : MC.stroke),
                                lineWidth: (error != nil || focused) ? 2 : 1)
                )
            if let error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(AT.error)
                    .padding(.top, 3)
            }
        }
    }
}

/// Label + read-only field that opens a menu (Android: AutoCompleteTextView with chevron).
struct MedDropdown<MenuContent: View>: View {
    let label: String
    let value: String
    var placeholder: String = ""
    var icon: String = "ic_chevron_down"
    var error: String? = nil
    @ViewBuilder var content: () -> MenuContent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(MC.sub)
                .lineLimit(1)
                .padding(.bottom, 4)
            Menu {
                content()
            } label: {
                dropdownLabel
            }
            if let error {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(AT.error)
                    .padding(.top, 3)
            }
        }
    }

    private var dropdownLabel: some View {
        HStack {
            Text(value.isEmpty ? placeholder : value)
                .font(.system(size: 15))
                .foregroundColor(value.isEmpty ? Color(hex: 0x9AA5A1) : MC.text)
                .lineLimit(1)
            Spacer(minLength: 4)
            AIcon(name: icon, size: 18)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(error != nil ? AT.error : MC.stroke, lineWidth: error != nil ? 2 : 1)
        )
    }
}

/// Yellow summary card (bg_med_summary).
struct MedSummaryCard: View {
    let title: String
    let line1: String
    let line2: String
    let ok: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundColor(MC.summaryTitle)
            Text(line1).font(.system(size: 13)).foregroundColor(MC.text).padding(.top, 4)
            Text(line2).font(.system(size: 13)).foregroundColor(MC.text)
            Text(ok).font(.system(size: 12, weight: .bold)).foregroundColor(AT.green).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MC.summaryFill))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.summaryStroke, lineWidth: 1))
        .padding(.top, 16)
    }
}

/// Bottom bar: optional amber reason, big save button, teal link (MedSaveButton, 54dp, radius 14).
struct MedBottomBar<LinkContent: View>: View {
    var reason: String? = nil
    let title: String
    var busy = false
    let action: () -> Void
    @ViewBuilder var link: () -> LinkContent

    var body: some View {
        VStack(spacing: 0) {
            if let reason {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundColor(AT.amber)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
            }
            Button(action: action) {
                ZStack {
                    if busy { ProgressView().tint(.white) }
                    else { Text(title).font(.system(size: 16, weight: .bold)).foregroundColor(.white) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.save))
            }
            .disabled(busy)
            link()
                .frame(height: 44)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(AT.screenBg)
    }
}

/// Teal text link used under the save button.
struct MedLinkLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(AT.tealText)
            .frame(maxWidth: .infinity)
    }
}
