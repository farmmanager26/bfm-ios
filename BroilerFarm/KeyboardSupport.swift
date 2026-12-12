import SwiftUI
import UIKit

/// Keyboard state shared by every form: while it is open the Save bar steps aside (it would take the space of the
/// fields) and the field being typed in is lifted to the middle of the free area above the keyboard.
final class KeyboardState: ObservableObject {
    static let shared = KeyboardState()

    @Published private(set) var visible = false

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] _ in
            self?.visible = true
            KeyboardLift.schedule()
        }
        center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.visible = false
        }
        // Moving from one field to the next does not show the keyboard again: lift the new field as well.
        center.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: .main) { _ in
            KeyboardLift.schedule()
        }
        center.addObserver(forName: UITextView.textDidBeginEditingNotification, object: nil, queue: .main) { _ in
            KeyboardLift.schedule()
        }
    }
}

enum KeyboardLift {
    private static var pending: DispatchWorkItem?

    /// Waits until the keyboard and the layout have settled, then centres the focused field.
    static func schedule() {
        pending?.cancel()
        let work = DispatchWorkItem { centerFocusedField() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    static func centerFocusedField() {
        guard let field = UIResponder.bfmCurrentFirstResponder as? UIView,
              let scroll = field.bfmEnclosingScrollView() else { return }

        let rect = field.convert(field.bounds, to: scroll)
        let inset = scroll.adjustedContentInset
        let visibleHeight = scroll.bounds.height - inset.top - inset.bottom
        guard visibleHeight > 0 else { return }

        let minY = -inset.top
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let target = min(max(rect.midY - inset.top - visibleHeight / 2, minY), maxY)
        if abs(target - scroll.contentOffset.y) > 1 {
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: true)
        }
    }
}

private extension UIResponder {
    private static weak var bfmFound: UIResponder?

    static var bfmCurrentFirstResponder: UIResponder? {
        bfmFound = nil
        UIApplication.shared.sendAction(#selector(bfmCapture), to: nil, from: nil, for: nil)
        return bfmFound
    }

    @objc private func bfmCapture() {
        UIResponder.bfmFound = self
    }
}

private extension UIView {
    func bfmEnclosingScrollView() -> UIScrollView? {
        var view = superview
        while let current = view {
            if let scroll = current as? UIScrollView { return scroll }
            view = current.superview
        }
        return nil
    }
}

struct KeyboardLiftScroll: ViewModifier {
    @ObservedObject private var keyboard = KeyboardState.shared

    func body(content: Content) -> some View {
        // Room under the last fields, so that every field can be lifted above the keyboard.
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: keyboard.visible ? 220 : 0)
        }
    }
}

extension View {
    /// For the ScrollView of a form.
    func keyboardLiftScroll() -> some View { modifier(KeyboardLiftScroll()) }
}

/// The Save bar of a form: hidden while the keyboard is open.
struct HideWhileTyping<Content: View>: View {
    @ObservedObject private var keyboard = KeyboardState.shared
    private let content: Content

    init(@ViewBuilder _ content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if !keyboard.visible { content }
    }
}
