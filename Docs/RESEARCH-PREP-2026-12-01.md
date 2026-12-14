# Calc84 research and fix plan

> **Historical design notes.** Names, test results and instructions here apply to the earlier revision. See [current status](../PROJECT_STATUS.md) and [setup](../SETUP.md).

Prepared December 1, 2026, Pacific time. This document records the research and preparation requested after seven phone screenshots were supplied.

The review used the current working files in Calc84, the seven screenshots, the project’s design and settings guidance, available prior Calc84 requests, and Apple documentation. The most immediate work concerns import feedback, destructive confirmations, and backup progress. The user clarified that the original starter code should be available as an optional backup unlock code, configurable inside the unlocked private menu.

The starting commit is `dc3f643ba3a1fe73e79027089d7242ae73f64e20` on local `main`. Existing edits include calculator, navigation, media, picker, settings, recovery, workflow, and test work. The source differs from the previously tested QA commit `9770e7ef90af618783c5ef4523eda1792b91a44e`. The older handoff’s description of four local edits has become stale. The installed build shown in the screenshots is unknown.

The work completed in this pass is source inspection, research, proposed wording, implementation planning, and test planning. Native execution and physical-device reproduction remain pending.

**Screenshot coverage**

| Screenshot | Evidence supplied |
| --- | --- |
| 1 | Erase Library confirmation appears as a popover over the form while the keyboard remains visible. The visible popover contains one destructive button. |
| 2 | Import is processing item 202 of 250 while the header shows 200 Snaps. The grid contains blank areas and very large document or film placeholders. |
| 3 | Completion reports 250 Snaps imported and offers deletion of 247 verified originals. A backup reminder appears behind the completion card. |
| 4 | The system Photos deletion prompt appears above a plain calculator-like background showing 0. |
| 5–7 | Backups shows repeated destination and storage explanations, disabled actions, and a preparation spinner. Screenshot 5 circles the explanatory text. Screenshot 7 shows the lower settings and help links. |

These still images establish visible states. Timing, a persistent stall, the outcome after confirming or denying deletion, and the exact reason for the three retained originals require runtime evidence.

**Prioritized findings and proposed fixes**

P1 indicates work to prioritize before another phone acceptance pass. P2 covers clarity and polish that can follow the operation work. Each entry states the evidence level.

1. **P1 — Make the final erase decision easy to cancel.** Screenshot 1 shows a popover without a visible Cancel button and an active keyboard. `EraseLibraryView.swift`, lines 8–29, already supplies a Cancel action to `confirmationDialog`, but it has no focus state to dismiss the keyboard. SwiftUI can render a confirmation dialog as a popover in a regular size class and omit the displayed dismiss action. The screenshot’s effective size class and host need recording. For this binary, irreversible choice, use a native alert with explicit Cancel and Erase Library actions, dismiss field focus before presenting it, and retain the typed ERASE requirement. Confirm that Cancel returns to the form, tapping outside never erases, and repeated taps produce one operation. [SwiftUI confirmation dialog behavior](https://developer.apple.com/documentation/swiftui/view/confirmationdialog(_:ispresented:titlevisibility:actions:)-46zbb) · [Apple alert guidance](https://developer.apple.com/design/human-interface-guidelines/alerts)

2. **P1 — Correct the erase description and simplify the flow.** The page mentions photos, videos, and albums, while the final message says only photos. Calc84 also stores ordinary files. `EraseLibraryView` and `VaultModel.eraseLockedLibrary` define this flow. Use the complete item scope consistently, and describe the new-library setup once. Review the scope of the app’s stored library, external backups, and Photos originals in the confirmation wording. Keep the exact library identity check and locked-library operation gate. Exercise erasure only with a disposable library containing a photo, a video, an ordinary file, and an album.

3. **P1 — Give loading placeholders their own size.** The oversized symbols in screenshot 2 have a direct source explanation. `MemoryCell` in `MemoryGrid.swift`, lines 414–474, uses a full-cell `UIImageView` with `scaleAspectFill`, then assigns a document or film symbol to that same view. Present a small, centered symbol or quiet loading surface inside the existing cell geometry. Use the item’s content type to distinguish photos, videos, and ordinary files. Represent a failed preview explicitly and provide a retry path where appropriate. Check first load, a missing thumbnail, a large photo, a movie, fast scrolling, cell reuse, and theme changes.

4. **P1 — Measure and reduce thumbnail disruption during import.** The blank previews are visible, but their duration and cause remain unmeasured. `VaultModel.importPhotos`, lines 384–440, already generates thumbnails and publishes imported items at roughly quarter-second intervals. `MemoryGrid.update`, lines 133–170, reloads the entire collection when its content revision changes. Reuse clears and cancels cell tasks. Thumbnail reads and import writes also use the same `VaultEngine` actor. These are plausible contributors to repeated loading and delayed previews. Capture import timing, the first visible thumbnail, cell task cancellations, and actor wait time. Then choose the smallest change, such as retaining work by item identity or applying targeted collection updates. Keep decoded-image memory bounded. [Apple collection-view performance guidance](https://developer.apple.com/documentation/Foundation/improving-performance-and-stability-when-accessing-the-file-system)

5. **P2 — Explain the different import counters.** Screenshot 2’s 200 and 202 measure different things. The header uses published library contents, while the progress text describes the selection currently being processed. A short publication delay is possible, and failed selections also affect the relationship. Use “Importing 202 of 250…” for the current position and reserve the completion result for actual successes. If failures occur, show separate imported and failed counts. Verify cancellation halfway through, retrying remaining selections, and a mixture of successful and failed imports.

6. **P1 — Explain why 250 imported items produce 247 deletion candidates.** `PhotoImportReview` has imported and requested counts, a deduplicated original count, and an unused `keptCount`. `MediaBridge.prepare`, lines 39–83, records an original only when it can identify an eligible source and the selected resource set meets its checks. Edited resource sets, access limits, provider fallback, and source capabilities can affect eligibility. The actual three items in the screenshot cannot be identified from the image. Track a reason when each item is prepared and report retained originals alongside deletion candidates. Count import outcomes and unique Photos assets explicitly, including repeated identifiers. A proposed summary is “250 items imported. 247 originals can be removed from Photos.” Follow it with an explanation of retained items derived from actual eligibility records.

7. **P1 — Make the deletion choice and verification stage clearer.** In screenshot 3, Delete Originals receives the strongest filled-button treatment. `PhotoImportReviewView` applies `ImportButtonStyle`, and that shared style ignores the button’s destructive role. Add an appropriate destructive appearance at this call site or make the shared style respect its role after auditing other callers. Keep Originals should be easy to find. Include the count in the deletion action. The current code rechecks committed copies in `VaultModel.deleteImportedOriginals` and `VaultRepository.verifyImportedCopies` after the tap, so the word “verified” currently appears ahead of that final check. Explain the checking stage accurately and then retain PhotoKit’s system confirmation. Test denied deletion, changed sources, damaged stored resources, and permission changes. [Apple button guidance](https://developer.apple.com/design/human-interface-guidelines/buttons) · [PhotoKit change requests](https://developer.apple.com/documentation/photos/phphotolibrary/performchanges(_:completionhandler:))

8. **P1 investigation — Verify the privacy cover’s return behavior.** Screenshot 4 closely matches `PrivacyDelegate.cover` in `Calc84App.swift`, lines 35–70. It creates a separate window with a 0 label when the app resigns active status and removes it when activity returns. `CalculatorView`, lines 170–175, performs the actual lock on background entry. Apple documents that system alerts can temporarily deactivate a scene. This explains a plausible path to the screenshot. Record lifecycle events and operation identity on the same iOS version and installation method, then test both Delete and Don’t Allow. The library should resume correctly after a temporary interruption. Actual backgrounding must continue to lock private content. A visual redesign of the privacy cover should follow reproduction and a product decision about the disguise. [Apple scene lifecycle documentation](https://developer.apple.com/documentation/uikit/uiscene/willdeactivatenotification)

9. **P1 — Expose meaningful backup stages.** Screenshots 5–7 show one indefinite preparation message. `VaultModel.prepareBackupForFiles`, lines 655–681, uses that message across resource verification, archive creation, and a full archive digest. `VaultRepository.exportBackup`, lines 493–510, authenticates the committed index and resources before preparing and writing the archive. `Calc84BackupArchive.prepare` and `write` perform additional streamed reads. Add progress reporting through these existing operations, with stages such as Checking items, Creating backup, Checking backup, Choosing destination, and Checking saved copy. Use actual byte or resource progress where available. Measure durations before optimizing repeated work. The screenshots provide no evidence of a permanent stall. [Apple progress guidance](https://developer.apple.com/design/human-interface-guidelines/progress-indicators)

10. **P1 — Give backup cancellation an explicit action and lifetime.** `BackupSettingsView` owns its preparation task and cancels it on disappearance when an export has not been prepared. `BackupActivitySection` displays status and a spinner without a Cancel button. Meanwhile, the archive digest in `prepareBackupForFiles` runs in a detached task without forwarding cancellation to that task. Plan an explicit Cancel Backup action, propagate cancellation through the currently running worker, and retain the operation gate until cleanup completes. Decide how Done and navigation into Backup Status or Help behave during preparation. Verify that moving to a detail page cannot accidentally cancel work or later present a save picker from an abandoned screen. These navigation outcomes require native reproduction.

11. **P2 — Shorten the circled backup text.** `BackupSettingsView`, lines 98–102, combines destination advice with `StorageEstimateView`, which adds three more explanatory statements. Keep one short destination hint near Create Backup and a compact estimate. Put the longer working-space explanation in Space Details, and LiveContainer-specific guidance in the existing Backup Help route. The on-screen 8.43 GB is an estimate of required local space, while 125.8 GB is available phone capacity. Label both accurately and keep a low-space error beside the action. The current estimate and operation preflight both use twice the summed resource bytes plus the storage reserve. Preserve their agreement while simplifying presentation. [Apple writing guidance](https://developer.apple.com/design/human-interface-guidelines/writing)

12. **P2 — Scope backup feedback to backup operations.** `BackupActivitySection` renders the global `vault.status`, `vault.busy`, and `vault.message`. Those fields also carry import and source-deletion results. Opening Backups after another operation can therefore display unrelated feedback. Use an operation identity and relevant status for the Backups screen, with completion state retained long enough to read. Verify entering Backups immediately after importing, deleting originals, changing the calculator code, and completing a previous backup.

13. **P2 — Use consistent action names in help and errors.** `VaultModel.finishBackupExport`, lines 696–710, directs people to “Test a Backup”, while the reachable action is “Check a Backup”. Change that instruction to the actual destination and add a direct route where the presentation owner supports it. Review the corresponding setup, recovery, Files import, cloud, and preview errors for the same problem. Use Library consistently in general UI and reserve implementation terms for details that help the person act. Keep recovery keys and calculator codes distinctly labeled.

14. **P2 — Sequence the import result and backup reminder.** Screenshot 3 shows a reminder behind the import completion card. `BackupReminderView` checks that the vault is idle, but it does not check whether a photo or file import review is open. Defer reminder presentation until the review has closed. Verify the reminder still appears when due afterward and that its existing dismissal preference persists.

**Proposed wording and placement**

These strings are drafts for implementation. Counts, filenames, and storage amounts must come from the corresponding operation.

| Surface | Proposed wording | Placement or condition |
| --- | --- | --- |
| Erase alert title | Erase this library? | Final native confirmation |
| Erase alert message | Permanently delete this library’s photos, videos, files and albums. This cannot be undone. | Final confirmation after ERASE entry |
| Erase actions | Cancel / Erase Library | Both visible |
| Import progress | Importing 202 of 250… | One compact progress region |
| Import completion | 250 items imported | Completion title |
| Eligible originals | 247 originals can be removed from Photos. | Completion detail using actual eligibility |
| Retained originals | 3 items have originals that will stay in Photos. | Show only when backed by per-item outcomes, with a concise reason or Details action |
| Source-removal actions | Keep Originals / Delete 247 Originals | Counted destructive action and clear keep action |
| Source-removal consequence | Deleting from Photos also deletes from devices using iCloud Photos. | Beside the choice |
| Backup destination | Save to a separate folder in Files. | Beside Create Backup |
| Backup space | About 8.43 GB temporary space needed | Compact summary, calculated dynamically |
| Available space | 125.8 GB available | Secondary value, calculated dynamically |
| Backup details | Space Details | Disclosure beside the estimate |
| Backup stage | Checking items… / Creating backup… / Checking backup… | One stable progress region, with measured counts or bytes |
| Backup cancellation | Cancel Backup / Cancelling… | Available during cancellable preparation |
| Provider save needing verification | Files reported a save. Open Check a Backup to confirm the file. | Actionable result with the filename |

The Photos system prompt is supplied by iOS. The app can improve the lead-in and its own state transitions. Apple describes deletion across devices using iCloud Photos and the Recently Deleted recovery period. The app should avoid a blanket recovery guarantee, since account conditions can affect recovery. [Apple Photos deletion guidance](https://support.apple.com/en-lamr/104967) · [Apple iCloud storage guidance](https://support.apple.com/en-us/108922)

**Where the settings belong**

| Need | Proposed home | Preparation decision |
| --- | --- | --- |
| Change the personal calculator unlock code | Settings → Privacy & Access → Change Calculator Code | The route already exists. Reuse it. |
| Keep the original code as a backup unlock option | Setup choice, then Settings → Privacy & Access → Use Original Code as Backup | When enabled, the original starter code also unlocks the library. Users can disable or re-enable it from the unlocked private menu. |
| Understand the space estimate | Backups → Space Details | Keep the small estimate close to Create Backup. |
| LiveContainer or provider instructions | Backups → Backup Help, with relevant error links | Show host-specific instructions when applicable. |
| Connected-folder automation | Backups → Connected Folder | Keep folder connection and automatic-backup choices together. |
| Backup reminder preference | Backups → Backup Reminders | Existing route and saved preference remain the basis. |
| Preview failures, import results, and cancellation | The affected screen | Provide the action where the problem occurs. |

Apple recommends keeping task-specific choices near the task and limiting the number of general settings. That supports local controls for import, backup details, and recovery choices. [Apple settings guidance](https://developer.apple.com/design/human-interface-guidelines/settings)

**Optional original code for backup access**

The user clarified that people should be able to keep the original code as a backup way to open the library if they forget their chosen calculator code, and turn that option off inside the unlocked private menu. This plan interprets the original code as the existing starter code `160160`.

Present the choice alongside personal-code setup. Place the later toggle under Settings → Privacy & Access, immediately below Change Calculator Code, with the label “Use Original Code as Backup”. Proposed helper text is “Use 160160 and hold = if you forget your calculator code. Anyone who knows this code can open your library while this is on.” A concise explanation must accompany the choice because the starter code is shared and documented.

When enabled, either the personal code or the starter code followed by the existing hold-Equals gesture can unlock this installation. When disabled, starter-code entry follows the existing recovery flow, which requires the recovery key before granting access. Changing the personal code should retain the user's explicit backup-code choice. The toggle belongs inside the unlocked library so a locked visitor cannot enable it.

The implementation needs coordinated changes in `DeviceAccess`, `VaultModel.enter`, setup enrollment, and `PrivacyAccessView`. Current `VaultModel.enter` sends starter-code entry to recovery before normal credential verification. Route the new option through the credential owner and the existing operation, session, and direct-entry checks. Persist the choice with the installation's protected access record and associate it with the library identity. Older access records need a decodable missing-value policy. The proposed migration keeps their current recovery behavior until the owner explicitly enables backup-code access. New setup should ask for the choice explicitly.

Using the backup code should lead to the usual unlocked library, where Change Calculator Code can offer an authenticated way to set a replacement if the personal code was forgotten. Its current handler requires the old personal code, so implementation must account for this recovery use case. Bind replacement authority to the authenticated session and clear it when the library locks.

Verify enabled and disabled entry, personal-code changes, replacing a forgotten personal code after backup entry, toggle persistence, older records, failed Keychain writes, app backgrounding, and fresh-library identity. A failed preference save must leave the displayed toggle aligned with the saved record. Reinstallation or importing an archive still follows the backup-and-recovery-key setup flow. The backup code is a local access option and requires an existing enrolled installation.

**Earlier Calc84 work to carry forward**

| Earlier topic | Current source evidence | Remaining preparation or acceptance |
| --- | --- | --- |
| Middle-of-expression editing and ordinary calculator behavior | `CalculatorView` has a native `UITextView` entry bridge, selection handling, and caret-aware operations in existing local edits. | Check insertion, range replacement, deletion at the caret, long expressions, repeated 6 taps, AC, and calculated values. Authentication must still depend on direct code entry. |
| Editing and copying history | Existing local code adds Edit Expression and Copy Result, and stores mode information with each calculation. `CalculatorHistoryJourney.swift` contains targeted scenarios. | Run the relevant native journey later. Confirm copying preserves the current draft and editing a calculation restores its original degree/radian mode. Apple Calculator provides a useful reference for reload and copy actions. [Apple Calculator history](https://support.apple.com/guide/iphone/see-previous-calculations-iph14c31d991/26/ios/26) |
| Library, Albums, and Search glass movement | Current `LibraryView` uses a shared native `TabView`. Older handoff discussion about separate custom docks describes earlier source. | Record actual transitions, rapid taps, selected-tab visibility, album-path preservation, reselect-to-root, and Reduce Motion. Compare the recording with the requested pill behavior before choosing further changes. |
| Finding items without albums | Local edits add `LibraryQuery.notInAnAlbum` and a filter, with `LibraryContentStoreTests.swift`. | Verify modern and legacy album metadata, deleted/internal resources, search, counts, and navigation. |
| Exact duplicates and Keep One Copy | `LibraryStorageView` already offers exact-duplicate scanning and manual group review. A dedicated Keep One Copy action is still a proposed feature. | If selected, specify survivor choice, union of album memberships and tags, favorite state, album covers, cloud exclusions, and recovery behavior before implementation. Use a per-group explicit confirmation. [Apple Photos duplicate review](https://support.apple.com/en-is/guide/iphone/iph1978d9c23/26/ios/26) |
| Native Files selection, rejection, cancellation, and retry | Existing local edits change `BackupChooserView` and `SharedFilesImportView`, including picker result identity and provider-copy lifetime. | Verify late delegate callbacks, cancelling and immediately retrying, invalid archives, ordinary files, generic extensions, relaunch persistence, and real providers. |
| Media preview, details gestures, and export | Existing edits affect `FilePreview`, `MediaBrowser`, and `MediaViewerController`. New journey files cover preview and selection behavior. | Check cancelled gestures, return to the same item, partial bulk export, retrying the remainder, metadata options, and large files. |
| Capture-date fidelity after restore | Current `PhotosRestoreTests` covers archive round trips and Photos creation dates. | Run against the exact future source and check real Photos chronology separately from Recently Added order. |
| Clean menus, help, error screens, themes, and accessibility | The app already has semantic text, compact typography, seven themes, and native settings components. | Audit each reachable task’s normal, empty, disabled, busy, error, and cancelled states. Prioritize standard phone sizing and critical confirmation controls. The previously deprioritized largest-size filter row can stay below these issues. |

Calc84’s current source and recorded decisions define the implementation baseline.

**Implementation sequence**

1. Record the working-tree revision, existing edits, phone version, iOS version, and installation method. Capture the erase, import, deletion, and backup journeys with disposable media. Identify the three retained original outcomes through diagnostics that avoid filenames and media content.
2. Implement the focused presentation work for confirmation focus, full erase scope, bounded placeholders, import outcome explanations, destructive-button appearance, concise backup text, and consistent action names. Update `Docs/SETTINGS-FEATURE-MAP.md` before moving a setting or help destination.
3. Add backup operation progress and cancellation through the existing owner and gate. Keep progress scoped to its operation and session. Add callbacks to the existing export pipeline with defaults where necessary so current callers retain their behavior. Continue recording backup success only after the returned destination has been checked.
4. Use the import measurements to choose a targeted grid or thumbnail scheduling improvement. Reuse the existing image cache and item identity checks. Test memory and cancellation on the same workload that produced the screenshots.
5. Validate existing calculator, tab, Files, and media edits against the exact resulting source. Implement the clarified optional original-code access flow, including the ability to replace a forgotten personal code from an authenticated backup-code session. Keep the optional duplicate action as a separate feature decision.

**Verification plan for the implementation pass**

| Flow | Cases and expected result | Existing starting point |
| --- | --- | --- |
| Erase | Keyboard open, exact ERASE, invalid entry, Cancel, repeated taps, larger text, disposable mixed-content library. One explicit confirmation controls erasure. | `VaultResetTests`, `FreshLibraryTests`, Calc84 UI journeys |
| Import grid | 250 mixed items, slow movie, missing preview, rapid scrolling, cancellation and retry. Loaded cells retain the correct item and placeholders remain bounded. | `CodexMediaBenchmarks`, grid and library UI journeys |
| Import counts | Partial failure, limited access, edited assets, repeated identifiers, changed source, ineligible originals. Counts and reasons match actual outcomes. | `ImportedCopyVerificationTests`, app-host Photos tests |
| Source deletion | Keep Originals, system denial, system acceptance, resource-check failure, app interruption. Only eligible explicitly confirmed sources are requested for deletion. | `ImportedCopyVerificationTests`, disposable Photos UI journey |
| Privacy lifecycle | System prompt, Control Center, app switcher, device lock, and foreground return. Temporary interruptions resume appropriately and actual backgrounding locks private content. | Calculator/private-space journeys with lifecycle recording |
| Optional backup code | Enable and disable inside the unlocked library, unlock with each code, replace a forgotten personal code after backup entry, relaunch, decode older records, fail a preference save, and reset the library. Saved choice and authenticated session determine access. | `DeviceAccessBackoffTests`, setup and private-space UI journeys, focused access-record regression cases |
| Backup progress | Mixed library, large resource, low space, slow destination, read-back failure. The current stage stays visible and completion follows the actual verified result. | `Calc84BackupArchiveTests`, `BackupPresentationTests`, `BackupAndScrollTests` |
| Backup cancellation | Cancel during resource checking, writing, digesting, picker selection, and verification. The operation gate releases after cleanup and cancelled work cannot report success. | `BackupPresentationTests`, archive and copy tests |
| Backup navigation | Open status/help and press Done during preparation. Behavior follows the chosen cancellation policy, with one active operation and one valid picker request. | Native navigation journey |
| Files intake | Cancel then retry, late callback, corrupt archive, renamed valid archive, provider access, process restart. Existing library state and queued work remain consistent. | `BackupReviewTests`, `FilesImportModelTests`, `FilesImportJourney` |
| Existing features | Caret/history, AC and repeated keys, album filter, tab movement, media details, partial exports, capture dates. Confirm the earlier intended interactions on the current source. | Existing modified and newly added test files |
| Presentation | Normal phone size first, narrow width, light/dark themes, VoiceOver, Reduce Motion, Increase Contrast, and large text for critical actions. | `AppearancePolicyTests`, native screenshots and interaction checks |

Add focused regression coverage for confirmed failures that existing tests miss. Avoid tests that merely assert wording or mirror implementation details. Preserve backup fixtures for older supported formats, especially when adding progress callbacks or changing cancellation ownership.

The previous QA record reports 25 passing native tests at `9770e7e`. That evidence belongs to that revision. The current working source requires its own native result before an implementation can be called verified. Device timing, LiveContainer behavior, and external provider access need their corresponding runtime evidence.

**Completion of this preparation pass**

All seven supplied screenshots have been mapped to their relevant source paths. The plan contains 14 findings or investigations, the clarified optional original-code access feature, proposed wording, settings placement, implementation order, existing-work status, and acceptance checks. The remaining technical uncertainties concern runtime behavior on the installed phone build and the per-item reason for the 250/247 difference.
