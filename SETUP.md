# Get started with Arithen

## Open your library

On a fresh installation, enter **160160** and hold **= for half a second**. Save the generated recovery key somewhere separate from the app, confirm its last eight characters, and choose your own 6–12 digit calculator code.

For normal access, type your own code and hold **=**. A short press evaluates the number; holding an already evaluated result cannot unlock the library. Retype the code. The starter code opens setup/recovery only and never decrypts an existing library.

Install updates into the same app identity/data container. A normal update keeps the library and its keys. If access is lost, recovery requires the matching recovery key. Erase and Start Over is a separately confirmed destructive action; it does not recover forgotten keys or old photos.

## Add photos, videos and files

For photos and videos, open **+ → Photos & Videos**. For a document, open **+ → Import from Files → Import**, select it in Files, review its name and tap **Add to Library**. If the document is online, first download it to a folder you can open in Files.

After successful import, keeping originals is always an option. Removal is offered only after verification:

- Photos uses the system deletion confirmation. Changed, inaccessible or incomplete originals stay. iCloud Photos can synchronize removal across devices.
- Files uses the provider's recoverable Trash operation after confirmation. Unsupported or changed originals stay; there is no permanent-delete fallback. Containing folders are not deleted.
- Failed imports are never included in removal. Folder import skips hidden files, symbolic links and packages.

## Save and check a backup

1. Open **Settings → Backups → Create Backup**.
2. Save the `.arithenbackup` outside Arithen/LiveContainer, such as your own Files folder.
3. Open **Check a Backup**, select that saved file and enter its recovery key. This checks restoration without importing into your library.
4. Wait for your Files provider to finish uploading. A successful local save is not proof of a completed cloud upload.

The new format stores encrypted resources with two authenticated recovery catalogs. It is not an ordinary ZIP. The file and its recovery key are both needed after deleting the app; neither can replace the other. Older `.c84backup` readers remain supported. See [backup design and validation](Docs/BACKUP-DESIGN-2026-11-22.md).

**Connected Folder → Automatic Daily Backup** can save changed libraries while the app is open and unlocked. It keeps seven tracked, checked automatic copies and protects manual/pre-existing copies. It is not a guaranteed background schedule; iOS decides when suspended apps can run. Private backup reminders are on by default and stay inside the unlocked library.

## Import another backup

Open **Settings → Backups → Import Backup** or **+ → From a Backup**. Tap **Import** and choose the archive in Files. Enter its original recovery key and tap **Review Backup**. Review the item count and names. Tap **Add to Library** to merge, or **Cancel Review** to leave the library as it was. A backup selected through **+ → Import from Files** opens the same review.

The current library is preserved. Added items are encrypted under its current key; exact duplicate originals are skipped. Source Never Upload exclusions carry over. Newly created libraries, including setup from backups, receive a new key which must be saved separately. Every older archive still needs the key that belongs to it.

If a new-format backup is damaged, **Recover Intact Files** checks for whole authenticated originals. Re-enter the source key and review the counts before choosing **Import Intact Items**. This is explicitly partial recovery; missing or damaged media cannot be recreated. The source backup stays unchanged. If an intact spare catalog restores the whole library, create a fresh backup afterward.

Removing a copy received by an older version leaves the original in Files. If Files cannot grant access to an online archive, download a local copy and select it from inside Arithen. Use **Connected Folder** to choose a persistent backup location.

## Cloud copies

Open **Settings → Cloud Copies**, choose MEGA or Koofr, and configure manual selection or automatic eligible items. **Never Upload** excludes selected items for that provider. Sign in and start backup. See [the cloud guide](Docs/CLOUD-BACKUP.md).

**iCloud Drive & Files** saves the entire encrypted library, including Recently Deleted. Provider exclusions do not apply to these archives. **Older backups** opens existing Blomp copies for recovery only.

Cloud storage holds separate encrypted objects and versioned catalogs, not one continually overwritten portable file. Keep both objects and catalogs. New uploads are checked before the catalog is published. Previously verified objects can be reused after a size check; **Recheck All Remote Files** checks their bytes again. **Test Cloud Recovery** verifies that a snapshot can restore. An independent portable copy protects against losing access to the cloud account.

## Return an original to Photos

Use **Save to Photos**. Arithen supplies the stored capture date or reads the original EXIF or QuickTime date when available. Select **Date Captured** in Photos to sort by this date. **Recently Added** still shows a newly saved asset.

For Android, select photos and open **Save or Share → Photo Copies with Capture Date → Save Dated Copies to Files**. Transfer the JPEG files to the phone's Pictures folder. These copies include the time offset, omit GPS and turn Live Photos into stills up to 4096 pixels. Keep the originals too. [Export options and limits](Docs/BACKUP-AND-PHOTOS.md).

## Find settings and organize

- Hold a snap to select. Share, Add to Album or Delete; Cancel or deselect all to exit.
- Albums keeps its own navigation, including Recently Deleted. Reselect Albums to return to its home.
- Settings → Appearance offers seven themes. Liquid Glass is standard, with accessibility and older-iOS fallbacks; legacy appearance values remain decodable.
- Settings → Storage shows local storage, largest items and exact duplicates. Nothing is automatically permanently deleted.
- Privacy & Access contains Change Calculator Code and Photo Indexing. Indexing runs locally after import; busy state, Low Power Mode, heat and inactivity defer work.
- Backups contains Create, Import, Check, Connected Folder, Backup Status and private reminders. Backup Help includes recovery-key guidance.
- About shows the current verified test build, **0.14.0 (28)**. [Build and test evidence](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/45500316596/attempts/2)

Native compilation and simulator evidence are recorded in the research report. FlareStore signing, actual cloud accounts and real Files-provider permissions still need validation on the intended installation.
