# Calc84

Calc84 combines a scientific calculator with a local encrypted library for photos, videos and files. It runs on iOS 17 or later. The calculator works offline. Optional cloud backups use your MEGA or Koofr account.

**0.16.0 (32) is a review candidate.** This branch is for public simulator testing with synthetic data. The installable IPA is private. Older releases have different names and capabilities. No public download is offered for this build.

## Find the right control

| Task | Where to go |
| --- | --- |
| Correct a calculation | Select digits in the display and enter their replacement. Open History to reuse a result. |
| Change the look | Open **Make it yours** in Settings. Choose one of seven themes. Bloom is the default. |
| Organize your library | Select items to add albums and tags. Browse Smart Albums or jump to a month and year. |
| Correct a capture date | Open item details and choose **Edit Date & Location**. Save to Photos uses the saved date when available. The original file keeps its embedded tags. |
| Bring in files | In Library, tap **+ → Import from Files → Import**, review the selection and tap **Add to Library**. |
| Check an archive | Open **Settings → Backups → Check a Backup**. Use the key originally saved for that archive. |
| Review protection | **Backups → Backup Status** shows checked, pending, failed and unprotected items. Enable the optional cloud check before deleting imported Photos originals here. |
| Restore selected items | Under **Cloud Copies**, choose the provider, then **Restore Items or Test Recovery**. Choose a snapshot and verify its key. |
| Move to another iPhone | **Backups → Transfer to iPhone** prepares a full encrypted archive for the share sheet. Use AirDrop and transfer the key separately. |
| Review storage | Open **Largest Items** or **Storage Optimizer**. Estimate remaining space and review exact copies before choosing what to remove. |
| Review privacy and notices | Open **Settings → About** in the unlocked library. |

See [setup and recovery](SETUP.md), [the source map](Docs/PROJECT-MAP.md), [design notes](DESIGN.md) and [the feature map](Docs/SETTINGS-FEATURE-MAP.md).

## Know what leaves your phone

| Destination | Contents |
| --- | --- |
| Local library | Encrypted originals and metadata in app storage |
| Files, a connected folder or an iPhone transfer | One full encrypted archive, including Recently Deleted and items excluded from cloud uploads |
| MEGA or Koofr | Encrypted objects and a recovery catalog for that account's eligible items only |
| Photos and file exports | Ordinary copies that may include dates and GPS. Use a metadata-free copy when needed. |

Each provider starts with an empty manual selection. Check the account, review exclusions and approve it before uploading. **Never Upload** blocks future uploads for those item identities. It cannot remove earlier backups or detect every reimported copy. Automatic jobs require the app to be open and unlocked. Cloud backups are one-way snapshots.

A checked save to Files can still be local to the phone. Verify recovery from an independent copy before uninstalling, changing signing identity or deleting originals. For an upgrade, keep the same app identity and data container. [Learn how dates and formats work](Docs/BACKUP-AND-PHOTOS.md) and [review security limits](SECURITY.md).

## Build and test

Use [the build guide](Docs/BUILDING.md) and [phone checks](DEVICE-CHECKS.md). Native testing, a private device build, package inspection, real provider transfers and phone acceptance are separate checks. [Test status](PROJECT_STATUS.md) distinguishes the previous revision's evidence from the candidate. Use synthetic media only in GitHub testing.

[Report an issue](https://github.com/N3moStudio/Calc84/issues) without attaching personal media, private logs, archives, keys or passwords. See [changes](CHANGELOG.md) and [contributing](CONTRIBUTING.md).

## Source and credit

Calc84 is **source-available**. Under the [Calc84 Source License 1.0](LICENSE), you may use, study, edit, fork and redistribute covered work for free. Keep the license, notices and credits. You cannot sell it or charge for access, including modified copies, subscriptions and paid bundles. Suggested credit is **“Based on Calc84 by N3mo Studio.”**

Material released under [MIT through ad8af8d](Docs/LEGACY-MIT-LICENSE.txt) retains its MIT permissions, including commercial redistribution with the required notices. Website materials, brand artwork, Native Settings Kit and third-party components have separate terms. See [credits and scope](NOTICE.md).
