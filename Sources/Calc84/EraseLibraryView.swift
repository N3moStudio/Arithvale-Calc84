#if os(iOS)
import SwiftUI

struct EraseLibraryView: View {
    @EnvironmentObject private var vault: VaultModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""
    @State private var confirming = false
    @FocusState private var confirmationFocused: Bool
    var body: some View {
        ThemedForm {
            Section {
                Text("Permanently erase this library's photos, videos, files and albums. They cannot be recovered here. External backups and originals are not deleted.")
                Text("Then create an empty vault with a new recovery key and calculator code.")
            }
            Section("Type ERASE to continue") {
                TextField("ERASE", text: $confirmation)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .focused($confirmationFocused)
                    .accessibilityIdentifier("erase.confirmation")
                Button("Erase and Start Over", role: .destructive) {
                    confirmationFocused = false
                    confirming = true
                }
                    .disabled(confirmation != "ERASE" || vault.busy)
                if vault.busy { ProgressView("Erasing…") }
            }
        }.navigationTitle("Erase Library").navigationBarTitleDisplayMode(.inline)
            .alert("Permanently erase this library?", isPresented: $confirming) {
                Button("Erase Library Permanently", role: .destructive) {
                    Task { if await vault.eraseLockedLibrary(confirmation: confirmation) { dismiss() } }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("All photos, videos, files and albums in this library will be lost. External backups and originals are not deleted. This cannot be undone.") }
            .onDisappear { confirmationFocused = false; confirmation = ""; confirming = false }
    }
}
#endif
