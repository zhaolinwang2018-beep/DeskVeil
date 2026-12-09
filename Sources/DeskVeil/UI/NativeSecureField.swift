import SwiftUI
import AppKit

/// Native AppKit `NSSecureTextField` wrapper that avoids SwiftUI `SecureField`
/// IME/keystroke-drop glitches on macOS (e.g. dropping letters like 'u' or losing
/// keystrokes during SwiftUI view re-renders).
struct NativeSecureField: NSViewRepresentable {
    var placeholder: String
    @Binding var text: String
    var isDisabled: Bool = false
    var isLightOnDark: Bool = false
    var autoFocus: Bool = false
    var onSubmit: (() -> Void)?

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NativeSecureField
        var didAutoFocus = false

        init(_ parent: NativeSecureField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSSecureTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit?()
                return true
            }
            return false
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSSecureTextField {
        let field = NSSecureTextField()
        field.delegate = context.coordinator
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.focusRingType = isLightOnDark ? .none : .default
        field.isBordered = !isLightOnDark
        field.isBezeled = !isLightOnDark
        field.bezelStyle = .roundedBezel
        field.drawsBackground = !isLightOnDark
        field.backgroundColor = isLightOnDark ? .clear : .textBackgroundColor
        field.font = NSFont.systemFont(ofSize: isLightOnDark ? 14 : 13)
        field.textColor = isLightOnDark ? .white : .labelColor
        applyPlaceholder(to: field)
        field.stringValue = text
        field.isEnabled = !isDisabled
        return field
    }

    func updateNSView(_ nsView: NSSecureTextField, context: Context) {
        context.coordinator.parent = self
        nsView.isEnabled = !isDisabled
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        applyPlaceholder(to: nsView)

        if autoFocus && !context.coordinator.didAutoFocus && !isDisabled {
            context.coordinator.didAutoFocus = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    private func applyPlaceholder(to field: NSSecureTextField) {
        if isLightOnDark {
            field.placeholderAttributedString = NSAttributedString(
                string: placeholder,
                attributes: [
                    .foregroundColor: NSColor.white.withAlphaComponent(0.55),
                    .font: NSFont.systemFont(ofSize: 14)
                ]
            )
        } else {
            field.placeholderString = placeholder
        }
    }
}
