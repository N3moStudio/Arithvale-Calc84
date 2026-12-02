# Arithen project status

Updated December 2, 2026 (Pacific time). App: Arithen; repository: N3moStudio/Arithvale-Calc84.

## Resume here

**Confirmed user correction, December 2:** "Remove Share -> Arithen; keep the Files picker." This explicit clarification supersedes both earlier interpretations. Remove external Share/Open In registration and URL routing, remove share instructions/empty receiving sections, and keep in-app Files import/backup selection. Preserve access to already-staged copies; no inbox data is erased by this change. Native verification of this follow-up is pending.

**Active December 2 follow-up:** manual backup continuation has a detached encrypted snapshot worker, iOS 26 continued-task adapter, cancellation/drain ownership, and authenticated re-offer of ready archives. Source `ee6e555` passed core/recovery and all 24 selected simulator tests in [run 46934261836](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46934261836), around 10:15 a.m. Pacific. The later dismissal-fix source `fa3ddd6` passed native compilation, core/recovery and all 23 backup/grid native tests in [run 46935465631](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46935465631), ending around 10:34 a.m. Pacific, but its UI journey failed: the archive was ready and the Save picker had not appeared. This is not a fully passing run.

The follow-up makes picker presentation respond to screen visibility and the pending request together in a view task. It keeps the actual Save-dialog assertion, adds ordinary/backup Files picker cancellation checks and absent-share-control assertions, and includes existing FilesImportModelTests in focused QA. Verification of this correction and the share-flow removal is pending. The user explicitly approved pushing these changes to the public development branch and running native tests. Local access has returned; all local changes are preserved. No IPA or release was requested. See `Docs/BACKGROUND-BACKUP-NEXT.md` for key lifetime, storage and remaining physical-device/LiveContainer acceptance.

The original Calc84/Arithvale conversation stopped loading. Recovery used conversation-search excerpts, the existing working copy, Docs/NEW-CHAT-HANDOFF.md, Docs/RESEARCH-PREP-2026-12-01.md, and GitHub source/test evidence. The complete voice-to-text transcript and all original screenshots have not been recovered. Do not claim every historical request is captured or completed.

The original checkout is on main at dc3f643 with intentional working changes. Those changes were preserved in an isolated local continuation branch, codex/recovered-requests-2026-12-01, with checkpoint a6a24ee. Do not reset the original checkout to main. Remote continuation uses codex/screenshot-fixes-2026-12-01; its starting head is 137676f43e8c07cdd1a6eda98fc5cfd7f7070b9a. Touched source/test files were checked against that remote version before editing.

## Last verified baseline

- Simulator-tested source: 5750ea7c53d91a7309304652c81ef3f613102bc5.
- [Run 46808292539](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46808292539) completed December 1 at approximately 8:56 p.m. Pacific (December 2 04:56 UTC). Core/recovery stages succeeded; 16 selected simulator tests passed with no failures or skips.
- 137676f is the subsequent documentation-only handoff commit. It does not change that tested app.
- Earlier broad run 46796530124 recorded 52 passes, one test-control failure, and one opt-in capacity skip. The follow-up corrected the UI selectors and checked the affected setup, Files, backup and grid flows. Do not describe 16 selected tests as a fresh full-suite run.
- No new IPA is requested or built in this continuation.

## Recovered requests and disposition

| Request | Evidence/status |
| --- | --- |
| Optional original 160160 backup code in unlocked Privacy & Access | Implemented/tested in the baseline. Existing records default off; backup unlock shares throttling and allows personal-code replacement. |
| Ordinary calculator behavior when the original code is disabled | Needs reconciliation: current code still opens key-authenticated Recovery on hold-Equals with 160160. Preserve authentication while resolving the earlier wording; do not call this complete. |
| Clear 250 imported / 247 removable-original counts; Keep Originals primary | Implemented in baseline with retained-source explanations. The exact three original items from the user's screenshot are not identified. |
| Small, type-specific placeholders and reduced import disruption | Baseline uses bounded placeholders and insert-only grid updates. Physical-device performance and the user's exact workload remain unmeasured. |
| Cancellable erase confirmation with accurate scope | Baseline uses an explicit Cancel/Erase alert, keyboard dismissal, and photos/videos/files/albums wording. |
| Remove Storage and duplicate review; retain useful Largest Items | Implemented in this continuation: direct Largest Items destination, previews, measured sizes, empty/error/retry state and explicit Cancel/Move alert. Focused native validation passed (run 46842585730). |
| Remove Choose Backup Folder while preserving Files selection | Implemented in this continuation: remove the extra import/check folder shortcut and listing. Connected-folder automatic backups are a distinct saved feature and are preserved. |
| Backup progress, navigation continuity, cancellation | Baseline has owned preparation/readback and staged progress. This continuation fixes missing cancellation after preparation and binds save callbacks to the presented request. Focused native validation passed (run 46842585730). |
| Continue backups in the background | Manual continuation is implemented with an iOS 26 scheduler adapter, immediate private UI/engine lock, restricted export authority, cancellation and authenticated archive re-offer. Current source verification is recorded above; real-device scheduling and LiveContainer acceptance remain open. |
| Remove "pickerless revive" | Explicitly clarified December 2: remove Share -> Arithen; keep the Files picker. Incoming document registration/URL handling and share instructions are removed. Existing staged copies remain usable until imported/discarded. |
| Calculator middle editing/history, native tabs, Files retry and media gestures | Existing baseline work is retained. Use its source-bound tests; real-device touch/glass/VoiceOver and provider behavior remain separate acceptance. |

## Current continuation changes

- Replace the Storage overview/duplicate UI with LargestItemsView. Retain original previews and the existing soft-delete operation. Measurements are tied to view lifetime; stale/cancelled work cannot publish after lock, and missing measurements are not displayed as zero bytes.
- Remove the Choose Backup Folder shortcut from BackupInputSection without changing archive decoding, file staging or connected-folder preferences.
- Allow Cancel Backup while a prepared archive waits for its save destination. Hold the busy gate until owned-file cleanup finishes. Ignore completion from an older export request.
- Add native regression coverage for prepared cancellation/retry/stale completion and UI checks for Largest Items, cancel-preserves-content, and the simpler file chooser.

## Earlier continuation validation

Verified source is `0c7d17eaaeae3f5c512262c3853a82ee699f7866` on `codex/screenshot-fixes-2026-12-01`; the matching isolated local source commit is `aee2131`. The initial change was remote `78e79d1` / local `365676f`. Before publication, 181 baseline source/test/build files were compared byte-for-byte with the remote baseline using Git blob identities. Local diff/consistency checks passed.

All 28 independent Python recovery tests passed locally against the existing Swift-produced audited fixtures (207.358 seconds). Windows has no Swift/Xcode runtime; this result is not native compilation.

[Focused native run 46839921380](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46839921380) started December 2 at 12:17 a.m. Pacific for source `78e79d1`. Its core/recovery stages passed, but native compilation failed before UI tests: Swift could not type-check the chained size-sorting expression in LargestItemsView.swift:15 within its limit. Saved compiler evidence was extracted by [diagnostic run 46842281316](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46842281316), without rebuilding.

The correction splits filtering, measurement, sorting and projection into typed expressions. The QA workflow now prints compiler errors before the log tail and avoids a secondary measurement error when compilation did not produce an installed app. [Focused native rerun 46842585730](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46842585730) passed on source `0c7d17e`, finishing December 2 at approximately 1:13 a.m. Pacific (09:13 UTC). Core/recovery, native compilation and all 17 selected simulator tests passed, with zero failures or skips. Its scope was the setup/library/backup/Files UI journey, BackupPresentationTests and MemoryGridTests. This is a focused rerun, not a new full media-capacity run. GitHub stores evidence artifacts with the exact source SHA.

The Windows workspace briefly disconnected after local source commit `aee2131`; the saved remote checkpoint was reconciled on return. Four screenshots from that successful run were visually reviewed through [evidence run 46849146781](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46849146781): Largest Items empty, populated and cancellation-confirmation states, plus Check a Backup. The captured layout shows readable size/name labels, clear Cancel/Move choices and no Choose Backup Folder action. This evidence is for the standard simulator layout, not a broad device/VoiceOver audit. Do not claim device/LiveContainer acceptance from simulator checks. Do not build an IPA, merge main or publish a release without a request.

The [background backup continuation record](Docs/BACKGROUND-BACKUP-NEXT.md) now describes the implementation, key lifetime, cancellation, source-bound evidence and remaining device checks. Its original investigation remains as historical context.

Next acceptance work is actual device/LiveContainer scheduling, screen lock, long exports and the user's Files provider. The disabled starter-code question is unanswered; leave existing behavior unchanged. Reuse existing recovery/media fixtures and already-passed results. Keep all seven themes, Bloom default, native glass/accessibility fallbacks, archive compatibility and operation ownership intact.

## Published continuation checkpoint

Source `9e48fff28d817d07372b699b148a742124ac1738` is published on `codex/screenshot-fixes-2026-12-01`; local source commit is `f0349ae`. All 18 transferred file blobs matched the reviewed local content. Plist structure, package-script Python syntax and diff checks passed locally. The user explicitly approved publication and native tests. GitHub had not created an Actions run for this push as of December 2, 11:08 a.m. Pacific. This documentation update retries the normal focused QA trigger with app source unchanged. Do not claim native verification until a source-bound run completes.
