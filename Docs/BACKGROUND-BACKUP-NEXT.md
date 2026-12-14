# Background backup continuation

> **Historical design notes.** Names, test results and instructions here apply to the earlier revision. See [current status](../PROJECT_STATUS.md) and [setup](../SETUP.md).

Implementation checkpoint: December 2, 2026. Manual continuation is implemented in the development checkout; native and independent-recovery verification for this change is pending. Physical-device and LiveContainer acceptance remain unverified.

## Implemented boundary

- Manual Create Backup, connected-folder save, and explicit Files save read-back use an operation-owned runtime. iOS 26 continuation is permitted only after the actual scheduler launch callback; unsupported or rejected requests remain foreground-only. Requests use the immediate-failure strategy, generic system labels, real progress, and expiration cancellation. Automatic backups retain their existing behavior.
- The main engine and private UI lock when the app backgrounds. A manual export has read-only, immutable metadata and restricted export authority containing a copy of the key. That authority lives only in the active export worker; it cannot unlock or mutate the repository. It is released before the model receives the completed encrypted archive. This deliberately extends the worker's key lifetime while retaining immediate UI/engine locking. No key is persisted, and file protection remains Complete; screen lock may therefore prevent completion and must be tested on a device.
- The worker copies ciphertext in cancellable chunks into a unique owned directory, authenticates the copies, then uses the existing archive format. The mutation gate stays held until writers drain. Disk budgeting includes three copies and the existing reserve. Cancellation/failure cleans only owned staging files.
- A ready encrypted archive can survive a background lock in memory, without a success receipt. The next successful authentication must identify the same library before a new picker request is issued. Old picker callbacks cannot consume or delete the replacement request. Explicit Lock discards retained files and cancels work.
- Connected-folder and Files receipts are recorded only after read-back while the same operation still owns the library gate. Files security-scoped access survives until verification drains. A failed read-back preserves the provider's copy. Process termination is not resumable; existing startup temporary-file cleanup removes orphaned staging.

## Verification being run

Dismissal-fix source `fa3ddd625c6bdca17d8b759759e3bff643741f60`, [run 46935465631](https://github.com/N3moStudio/Calc84/actions/runs/46935465631), passed core/recovery, native compilation and all 23 backup/grid native tests, but failed the UI journey before backgrounding: the archive was ready without an accessible Save picker. Results were exported around 10:34 a.m. Pacific on December 2. The follow-up drives presentation from visible-screen state and pending request identity together in a view task; it preserves the failing assertion for the rerun. The same rerun covers the user-confirmed removal of incoming Share -> Calc84 while retaining backup/ordinary Files pickers and pre-existing staged copies.

Worker/copy checkpoint: `ee6e555ab90af385a636bb0cf49b2988cee7a9b3`, [QA run 46934261836](https://github.com/N3moStudio/Calc84/actions/runs/46934261836), passed core/recovery, native compilation and all 24 selected simulator tests with zero failures/skips, completing December 2 around 10:15 a.m. Pacific. Its scope is the broader setup/library/backup/Files UI journey plus backup/grid native tests. The preceding `8a4e405` run passed 23 selected simulator tests at approximately 10:05 a.m. Pacific; it predates the cancellable provider-copy follow-up. Neither result includes the final dismissal fix described next.

Further review found that `PrivateSpaceView` closes itself when `unlocked` changes, and its parent callback was calling explicit Lock again. The parent now only dismisses; explicit actions still lock, and the full-screen dismissal preserves a background operation. The UI suite now exercises Home, calculator-only foreground return, same-library authentication, automatic re-offer in Backups, cancellation, and explicit Lock. `[background-qa]` selects this focused real-UI journey while retaining the backup/grid native suites; the broader setup journey also calls the same regression helper.

The connected-folder path now reports separate saving/read-back stages and copies in bounded, cancellable chunks with exclusive destination creation. It reuses the prepared archive digest, removes only its own incomplete copy, and keeps the mutation gate until file/provider work returns. A stalled provider or blocked OS file operation may still delay cancellation; the gate is not released early.

Core tests cover post-lock exact recovery, cancellation at each export stage, ciphertext corruption, existing destination protection, and locked/damaged metadata rejection. The independent Python recovery fixture now comes from this new export path. Native tests cover granted/rejected runtime, explicit lock, expiration, authenticated re-offer, obsolete callbacks, provider failure, and built-app identifier declarations. Runtime tests control the OS grant at its protocol boundary; they do not establish actual device scheduling, screen-lock, or LiveContainer support.

The original investigation follows for context.

## Original behavior before this change

Leaving the Backups settings page does not cancel preparation. Entering the background calls `VaultModel.lock()` from `CalculatorView`. Lock cancels preparation, read-back verification and connected-folder work; clears private UI state; changes the generation; and queues `VaultEngine.lock()`. The repository then drops its key, header and manifest.

`VaultRepository.exportBackup` authenticates the committed index and each media resource before preparing and writing the archive. It runs on the engine actor. Removing cancellation from `lock()` alone would leave a long-running operation holding the engine and key while the lock waits. Existing generation guards would also discard its result. That is not a complete implementation of background continuation.

## Platform constraints

Apple's [long-running task documentation](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados) describes `BGContinuedProcessingTask` for work explicitly started in the foreground. It provides system-visible progress and cancellation. Requests can queue or fail if they cannot start immediately; expiration must stop the work, and completion must be reported.

Apple's [WWDC25 explanation](https://developer.apple.com/videos/play/wwdc2025/227/) distinguishes these user-triggered operations from automatic maintenance, backups and syncing. A saved preference alone is not a new explicit action. The short UIKit background-task allowance is useful for cleanup, not a promise that a large archive will finish.

Application inference: a tap on Create Backup or Back Up to Connected Folder is a candidate for continued processing on iOS 26. Existing automatic backups need a separate scheduling design. Physical-device and LiveContainer support must be measured; simulator success does not establish either.

## Proposed implementation boundary

1. Introduce an owned backup operation with request ID, library ID, progress, cancellation and final cleanup. Keep its lifetime independent of the settings sheet and UI session generation.
2. Separate UI locking from the operation's limited authority. Never reopen the library to publish a completion. Choose and document whether authentication must finish before background continuation, or whether an explicitly authorized worker may temporarily retain a restricted key. Do not silently change key lifetime.
3. Bind the operation to a consistent snapshot of encrypted resources. A dictionary of mutable file URLs is not an immutable snapshot. Prevent removal/replacement races or use owned copies, and account for disk overhead before work begins.
4. Register the iOS 26 task, progress and expiration handling. Use generic system-visible labels without item names or private library details. On unsupported systems or rejected submission, give an accurate foreground-only outcome.
5. Keep Files destination selection in the foreground. A prepared archive can await the next authenticated session; preparation must never count as a verified saved backup. Retain security-scoped access through provider read-back, and never remove a provider's existing copy during cancellation.
6. Cancel and drain on explicit cancellation, expiration, erase or library replacement. Discard stale completion against its library/request identity. Clean only operation-owned temporary files after writers stop.

## Required evidence

Cover backgrounding during authentication, assembly, hashing and destination verification; system expiration/cancel; lock/unlock during completion; cancel then retry; erase/replacement attempts; rejected scheduling; provider failure; and process termination. Verify recovered bytes, unchanged originals, no false success receipt, no unlocked UI or private system-progress text, and no abandoned partial archive. Run the existing independent recovery suite after any archive-path change.

Device acceptance additionally needs a long archive on the user's installation method, screen lock, low-storage behavior and the actual Files provider. Do not report background backup support as delivered until that boundary and evidence are recorded.
