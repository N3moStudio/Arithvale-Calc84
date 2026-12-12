# Restoring memories and keeping their dates

## Choose how to save the photo

| Destination | Choose in Save or Share | What happens to the capture time |
| --- | --- | --- |
| iPhone Photos | **Save to Photos** | Arithen sets the Photos asset's creation date. Live Photos retain their paired video. |
| Android gallery or another photo app | **Photo Copies with Capture Date → Save Dated Copies to Files** or **Share Dated Copies** | Each new JPEG still contains the date, UTC offset and milliseconds. This works even if copying resets the file timestamps. |
| Original-quality files | **Save Originals to Files** or **Share / AirDrop Originals** | Original bytes and embedded camera tags stay intact. Arithen sets available filesystem dates on the staged files, including the Live Photo video. A receiving app can change those file dates. |
| Sharing without date or location | **Share Photo Copies without Metadata** | New JPEG stills omit the original date and GPS. |

Arithen uses the saved capture time, including adjustments made in Photos before import.
If it is missing, Arithen looks for the original image or video metadata. Restoring an
exact duplicate can fill a missing date while preserving a date already set in the library.
Files with no recoverable date cannot have their original time reconstructed. The dated
export stops before sharing if a selected photo has no known date.

For Android, select still photos or Live Photos together. Choose dated copies,
then transfer them as files to **Pictures** or **DCIM**. A messaging app that
recompresses photos may discard their dates. Open the details of a transferred
picture and check the capture date. The receiving gallery controls how it sorts
and displays time zones.

Dated copies are re-encoded JPEG stills up to 4096 pixels on the longest edge.
They contain no GPS tags. They use a valid original EXIF offset when available
and otherwise express the known instant in UTC. If only a camera clock reading
exists without an offset, its original time zone is unknown. Arithen interprets
that reading in local time when reading the file. Android documents the
[date and offset tags used by MediaStore](https://developer.android.com/reference/android/provider/MediaStore.MediaColumns#DATE_TAKEN).
Keep the originals for full resolution, motion, camera metadata and video.

The independent recovery tool keeps original bytes and writes the capture time in
`metadata.json` as `captureDateUTC` and `captureDateUnixMs`. Both are null if the
archive has no recorded capture date. `addedDateUTC` gives the Arithen import time.
The tool uses that as the filesystem timestamp only if no capture date is available.
The JSON file can contain private metadata. Keep it separate from public shares.

Photos creates a new asset when saving a copy. **Date Captured** ordering places it according to its original date; **Recently Added** ordering still treats it as newly saved. The original Photos asset identifier, Recently Added position and membership in Photos albums are not restored. See [Apple's sorting guide](https://support.apple.com/en-ie/guide/iphone/iph2e66e2f2c/ios).

Saved coordinates are retained. New Files imports can read embedded GPS. Missing stored GPS is not explicitly filled during Save to Photos because old manifests cannot distinguish missing metadata from a location the user removed. Original bytes can themselves contain GPS that Photos interprets. **Share Photo Copies without Metadata** intentionally removes metadata and is a different route from Save to Photos; other receiving apps control their own import behavior.

## A file backup and a cloud backup are different

| Backup | Stored form |
| --- | --- |
| Files / connected folder | One portable `.arithenbackup` snapshot containing two authenticated catalogs and encrypted resources, including Recently Deleted |
| MEGA / Koofr | Separate encrypted objects plus versioned recovery catalogs, limited to that provider's eligible items. Blomp remains available for recovery only. |

The new portable backup is an indexed `ARITHB03` archive, **not an ordinary ZIP**. It packages encrypted data for convenient copying; the extension is not its security mechanism. Resources use authenticated AES-GCM records, and each snapshot has a separate HKDF-derived catalog key. Either authenticated catalog can recover from damage to the other. Old `C84B0001` and `C84B0002` readers remain available.

Cloud uploads reuse previously verified unchanged objects. New objects are downloaded and checked before the final recovery catalog is published; restoring authenticates the encrypted contents with the recovery key. Previously verified objects can be reused after a size check, so a completed status is not continuous monitoring of remote storage. **Recheck All Remote Files** performs a fresh readback check. Phone deletions do not purge old cloud snapshots.

Cloud catalogs contain an encrypted private index and a visible inventory of opaque object identifiers, lengths and hashes. Providers can see transfer sizes/counts/times, but do not receive plaintext photos or the Arithen recovery key. Both the `objects/` and `snapshots/` folders are needed for cloud recovery; one catalog alone is not a complete copy.

## Reliability safeguards

- Keep an independent portable backup outside the app as well as a cloud copy; losing access to one destination should not remove the only recoverable copy.
- Keep the matching recovery key separately. Updating the app does not rotate an existing vault's key. Importing into a new vault uses that vault's key for future backups; older archives still need their original key.
- Use **Check a Backup** or **Test Cloud Recovery** to authenticate a saved copy without replacing the current library. A successful copied-file check and an authenticated recovery check are different evidence.
- Automatic connected-folder backups retain seven checked automatic copies, protect manual/pre-existing files and retain extra copies if pruning cannot be verified. They run while the app is open and unlocked; iOS does not guarantee a daily background run.

The user authorized a replacement portable format after the initial reliability pass. It adds catalog redundancy and explicitly confirmed intact-file recovery while retaining established encryption primitives. A damaged media resource still cannot be recreated from missing bytes. Read the [research, new format and validation limits](BACKUP-DESIGN-2026-11-22.md).
