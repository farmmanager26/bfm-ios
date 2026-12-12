import SwiftUI

/// Android: activity_main_new (start screen with the hopping chick, language switch, Sign In / Registration).
struct WelcomeView: View {
    @EnvironmentObject private var app: AppState
    @AppStorage("bfm.lang") private var lang = ""
    @State private var showLanguages = false
    @State private var hopStart = Date()

    private var currentCode: String { AL.code }

    private var flag: String {
        switch currentCode {
        case "uk": return "🇺🇦"
        case "da": return "🇩🇰"
        case "pl": return "🇵🇱"
        case "es": return "🇪🇸"
        case "id": return "🇮🇩"
        default: return "🇬🇧"
        }
    }

    private var codeLabel: String {
        switch currentCode {
        case "uk": return "UA"
        case "da": return "DA"
        case "pl": return "PL"
        case "es": return "ES"
        case "id": return "ID"
        default: return "EN"
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(stops: [
                    Gradient.Stop(color: Color(hex: 0xF8F9FA), location: 0),
                    Gradient.Stop(color: Color(hex: 0xF8F9FA), location: 0.45),
                    Gradient.Stop(color: Color(hex: 0xE3F5F2), location: 1)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            GeometryReader { proxy in
                ZStack {
                    Circle()
                        .fill(Color(red: 0, green: 0.655, blue: 0.616).opacity(0.08))
                        .frame(width: 300, height: 300)
                        .position(x: 30, y: 90)
                    Circle()
                        .fill(Color(red: 0, green: 0.655, blue: 0.616).opacity(0.08))
                        .frame(width: 200, height: 200)
                        .position(x: proxy.size.width - 30, y: proxy.size.height - 190)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            ScrollView {
                VStack(spacing: 0) {
                    Image("main_logo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 340)
                        .padding(.top, 36)
                        .padding(.horizontal, 20)

                    Button { showLanguages = true } label: {
                        HStack(spacing: 6) {
                            Text(flag).font(.system(size: 16))
                            Text(codeLabel).font(.system(size: 14, weight: .bold)).foregroundColor(AT.tealText)
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 12)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xDCE5E2), lineWidth: 1))
                    }
                    .padding(.top, 8)

                    chick
                        .padding(.top, 10)

                    Text(AL.t("welcome_title"))
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(AT.text)
                        .padding(.top, 4)

                    Text(AL.t("welcome_tagline"))
                        .font(.system(size: 14))
                        .foregroundColor(AT.subText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)

                    AFilledButton(title: AL.t("sign_in")) { app.stage = .login }
                        .padding(.horizontal, 28)
                        .padding(.top, 28)

                    AOutlinedButton(title: AL.t("registration")) { app.stage = .register }
                    .padding(.horizontal, 28)
                    .padding(.top, 12)
                }
                .padding(.bottom, 28)
            }
        }
        .confirmationDialog(AL.t("select_language"), isPresented: $showLanguages, titleVisibility: .visible) {
            Button("🇬🇧  English") { lang = "en" }
            Button("🇺🇦  Українська") { lang = "uk" }
            Button("🇵🇱  Polski") { lang = "pl" }
            Button("🇪🇸  Español") { lang = "es" }
            Button("🇩🇰  Dansk") { lang = "da" }
            Button("🇮🇩  Bahasa Indonesia") { lang = "id" }
            Button(AL.t("cancel"), role: .cancel) {}
        }
    }

    // MARK: chick

    private var chick: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(hopStart)
            let t = (elapsed.truncatingRemainder(dividingBy: 2.4)) / 2.4
            let pose = Self.chickPose(CGFloat(t))
            let now = timeline.date.timeIntervalSinceReferenceDate

            ZStack(alignment: .topLeading) {
                Circle()
                    .fill(RadialGradient(
                        colors: [Color(red: 1, green: 0.945, blue: 0.749), Color(red: 1, green: 0.965, blue: 0.816).opacity(0.8), Color(red: 1, green: 0.965, blue: 0.816).opacity(0)],
                        center: .center, startRadius: 0, endRadius: 115))
                    .frame(width: 230, height: 230)
                    .position(x: 130, y: 121)

                Ellipse()
                    .fill(Color(red: 0.055, green: 0.235, blue: 0.22).opacity(0.18))
                    .frame(width: 100, height: 16)
                    .scaleEffect(1 - pose.lift / 46 * 0.35)
                    .position(x: 130, y: 270 - 18 - 8)

                Image("img_welcome_chick")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .scaleEffect(CGSize(width: pose.sx, height: pose.sy), anchor: .bottom)
                    .offset(y: -pose.lift)
                    .position(x: 130, y: 270 - 26 - 95)
                    .onTapGesture { hopStart = Date() }

                sparkle(size: 14, x: 24, y: 50, opacity: 0.6 + 0.4 * cos(Double.pi * now / 0.9))
                sparkle(size: 11, x: 0, y: 80, opacity: 0.6 + 0.4 * cos(Double.pi * now / 1.25))
                sparkle(size: 10, x: 40, y: 60, opacity: 0.6 + 0.4 * cos(Double.pi * now / 1.6))
            }
            .frame(width: 260, height: 270)
        }
    }

    private func sparkle(size: CGFloat, x: CGFloat, y: CGFloat, opacity: Double) -> some View {
        Text("✦")
            .font(.system(size: size))
            .foregroundColor(Color(hex: 0xF5B800))
            .opacity(opacity)
            .padding(.leading, x)
            .padding(.top, y)
            .allowsHitTesting(false)
    }

    /// Android MainActivity.chickPose: (lift in pt, scaleX, scaleY) for t in 0...1.
    private static func chickPose(_ t: CGFloat) -> (lift: CGFloat, sx: CGFloat, sy: CGFloat) {
        let pi = CGFloat.pi
        switch t {
        case ..<0.10:
            let k = t / 0.10
            return (0, 1 + 0.10 * k, 1 - 0.12 * k)
        case ..<0.35:
            let h = sin(pi * (t - 0.10) / 0.25)
            return (46 * h, 1 - 0.06 * h, 1 + 0.10 * h)
        case ..<0.43:
            let k = (t - 0.35) / 0.08
            return (0, 1 + 0.12 * (1 - k), 1 - 0.14 * (1 - k))
        case ..<0.52:
            let k = (t - 0.43) / 0.09
            return (0, 1 + 0.05 * k, 1 - 0.06 * k)
        case ..<0.70:
            let h = sin(pi * (t - 0.52) / 0.18)
            return (24 * h, 1 - 0.04 * h, 1 + 0.06 * h)
        case ..<0.76:
            let k = (t - 0.70) / 0.06
            return (0, 1 + 0.06 * (1 - k), 1 - 0.08 * (1 - k))
        default:
            return (0, 1, 1)
        }
    }
}
