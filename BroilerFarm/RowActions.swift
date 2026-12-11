import SwiftUI

/// One look for "edit" and "delete" on every list card (a tinted rounded square).
struct RowActionButton: View {
    enum Kind { case edit, delete }
    let kind: Kind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AIcon(name: kind == .edit ? "ic_edit" : "ic_delete", size: 20,
                  tint: kind == .edit ? AT.tealText : AT.red)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(kind == .edit ? Color(hex: 0xE8F5F3) : Color(hex: 0xFDECEC))
                )
        }
        .buttonStyle(.plain)
        .padding(.leading, 8)
    }
}
