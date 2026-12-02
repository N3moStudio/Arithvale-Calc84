# Background backup continuation

Research checkpoint: December 2, 2026. This is a proposed follow-up, not implemented behavior. Source reviewed: 78e79d1.

## Current behavior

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
