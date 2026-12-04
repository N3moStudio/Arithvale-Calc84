#if os(iOS)
import SwiftUI

enum SetupInputField: Hashable {
    case recoveryConfirmation, sourceRecovery, calculatorCode, codeConfirmation
}

/// Every setup input shares one focus owner, including the recovery-key section.
struct SetupKeyboard: ViewModifier {
    var focus: FocusState<SetupInputField?>.Binding
    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                // A navigation button stays reachable even when a number pad
                // has no Return key or the host omits a keyboard accessory.
                ToolbarItem(placement: .topBarTrailing) {
                    if focus.wrappedValue != nil {
                        Button("Done") { focus.wrappedValue = nil }
                            .accessibilityIdentifier("setup.dismissKeyboard")
                    }
                }
            }
            .onSubmit { focus.wrappedValue = nil }
            .onAppear { focus.wrappedValue = nil }
            .onDisappear { focus.wrappedValue = nil }
    }
}
#endif
