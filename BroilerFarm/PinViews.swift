import SwiftUI

/// Android: activity_pin_login + PinLoginActivity.
struct PinLoginView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var app: AppState

    @State private var digits = ""
    @State private var errorTrigger = 0
    @State private var toastMessage: String?

    var body: some View {
        ZStack {
            AT.pinBg.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    ZStack {
                        Circle().fill(Color(hex: 0xE3F5F2))
                        AIcon(name: "ic_lock_lock", size: 44, tint: AT.teal)
                    }
                    .frame(width: 84, height: 84)

                    Text(AL.t("enter_pin_code"))
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(AT.pinInk)
                        .padding(.top, 18)

                    Text(AL.t("quick_sign_in"))
                        .font(.system(size: 15))
                        .foregroundColor(AT.pinSub)
                        .padding(.top, 6)

                    PinPad(digits: $digits, errorTrigger: errorTrigger) { pin in
                        check(pin)
                    }
                    .padding(.top, 36)

                    Button { app.stage = .login } label: {
                        Text(AL.t("use_email_password"))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(AT.pinLink)
                            .padding(12)
                    }
                    .padding(.top, 16)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
                .padding(.bottom, 24)
            }
        }
        .toast($toastMessage)
    }

    private func check(_ pin: String) {
        guard let uid = PinStore.lastUid ?? auth.session?.uid, auth.isSignedIn else {
            toastMessage = AL.t("pin_sign_in_first")
            app.stage = .login
            return
        }
        if PinStore.verify(pin, uid: uid) {
            app.stage = .main
        } else {
            errorTrigger += 1
            toastMessage = AL.t("pin_wrong")
        }
    }
}

/// Android: PinFlowDialog - full-screen PIN entry made of one or more steps.
struct PinFlowStep {
    let title: String
    let subtitle: String
    /// Returns an error text, or nil when the PIN is accepted.
    var validate: (_ pin: String, _ earlier: [String]) -> String? = { _, _ in nil }
}

struct PinFlowView: View {
    let steps: [PinFlowStep]
    let onDone: ([String]) -> Void
    let onClose: () -> Void

    @State private var index = 0
    @State private var collected: [String] = []
    @State private var digits = ""
    @State private var errorText = ""
    @State private var errorTrigger = 0

    var body: some View {
        ZStack {
            AT.pinBg.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        Button(action: onClose) {
                            Text("✕")
                                .font(.system(size: 20))
                                .foregroundColor(Color(hex: 0x61757C))
                                .frame(width: 48, height: 48)
                        }
                        Spacer()
                        if steps.count > 1 {
                            HStack(spacing: 6) {
                                ForEach(0..<steps.count, id: \.self) { i in
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(i <= index ? AT.teal : Color(hex: 0xD5E0E3))
                                        .frame(width: 28, height: 4)
                                }
                            }
                        }
                        Spacer()
                        Color.clear.frame(width: 48, height: 48)
                    }

                    ZStack {
                        Circle().fill(Color(hex: 0xE3F5F2))
                        AIcon(name: "ic_lock_lock", size: 44, tint: AT.teal)
                    }
                    .frame(width: 84, height: 84)
                    .padding(.top, 20)

                    Text(steps[index].title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(AT.pinInk)
                        .multilineTextAlignment(.center)
                        .padding(.top, 18)

                    Text(steps[index].subtitle)
                        .font(.system(size: 15))
                        .foregroundColor(AT.pinSub)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)

                    Text(errorText)
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: 0xC0504D))
                        .frame(minHeight: 22)
                        .padding(.top, 14)
                        .padding(.bottom, 10)

                    PinPad(digits: $digits, errorTrigger: errorTrigger) { pin in
                        submit(pin)
                    }
                    .id(index)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onChange(of: digits) { _, value in
            if !value.isEmpty { errorText = "" }
        }
    }

    private func submit(_ pin: String) {
        if let error = steps[index].validate(pin, collected) {
            errorText = error
            errorTrigger += 1
            return
        }
        collected.append(pin)
        if index == steps.count - 1 {
            onDone(collected)
        } else {
            index += 1
            digits = ""
            errorText = ""
        }
    }
}

/// Android: activity_security_setup + SecuritySetupActivity.
struct SecuritySetupView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var app: AppState

    @State private var showFlow = false
    @State private var toastMessage: String?

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    AIcon(name: "ic_lock_lock", size: 90, tint: AT.teal)
                        .padding(.top, 24)

                    Text(AL.t("quick_login_setup"))
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: 0x111111))
                        .multilineTextAlignment(.center)
                        .padding(.top, 20)

                    Text(AL.t("pin_setup_description"))
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: 0x666666))
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)

                    VStack(spacing: 12) {
                        AFilledButton(title: AL.t("set_up_pin")) { showFlow = true }

                        Button { app.stage = .main } label: {
                            Text(AL.t("skip_for_now"))
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(AT.teal)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AT.teal, lineWidth: 1))
                        }
                    }
                    .padding(.top, 32)
                }
                .padding(24)
            }
        }
        .toast($toastMessage)
        .fullScreenCover(isPresented: $showFlow) {
            PinFlowView(
                steps: [
                    PinFlowStep(title: AL.t("create_pin_code"), subtitle: AL.t("enter_4_digit_pin")),
                    PinFlowStep(title: AL.t("confirm_pin_code"), subtitle: AL.t("confirm_pin")) { pin, earlier in
                        pin == earlier.first ? nil : AL.t("pin_codes_do_not_match")
                    }
                ],
                onDone: { pins in
                    showFlow = false
                    if let first = pins.first, let uid = auth.session?.uid {
                        PinStore.set(first, uid: uid)
                        PinStore.lastUid = uid
                    }
                    app.stage = .main
                },
                onClose: { showFlow = false }
            )
        }
    }
}
