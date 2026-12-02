#if os(iOS)
import SwiftUI

struct ImportedOriginal {
    let vaultID: UUID
    let source: PhotoOriginal
}

enum PhotoOriginalRetentionReason: String, CaseIterable, Sendable {
    case additionalResources, removalUnavailable, sourceUnavailable, copyUnavailable

    var explanation: String {
        switch self {
        case .additionalResources: "Photos edits or additional versions need the original."
        case .removalUnavailable: "Photos doesn’t allow this original to be deleted."
        case .sourceUnavailable: "The original couldn’t be identified in Photos."
        case .copyUnavailable: "The saved copy couldn’t be matched to its original."
        }
    }
}

struct PhotoImportReview: Identifiable {
    let id = UUID()
    let imported: Int
    let requested: Int
    let originals: [ImportedOriginal]
    let retainedReasons: [PhotoOriginalRetentionReason]
    let importError: String?
    var originalCount: Int { Set(originals.map { $0.source.identifier }).count }
    var keptCount: Int { imported - originals.count }
    var repeatedOriginalCount: Int { originals.count - originalCount }
}

/// Deletion rechecks committed copies before requesting Photos confirmation.
struct PhotoImportReviewView: View {
    @EnvironmentObject private var vault: VaultModel
    let review: PhotoImportReview
    let close: () -> Void
    @State private var error: String?
    @State private var deleting = false

    var body: some View {
        VStack(spacing: 20) {
            Text("\(review.imported.formatted()) \(review.imported == 1 ? "Snap Imported" : "Snaps Imported")")
                .font(.title2.bold()).multilineTextAlignment(.center)
            if review.imported < review.requested {
                let missing = review.requested - review.imported
                Text("\(missing) \(missing == 1 ? "item wasn't" : "items weren't") imported. Originals stay in Photos.")
                    .font(.subheadline).foregroundStyle(ArithenPalette.color(.muted))
            }
            if let importError = review.importError {
                Text(importError).font(.footnote).foregroundStyle(ArithenPalette.color(.muted))
            }
            if review.keptCount > 0 {
                Text("Originals for \(review.keptCount.formatted()) imported \(review.keptCount == 1 ? "item will" : "items will") stay in Photos.")
                    .font(.subheadline).multilineTextAlignment(.center)
                DisclosureGroup("Why originals are staying") {
                    ForEach(PhotoOriginalRetentionReason.allCases, id: \.self) { reason in
                        let count = review.retainedReasons.filter { $0 == reason }.count
                        if count > 0 {
                            Text("\(count.formatted()) — \(reason.explanation)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }.font(.footnote).foregroundStyle(ArithenPalette.color(.muted))
            }
            if review.repeatedOriginalCount > 0 {
                Text("\(review.originals.count.formatted()) imported copies share \(review.originalCount.formatted()) \(review.originalCount == 1 ? "original" : "originals") in Photos.")
                    .font(.footnote).foregroundStyle(ArithenPalette.color(.muted)).multilineTextAlignment(.center)
            }
            if review.originalCount > 0 {
                Text("\(review.originalCount.formatted()) \(review.originalCount == 1 ? "original can" : "originals can") be removed from Photos.")
                    .font(.body).multilineTextAlignment(.center)
                Text("Deleting from Photos also deletes from devices using iCloud Photos.")
                    .font(.footnote).foregroundStyle(ArithenPalette.color(.muted)).multilineTextAlignment(.center)
            }
            if deleting { ProgressView(vault.status) }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            Button(review.originalCount > 0 ? "Keep Originals" : "Done", action: close)
                .buttonStyle(ImportButtonStyle())
            if review.originalCount > 0 {
                Button(role: .destructive) {
                    deleting = true
                    error = nil
                    Task {
                        error = await vault.deleteImportedOriginals(review)
                        deleting = false
                    }
                } label: {
                    Text("Delete \(review.originalCount.formatted()) \(review.originalCount == 1 ? "Original" : "Originals")")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered).tint(.red)
                    .accessibilityIdentifier("import.deleteOriginals")
            }
        }.padding(24).frame(maxWidth: 360)
            .background(ArithenPalette.color(.surface), in: RoundedRectangle(cornerRadius: 26))
            .disabled(vault.busy || deleting).accessibilityAddTraits(.isModal)
    }
}
#endif
