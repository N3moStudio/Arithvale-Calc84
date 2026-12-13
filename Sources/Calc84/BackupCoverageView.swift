#if os(iOS)
import SwiftUI
import CalcCore

struct BackupCoverageView: View {
    @EnvironmentObject private var vault: VaultModel
    @EnvironmentObject private var cloud: CloudBackupModel
    @AppStorage("lastEncryptedExport") private var lastExport = 0.0
    @AppStorage("libraryNeedsBackup") private var needsBackup = true
    @AppStorage("lastBackupDigest") private var digest = ""
    @AppStorage("lastBackupLibraryID") private var savedLibrary = ""
    @AppStorage("lastBackupFilename") private var filename = ""
    @AppStorage("lastBackupFolder") private var folder = ""
    @AppStorage(RecoveryEvidenceStore.key) private var evidence = Data()
    @State private var libraryID: UUID?
    private var records: [RecoveryCheck] { (try? JSONDecoder().decode([RecoveryCheck].self, from: evidence)) ?? [] }
    private var active: [VaultItem] { vault.items.filter { $0.visible && $0.deletedAt == nil } }
    var body: some View {
        let report = cloud.backupHealth(for: vault)
        BackupHealthSection(report: report)
        Section("Your backup copies") {
            VStack(alignment: .leading, spacing: 8) {
                Label("Saved to Files", systemImage: "folder").font(.headline)
                if lastExport > 0, savedLibrary == libraryID?.uuidString {
                    Text(needsBackup ? "Library changes need a new backup" : "Current library saved; copied bytes verified")
                    Text(filename).font(.caption).textSelection(.enabled)
                    if !folder.isEmpty { Text("Folder: \(folder)").font(.caption).textSelection(.enabled) }
                    Text("Saved \(Date(timeIntervalSince1970: lastExport).formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(ArithenPalette.color(.muted))
                    recovery(records.last(where: { $0.matchesFiles(digest: digest) }))
                } else {
                    Text("Create a backup of this library to start tracking it here.").foregroundStyle(ArithenPalette.color(.muted))
                }
                Text("Files contains all library items, including Recently Deleted. Check Files itself for iCloud upload completion.").font(.caption).foregroundStyle(ArithenPalette.color(.muted))
            }.padding(.vertical, 6)
            ForEach(CloudProvider.backupProviders) { provider in
                providerRow(provider, failures: report.failed[provider]?.count ?? 0)
            }
        }.task {
            cloud.refresh()
            libraryID = try? await vault.engine.identifier()
        }
    }
    private func providerRow(_ provider: CloudProvider, failures: Int) -> some View {
        let policy = vault.cloudPreferences[provider]
        let eligible = policy.itemIDs(in: vault.items)
        let receipt = cloud.receipt(for: provider)
        let sameLibrary = libraryID != nil && receipt?.vaultID == libraryID
        let pending = BackupCoverage.pending(eligible: eligible, saved: receipt?.itemIDs ?? [], changed: receipt?.needsBackup ?? true, sameLibrary: sameLibrary)
        let blocked = active.filter { policy.blocked.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(provider.title, systemImage: "icloud").font(.headline)
                Spacer()
                Text(policy.mode == .automatic ? "Automatic" : "Manual").font(.caption).foregroundStyle(ArithenPalette.color(.muted))
            }
            if !cloud.connected.contains(provider) { Text("Not connected").foregroundStyle(ArithenPalette.color(.muted)) }
            else if !cloud.backupConnections.contains(provider) { Text("Review this account to allow backups.") }
            else if cloud.running && cloud.activeProvider == provider {
                if let progress = cloud.progress { ProgressView(value: progress) } else { ProgressView() }
                Text(cloud.phase).font(.footnote)
            } else if failures > 0 {
                Label("Last backup failed for \(failures) selected items. Tap Back Up Now to retry.", systemImage: "exclamationmark.triangle")
            } else if eligible.isEmpty { Text("No items chosen for this provider").foregroundStyle(ArithenPalette.color(.muted)) }
            else { Text(pending == 0 ? "\(eligible.count) chosen items in a current backup" : "\(pending) chosen items need a current backup") }
            Text("\(blocked) Never Upload · \(max(0, active.count - eligible.count - blocked)) not selected").font(.caption).foregroundStyle(ArithenPalette.color(.muted))
            if sameLibrary, let receipt, let saved = receipt.saved {
                Text("Last completed \(saved.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(ArithenPalette.color(.muted))
                recovery(records.last(where: { $0.matchesCloud(provider: provider, receipt: receipt) }))
            }
            HStack {
                NavigationLink("Manage \(provider.title)") { CloudProviderView(provider: provider) }
                Spacer()
                if cloud.backupConnections.contains(provider), !eligible.isEmpty {
                    Button("Back Up Now") { cloud.backup(vault: vault, only: provider) }.buttonStyle(.borderless).disabled(vault.busy)
                }
            }.font(.subheadline).frame(minHeight: 44)
        }.padding(.vertical, 6)
    }
    @ViewBuilder private func recovery(_ record: RecoveryCheck?) -> some View {
        if let record {
            Label("This backup passed recovery · \(record.items) items · \(record.checked.formatted(date: .abbreviated, time: .omitted))", systemImage: "checkmark.shield")
                .font(.caption)
        } else {
            Label("No recovery check recorded for this backup", systemImage: "questionmark.circle")
                .font(.caption).foregroundStyle(ArithenPalette.color(.muted))
        }
    }
}
#endif
