"""Extra native checks for users updating directly from builds 32, 33 or 34. Disposable simulators only."""
from pathlib import Path
import json
import os
import plistlib
import subprocess
import sys
import review_native as qa
from review_gates import require, ROOT, UI, SEED, revision

BASE_BUILD = os.environ['BASE_BUILD']
OLD = 'bc254cc2ceea15017965c3fad3aae6fb066c31e4' if BASE_BUILD == '34' else 'f6ebe18c66dbb01567a29a008c85433ac5652c33' if BASE_BUILD == '33' else '4ec5ca71ae8951b5d1460ae0e9154684359ae468'
NEW = '36d408383f4b1986542b3b17f8b12140ff42af0a'
BEFORE = ROOT / '.build/previous'
OUT = ROOT / '.build/continuity'

def instrument(folder, old):
    src=folder/'Tests/Calc84AppTests/UpgradeContinuityTests.swift'
    text=src.read_text()
    source=(folder/'Tests/CalcCoreTests/CloudBackupTests.swift').read_text()
    storage=source[source.index('private actor MemoryCloud:'):source.index('final class CloudBackupTests:')]
    storage=storage.replace('    var files: [String: Data] = [:]', '''    var files: [String: Data]
    init(_ prior: [String: Data] = [:]) { self.files = prior }
    func snapshot() -> [String: Data] { files }''')
    text += '\n'+storage
    if old:
        text=text.replace('#if CALC84_BASELINE','#if targetEnvironment(simulator)')
        text=text.replace('.init(selected: [photo.id], blocked: [note.id])', '.init(mode: .automatic, blocked: [note.id])')
        mark='        var exports = [String: Data]()'
        require(text.count(mark)==1,'Missing setup')
        text=text.replace(mark,r'''        let account = CloudCredentials(service: "studio.n3mo.calc84.update-fixture")
        try account.save(CloudLogin(email: "fixture@example.invalid", secret: UUID().uuidString), for: .mega)
        let cloud = CloudBackupModel(credentials: account, defaults: defaults)
        cloud.setLibrary(credential.id)
        let destination = try XCTUnwrap(cloud.destinationForReview(.mega))
        try account.approve(destination)
        cloud.refresh()
        try check(cloud.backupConnections == [.mega])
        let planned = try await engine.automaticCloudPlan(provider: .mega, receipt: nil)
        let plan = try XCTUnwrap(planned)
        try check(plan.itemIDs == [photo.id])
        let provider = MemoryCloud()
        let hash = try await CloudTransfer.upload(plan, store: provider, scratch: folder, progress: { _ in })
        let written = await provider.snapshot()
        try check(!written.isEmpty)
        try JSONEncoder().encode(written).write(to: folder.appendingPathComponent("objects.json"))
        var receipt = CloudReceipt()
        receipt.objects = Set(plan.snapshot.records.map { $0.filename })
        receipt.vaultID = credential.id
        receipt.connectionID = destination.connectionID
        receipt.saved = Date()
        receipt.needsBackup = false
        receipt.itemIDs = plan.itemIDs
        receipt.revision = plan.revision
        receipt.snapshotID = plan.snapshot.id
        receipt.catalogSHA256 = hash
        defaults.set(try JSONEncoder().encode(receipt), forKey: "cloudReceipt." + CloudProvider.mega.rawValue)
        defaults.set(true, forKey: "automaticFolderBackup")
        _ = defaults.synchronize()
        cloud.refresh()
        try check(cloud.receipt(for: .mega)?.itemIDs == [photo.id])
        let daily = folder.appendingPathComponent("copies",isDirectory: true)
        try manager.createDirectory(at: daily, withIntermediateDirectories: true)
        let history = folder.appendingPathComponent("receipts",isDirectory: true)
        let dailyBackup = AutomaticFolderBackups(folder: daily, historyDirectory: history, library: credential.id)
        let first = folder.appendingPathComponent("daily.calc84backup")
        try await engine.export(to: first)
        let saved = try dailyBackup.save(first)
        try check(try await engine.verifyBackup(from: saved.url, password: secrets.recovery) == items.count)
        try check(try dailyBackup.delay() > 0)
''' + mark)
    else:
        mark='        try await checkLibrary(vault.engine, items: vault.items, against: prior)\n        vault.lock()'
        require(text.count(mark)==1,'Missing read')
        text=text.replace(mark, r'''        try await checkLibrary(vault.engine, items: vault.items, against: prior)
        let defaults = UserDefaults.standard
        try check(defaults.bool(forKey: "automaticFolderBackup"))
        let daily = folder.appendingPathComponent("copies",isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: daily, includingPropertiesForKeys: nil)
        try check(files.count == 1)
        try await restore(files[0], secrets: secrets, prior: prior)
        let account = CloudCredentials(service: "studio.n3mo.calc84.update-fixture")
        let cloud = CloudBackupModel(credentials: account, defaults: defaults)
        cloud.setLibrary(prior.library)
        try check(cloud.backupConnections == [.mega])
        let receipt = try XCTUnwrap(cloud.receipt(for: .mega))
        try check(receipt.itemIDs == [photo.id])
        try check(vault.cloudPreferences[.mega].mode == .automatic)
        try check(vault.cloudPreferences[.koofr].mode != .automatic)
        let unchanged = try await vault.engine.automaticCloudPlan(provider: .mega, receipt: receipt)
        try check(unchanged == nil)
        let secondImageData = UIGraphicsImageRenderer(size: CGSize(width: 21,height: 17)).pngData { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 21, height: 17))
        }
        let added = try await vault.engine.add(data: secondImageData,name: "new.png",contentType: "public.png")
        let newPhoto = try XCTUnwrap(added.first(where: { $0.name == "new.png" }))
        let changed = try await vault.engine.automaticCloudPlan(provider: .mega, receipt: receipt)
        let plan = try XCTUnwrap(changed)
        try check(plan.itemIDs == [photo.id, newPhoto.id])
        let priorBytes = try Data(contentsOf: folder.appendingPathComponent("objects.json"))
        let existing = try JSONDecoder().decode([String: Data].self,from: priorBytes)
        let provider = MemoryCloud(existing)
        _ = try await CloudTransfer.upload(plan, store: provider, scratch: folder, previouslyVerified: receipt.objects, progress: { _ in })
        let writes = await provider.uploads()
        let oldResource = try XCTUnwrap(plan.snapshot.records.first(where: { $0.id == photo.id }))
        let newResource = try XCTUnwrap(plan.snapshot.records.first(where: { $0.id == newPhoto.id }))
        let oldName = plan.snapshot.objectPath(oldResource)
        let newName = plan.snapshot.objectPath(newResource)
        try check(existing[oldName] != nil && !writes.contains(oldName))
        try check(writes.contains(newName))
        try check(digest(try await vault.engine.contents(id: photo.id)) == prior.hashes[photo.id])
        let after = await provider.snapshot()
        try check(after[oldName] == existing[oldName] && after[newName] != nil)
        try check(try await vault.engine.contents(id: newPhoto.id) == secondImageData)
        cloud.setLibrary(UUID())
        try check(cloud.backupConnections.isEmpty && cloud.receipt(for: .mega) == nil)
        try account.remove(.mega)
        vault.lock()''')
    src.write_text(text)

def prepare():
    require(os.environ['GITHUB_ACTIONS']=='true' and revision()==NEW,'Unexpected target')
    require(subprocess.check_output(['git','rev-parse','HEAD'],cwd=BEFORE,text=True).strip()==OLD, 'Unexpected baseline')
    (BEFORE/'Vendor').symlink_to(ROOT/'Vendor',target_is_directory=True)
    for directory in (BEFORE, ROOT):
        instrument(directory, directory==BEFORE)
        subprocess.run([sys.executable,'Scripts/prepare_simulator.py']+(['--build-only'] if directory==BEFORE else []),check=True,cwd=directory)
        subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json'],cwd=directory,check=True)

def check(review,number):
    path=Path(qa.simctl('get_app_container',review.device,qa.BUNDLE,'app'))
    info=plistlib.loads((path/'Info.plist').read_bytes())
    require(info['CFBundleVersion']==str(number) and info['CFBundleIdentifier']==qa.BUNDLE,'Incorrect build')
    print('Verified installed build',number,flush=True)

def run():
    prepare()
    OUT.mkdir(exist_ok=True)
    review=qa.Review('direct')
    try:
        qa.boot(review.device)
        review.xcode('build')
        review.path=BEFORE/'.build/simulator'
        review.xcode('build-before')
        review.xcode('seed',{'Calc84AppTests/UpgradeContinuityTests/testWriteSeed'})
        check(review,int(BASE_BUILD))
        review.check_opt_outs('before install')
        review.path=qa.SIM
        qa.simctl('install',review.device,review.product_path('Calc84'))
        check(review,36)
        review.check_opt_outs('after install')
        review.xcode('read',{SEED})
        review.check_opt_outs('after launch')
        print('Direct update with photo, policy, checked archive, receipt and incremental second photo passed',flush=True)
        (OUT/'checks.json').write_text(json.dumps(dict(before=OLD,after=NEW,optOuts=review.report['optOutChecks'],runs=review.report['runs'],
            simulatedCloud=True,verifiedOriginal=True,oldPhotoReuploaded=False,newPhotoUploaded=True,previousArchiveRestored=True,
            manualRemainedManual=True,otherLibraryApproved=False),indent=2))
    finally:
        qa.simctl('shutdown',review.device,check=False)
        qa.simctl('delete',review.device,check=False)

if __name__=='__main__':
    run()
