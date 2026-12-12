import SwiftUI

/// Android: StockAlert. A shortage of medicine / vaccine / disinfectant is shown in full (a toast cuts the text)
/// with a button that opens the Storage screen. The form stays behind it, so nothing typed is lost.
struct StockShortageAlert: ViewModifier {
    @Binding var message: String?
    let onOpenStorage: () -> Void

    func body(content: Content) -> some View {
        content.alert(
            PX.t("p21_shortage_title"),
            isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })
        ) {
            Button(AL.t("stock_alert_open_storage")) { onOpenStorage() }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }
}

extension View {
    func stockShortageAlert(_ message: Binding<String?>, onOpenStorage: @escaping () -> Void) -> some View {
        modifier(StockShortageAlert(message: message, onOpenStorage: onOpenStorage))
    }
}
