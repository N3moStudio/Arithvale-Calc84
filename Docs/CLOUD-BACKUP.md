# Your cloud, your choices

Open **Settings → Cloud Copies → MEGA or Koofr**. The two providers have
independent selections, automatic settings, and Never Upload lists.

After signing in, review the upload mode, selected items and **Never Upload**
list. Tap **Allow Backups** and check the account address and item count.
Automatic backup can start as soon as you confirm. Manual mode waits for
**Back Up**. Cancel keeps uploads paused and leaves recovery available.
Approvals stay in the device Keychain for this sign-in and library. Sign in
again, switch libraries, or upgrade from an older connection without an
approval and you will be asked to confirm before uploading.

| Mode | Included in the next backup |
| --- | --- |
| Manual selection (default) | Only items you chose, excluding blocked items |
| Automatic · all eligible | All active items, including new imports, excluding blocked items |
| Never Upload | Always excluded for that provider, in either mode |

In manual mode, tap **Choose Items**, select or drag across thumbnails, and tap
**Save**. Then tap **Back Up to…**. Choosing items alone does not start a manual
upload. Automatic mode queues a backup after changes while the app stays open and
unlocked. After approval, automatic jobs also run on the next unlock or change.
Cellular data is enabled by default for new preferences and
an existing explicit opt-out is preserved. Turn it off under Cloud Copies for Wi-Fi only.

**Never Upload** uses the same selection grid. Checked items are blocked. Blocking
removes them from manual selection. Unblocking in automatic mode makes them
eligible again; in manual mode they must be selected again. Choices take effect
on Save. Controls are disabled during a transfer—pause it before changing them.

Manage these choices in each provider's Choose Items and Never Upload screens. Newly imported duplicate
copies have new identities; a block applies to the existing library item, not to
all future files with similar content or names.

## What leaves the phone

The cloud stores separate encrypted objects and recovery catalogs, rather than
one portable `.arithenbackup` file. [Archive formats, restored dates and safeguards](BACKUP-AND-PHOTOS.md).

Only eligible originals and their own thumbnails/Live Photo companions go into a
provider’s snapshot. Its encrypted catalog excludes other items’ filenames,
metadata, and selection rules. Recently Deleted is excluded from new cloud
snapshots. The cloud service can observe object sizes, counts, and transfer times.

The app verifies new encrypted objects by downloading them again and publishes
the recovery catalog last. Completed objects can be reused after interruption.
**Recheck All Remote Files** checks the current eligible set again. The status
records the last completed selection; it is not continuous remote monitoring.

**Blocking or deleting locally never purges older cloud backups.** Old catalogs
and encrypted objects remain in your account, including completed objects from
an interrupted upload. To remove old copies, manage them in the provider directly;
deleting shared objects may break older snapshots. Files backups always remain
full snapshots and are independent of MEGA/Koofr exclusions.

## Connect an account

- **MEGA** uses the official SDK 10.20.0. Supply your own developer app key from [MEGA](https://mega.nz/sdk), your sign-in, and a two-factor code if required. Never enter a recovery key in the app key field. The session stays in the device Keychain. Transfer allowances can delay upload verification or recovery.
- **Koofr** uses [WebDAV](https://koofr.eu/help/koofr_with_webdav/how-do-i-connect-a-service-to-koofr-through-webdav/) over HTTPS. Enter your email and generate an [app password for Arithen](https://koofr.eu/help/linking-koofr-with-desktops/how-to-generate-an-application-specific-password-in-koofr/). Koofr starts in manual mode with no items selected. Sign in to Koofr periodically and watch for [inactivity notices](https://koofr.eu/help/privacy-and-safety-on-koofr/i-received-an-email-your-account-will-be-removed-due-to-inactivity-what-does-it-mean/).
- **iCloud Drive & Files** connects a private folder for full encrypted archives. Google Drive and OneDrive can also appear in [Files](https://support.apple.com/en-us/102238) after you install their apps and sign in. Some providers allow single-file saves only. Use **Backups → Create Backup** in that case. Files can read a cached copy before remote upload finishes. Open the copy on another device and use **Check a Backup** to verify recovery.
- **Older backups → Recover from Blomp** retains read-only access to old catalogs. New manual and automatic uploads are disabled. Previous choices never transfer to another provider. If the Blomp endpoint fails certificate validation, use an independently downloaded copy with the offline recovery tool. Do not bypass certificate errors.

See [how to test encrypted transfers](CLOUD-TESTS.md) with a dedicated account.

The IPA contains no shared credentials or developer recovery key. Connecting the
same provider to another account resets local upload receipts and approval. Provider choices
belong to the encrypted library; disconnecting does not erase the choices or
remote backups. No storage quotas are pooled and there is no two-way phone sync.

## Recovery

**Test Cloud Recovery** downloads and authenticates a snapshot without replacing
your library. New-library setup requires an empty installation, the source
recovery key, and saving/confirming a new destination recovery key. A selected-items
snapshot supplies only its selected items. These are re-encrypted under
the new destination key; future exports require that new key. Existing libraries
are never rotated by updating. New cloud/Files setup starts manual/empty for
uploads and preserves source Never Upload blocks. Old archives retain their keys.

The included offline recovery tool also accepts `.c84cloud` catalogs after you
download the complete provider folder with both `objects/` and `snapshots/` intact.
See [the recovery commands](BUILDING.md#recover-without-the-app).
