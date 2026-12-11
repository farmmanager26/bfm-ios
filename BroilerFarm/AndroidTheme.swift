import SwiftUI

/// Design tokens copied from the Android app (colors.xml, drawables, layouts).
enum AT {
    static let screenBg = Color(hex: 0xF8F9FA)
    static let pinBg = Color(hex: 0xF5F7FA)
    static let teal = Color(hex: 0x2EC4B6)
    static let tealButton = Color(hex: 0x00A79D)
    static let tealText = Color(hex: 0x0E7C6E)
    static let tealDeep = Color(hex: 0x0B5F55)
    static let iconBg = Color(hex: 0xE3F6F3)
    static let text = Color(hex: 0x1F2937)
    static let subText = Color(hex: 0x6B7A77)
    static let label = Color(hex: 0x5B6B67)
    static let inputStroke = Color(hex: 0xC5D3CF)
    static let tileStroke = Color(hex: 0xE5EBEA)
    static let divider = Color(hex: 0xDDE6E3)
    static let grey = Color(hex: 0x666666)
    static let hint = Color(hex: 0x6B7280)
    static let green = Color(hex: 0x2E7D32)
    static let amber = Color(hex: 0xB45309)
    static let red = Color(hex: 0xC62828)
    static let badge = Color(hex: 0xE5484D)
    static let pinInk = Color(hex: 0x17303A)
    static let pinSub = Color(hex: 0x6A7B81)
    static let pinLink = Color(hex: 0x137B72)
    static let error = Color(hex: 0xD32F2F)
}

/// Vector icon converted from an Android drawable (Assets.xcassets).
struct AIcon: View {
    let name: String
    var size: CGFloat = 24
    /// Like Android's `tint`: paints the whole icon in one colour.
    var tint: Color? = nil

    var body: some View {
        if name == "ic_back" {
            BackArrowIcon(size: size, tint: tint)
        } else if let tint {
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundColor(tint)
                .frame(width: size, height: size)
        } else {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        }
    }
}

/// Filled teal button (Android: MaterialButton 56dp, radius 16, #00A79D).
struct AFilledButton: View {
    let title: String
    var busy = false
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if busy {
                    ProgressView().tint(.white)
                } else {
                    Text(title).font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AT.tealButton))
            .opacity(enabled ? 1 : 0.5)
        }
        .disabled(!enabled || busy)
    }
}

/// Outlined teal button (Android: OutlinedButton, stroke #00A79D, text #0E7C6E).
struct AOutlinedButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(AT.tealText)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AT.tealButton, lineWidth: 1))
        }
    }
}

/// Labelled text field (Android: label 12sp bold + bg_input_new, 52dp, radius 14).
struct AField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var secure = false
    var icon: String? = nil
    var keyboard: UIKeyboardType = .default
    var errorText: String? = nil

    @State private var reveal = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(AT.label)
                .padding(.leading, 4)

            HStack(spacing: 8) {
                Group {
                    if secure && !reveal {
                        SecureField(placeholder, text: $text)
                    } else {
                        TextField(placeholder, text: $text)
                            .keyboardType(keyboard)
                    }
                }
                .focused($focused)
                .font(.system(size: 16))
                .foregroundColor(AT.text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                if secure {
                    Button { reveal.toggle() } label: {
                        AIcon(name: reveal ? "eye_open" : "eye_closed", size: 24, tint: AT.subText)
                    }
                } else if let icon {
                    AIcon(name: icon, size: 22)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(errorText != nil ? AT.error : (focused ? AT.tealButton : AT.inputStroke),
                            lineWidth: (focused || errorText != nil) ? 2 : 1)
            )

            if let errorText {
                Text(errorText)
                    .font(.system(size: 12))
                    .foregroundColor(AT.error)
                    .padding(.leading, 4)
            }
        }
    }
}

// MARK: - Toast (Android: Toast)

private struct ToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message {
                Text(message)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                    .transition(.opacity)
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        withAnimation { self.message = nil }
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: message)
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

// MARK: - PIN pad (Android: PinPadView)

/// 4 dots on top and a round number pad below. The 4th digit calls `onComplete`.
struct PinPad: View {
    @Binding var digits: String
    /// Increase to show the red "wrong PIN" state: shake, then the digits are cleared.
    var errorTrigger: Int = 0
    var onComplete: (String) -> Void

    @State private var locked = false
    @State private var showError = false
    @State private var shake: CGFloat = 0
    @State private var pulseIndex: Int? = nil

    private let rows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["", "0", "<"]]
    private let errorColor = Color(hex: 0xD06A6A)
    private let emptyStroke = Color(hex: 0xB8C7CB)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                ForEach(0..<4, id: \.self) { index in
                    let filled = index < digits.count
                    Circle()
                        .fill((filled || showError) ? (showError ? errorColor : AT.teal) : Color.clear)
                        .overlay(Circle().stroke((filled || showError) ? (showError ? errorColor : AT.teal) : emptyStroke, lineWidth: 2))
                        .frame(width: 16, height: 16)
                        .scaleEffect(pulseIndex == index ? 1.45 : 1)
                        .animation(.easeOut(duration: 0.16), value: pulseIndex)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 28)
            .offset(x: shake)

            VStack(spacing: 12) {
                ForEach(rows, id: \.self) { labels in
                    HStack(spacing: 20) {
                        ForEach(labels, id: \.self) { label in
                            key(label)
                        }
                    }
                }
            }
        }
        .onChange(of: errorTrigger) { _, _ in playError() }
    }

    @ViewBuilder
    private func key(_ label: String) -> some View {
        if label.isEmpty {
            Color.clear.frame(width: 70, height: 70)
        } else if label == "<" {
            Text("⌫")
                .font(.system(size: 24))
                .foregroundColor(Color(hex: 0x61757C))
                .frame(width: 70, height: 70)
                .contentShape(Circle())
                .onTapGesture { removeDigit() }
                .onLongPressGesture(minimumDuration: 0.4) { clearAll() }
        } else {
            Text(label)
                .font(.system(size: 28))
                .foregroundColor(AT.pinInk)
                .frame(width: 70, height: 70)
                .background(Circle().fill(Color.white))
                .overlay(Circle().stroke(Color(hex: 0xE1E8EA), lineWidth: 1))
                .contentShape(Circle())
                .onTapGesture { addDigit(label) }
        }
    }

    private func addDigit(_ d: String) {
        guard !locked, digits.count < 4 else { return }
        digits.append(d)
        pulseIndex = digits.count - 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { pulseIndex = nil }
        if digits.count == 4 {
            locked = true
            onComplete(digits)
        }
    }

    private func removeDigit() {
        guard !locked, !digits.isEmpty else { return }
        digits.removeLast()
    }

    private func clearAll() {
        guard !locked, !digits.isEmpty else { return }
        digits = ""
    }

    private func playError() {
        locked = true
        showError = true
        let steps: [CGFloat] = [-10, 10, -8, 8, -4, 0]
        for (i, value) in steps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07 * Double(i)) {
                withAnimation(.linear(duration: 0.07)) { shake = value }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.48) {
            digits = ""
            showError = false
            locked = false
        }
    }
}

/// The "back" arrow of every screen: a soft round button with a clean arrow.
struct BackArrowIcon: View {
    let size: CGFloat
    var tint: Color? = nil

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0xEEF3F2))
                .frame(width: size * 1.3, height: size * 1.3)
            Image(systemName: "arrow.left")
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundColor(tint ?? AT.text)
        }
        .frame(width: size, height: size)
    }
}
