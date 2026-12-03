import SwiftUI

extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

enum Theme {
    static let teal = Color(hex: 0x1FA597)
    static let tealDeep = Color(hex: 0x0F7F73)
    static let tealSoft = Color(hex: 0xDFF3EF)
    static let background = Color(hex: 0xF4F7F8)
    static let ink = Color(hex: 0x14282C)
    static let muted = Color(hex: 0x62767B)
    static let line = Color(hex: 0xDDE6E7)
    static let green = Color(hex: 0x16A34A)
    static let red = Color(hex: 0xDC2626)
    static let amber = Color(hex: 0xB45309)
    static let amberSoft = Color(hex: 0xFFF4DC)
    static let redSoft = Color(hex: 0xFEE2E2)
    static let greenSoft = Color(hex: 0xDCFCE7)
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}
