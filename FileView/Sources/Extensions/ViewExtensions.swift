//
//  Created by Eisuke Kusachi
//

import SwiftUI

extension View {
    /// Blocks interaction and shows a readable gray when `isDisabled` is true.
    /// Avoids `.disabled(_:)` so iOS does not apply an extra dimming pass on top of the label color.
    public func grayedOutWhenDisabled(
        _ isDisabled: Bool,
        enabledColor: Color = Color.accentColor,
        disabledColor: Color = Color.secondary
    ) -> some View {
        foregroundStyle(isDisabled ? disabledColor : enabledColor)
            .allowsHitTesting(!isDisabled)
    }

    /// Cancel + destructive action confirmation alert.
    func alertDestructiveConfirmation(
        title: String,
        message: String,
        destructiveButtonTitle: String,
        cancelButtonTitle: String,
        isPresented: Binding<Bool>,
        onDestructive: @escaping () -> Void
    ) -> some View {
        modifier(
            DestructiveConfirmAlertModifier(
                title: title,
                message: message,
                destructiveButtonTitle: destructiveButtonTitle,
                cancelButtonTitle: cancelButtonTitle,
                isPresented: isPresented,
                onDestructive: onDestructive
            )
        )
    }

    /// Alert with a single-line `TextField`, Cancel, and a confirm button.
    func alertWithTextField(
        title: String,
        textFieldPrompt: String,
        message: String,
        confirmButtonTitle: String,
        cancelButtonTitle: String,
        text: Binding<String>,
        isPresented: Binding<Bool>,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(
            TextFieldAlertModifier(
                title: title,
                textFieldPrompt: textFieldPrompt,
                message: message,
                text: text,
                isPresented: isPresented,
                confirmButtonTitle: confirmButtonTitle,
                cancelButtonTitle: cancelButtonTitle,
                onConfirm: onConfirm
            )
        )
    }
}

// MARK: - Modifiers

private struct DestructiveConfirmAlertModifier: ViewModifier {
    let title: String
    let message: String
    let destructiveButtonTitle: String
    let cancelButtonTitle: String
    @Binding var isPresented: Bool
    let onDestructive: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $isPresented) {
                Button(cancelButtonTitle, role: .cancel) {}
                Button(destructiveButtonTitle, role: .destructive) { onDestructive() }
            } message: {
                Text(message)
            }
    }
}

private struct TextFieldAlertModifier: ViewModifier {
    let title: String
    let textFieldPrompt: String
    let message: String
    @Binding var text: String
    @Binding var isPresented: Bool
    let confirmButtonTitle: String
    let cancelButtonTitle: String
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $isPresented) {
                TextField(textFieldPrompt, text: $text)
                Button(cancelButtonTitle, role: .cancel) {}
                Button(confirmButtonTitle) { onConfirm() }
            } message: {
                Text(message)
            }
    }
}
