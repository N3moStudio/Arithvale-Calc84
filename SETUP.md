# Get started with Calc84

## Open your library

On a fresh installation, enter **160160** and hold **= for half a second**. Save the generated recovery key somewhere separate from the app, confirm its last eight characters, and choose your own 6–12 digit calculator code.

For normal access, type your own code and hold **=**. A short press evaluates the number. Holding an already evaluated result cannot unlock the library. Retype the code. The starter code opens setup/recovery only and never decrypts an existing library.

Install updates into the same app identity/data container. A normal update keeps the library and its keys. If access is lost, recovery requires the matching recovery key. Erase and Start Over is a separately confirmed destructive action. It does not recover forgotten keys or old photos.

## Add photos, videos and files

For photos and videos, open **+ → Photos & Videos**. For a document, open **+ → Import from Files → Import**, select it in Files, review its name and tap **Add to Library**. If the document is online, first download it to a folder you can open in Files.

After successful import, keeping originals is always an option. Removing an original requires verification.

- Photos uses the system deletion confirmation. Changed, inaccessible or incomplete originals stay. iCloud Photos can synchronize removal across devices.
- The standard Files picker imports copies and leaves originals in place. If a route with original access offers Trash, it requires your confirmation and skips unsupported or changed originals.
- Failed imports are never included in removal. Folder import skips hidden files, symbolic links and packages.

## Save and check a backup

1. Open **Settings → Backups → Create Backup**.
2. Save the `.calc84backup` outside Calc84/LiveContainer, such as your own Files folder.
3. Open **Check a Backup**, select that saved file and enter its recovery key. This checks restoration without importing into your library.
4. Wait for your Files provider to finish uploading. A successful local save is not proof of a completed cloud upload.

The indexed archive stores encrypted resources with two authenticated recovery catalogs. Keep the file and its recovery key separately. Both are needed after deleting the app. Earlier backup formats remain readable. See [the compatibility list](Docs/BRANDING.md) and [backup design](Docs/BACKUP-DESIGN-2026-11-22.md).

**Connected Folder → Automatic Daily Backup** can save changed libraries while the app is open and unlocked. It keeps seven tracked, checked automatic copies and protects manual/pre-existing copies. It depends on app availability. iOS decides when suspended apps can run. Private backup reminders are on by default and stay inside the unlocked library.

## Import another backup

Open **Settings → Backups → Import Backup** or **+ → From a Backup**. Tap **Import** and choose the archive in Files. Enter its original recovery key and tap **Review Backup**. Review the item count and names. Tap **Add to Library** to merge, or **Cancel Review** to leave the library as it was. A backup selected through **+ → Import from Files** opens the same review.

The current library is preserved. Added items are encrypted under its current key. Exact duplicate originals are skipped. Source Never Upload exclusions carry over. Newly created libraries, including setup from backups, receive a new key which must be saved separately. Every older archive still needs the key that belongs to it.

If a new-format backup is damaged, **Recover Intact Files** checks for whole authenticated originals. Re-enter the source key and review the counts before choosing **Import Intact Items**. This is explicitly partial recovery. Missing or damaged media cannot be recreated. The source backup stays unchanged. If an intact spare catalog restores the whole library, create a fresh backup afterward.

Removing a copy received by an older version leaves the original in Files. If Files cannot grant access to an online archive, download a local copy and select it from inside Calc84. Use **Connected Folder** to choose a persistent backup location.

## Cloud copies

Open **Settings → Cloud Copies**, choose MEGA or Koofr, and configure manual selection or automatic eligible items. **Never Upload** excludes selected items for that provider. Sign in, review the account and choose **Allow Backups** before uploading. See [the cloud guide](Docs/CLOUD-BACKUP.md).

**iCloud Drive & Files** saves the entire encrypted library, including Recently Deleted. Provider exclusions do not apply to these archives.

Cloud storage holds separate encrypted objects and versioned catalogs. Keep both objects and catalogs. New uploads are checked before the catalog is published. Previously verified objects can be reused after a size check. **Recheck All Remote Files** checks their bytes again. **Test Recovery** verifies that a snapshot can restore. An independent portable copy protects against losing access to the cloud account.

## Return an original to Photos

Use **Save to Photos**. Calc84 supplies the stored capture date or reads the original EXIF or QuickTime date when available. Select **Date Captured** in Photos to sort by this date. **Recently Added** still shows a newly saved asset.

For dated copies in other photo apps, select photos and open **Save or Share → Photo Copies with Capture Date → Save Dated Copies to Files**. Transfer the JPEGs as files to preserve their tags. These copies include the time offset, omit GPS and turn Live Photos into stills up to 4096 pixels. Keep the originals too. [Export options and limits](Docs/BACKUP-AND-PHOTOS.md).

## Find settings and organize

- Hold a snap to select. Share, Add to Album or Delete. Tap Cancel or deselect all to exit.
- Albums keeps its own navigation, including Recently Deleted. Reselect Albums to return to its home.
- The **Make it yours** card in Settings offers seven themes. Liquid Glass is standard, with accessibility and older-iOS fallbacks. Legacy appearance values remain decodable.
- Open **Settings → Largest Items** for file sizes or **Storage Optimizer → Find Exact Copies** for duplicates. Review every removal. Moving an item to Recently Deleted does not free all of its space.
- Privacy & Access contains Change Calculator Code and Photo Indexing. Indexing runs locally after import. Busy state, Low Power Mode, heat and inactivity defer work.
- Backups contains Create, Import, Check, Connected Folder, Backup Status and private reminders. Backup Help includes recovery-key guidance.
- **Settings → About** shows the installed version. **Third-party notices** includes Calc84 credits, license terms and earlier notices for offline reading.

- **Backups → Backup Status** shows which originals have a checked copy. Turn on **Require Cloud Backup Before Deletion** to require a fresh provider check before offering to remove eligible Photos originals. The option starts off.

Check [current test coverage](PROJECT_STATUS.md) before relying on a new build. Use a separate disposable library for device acceptance.
