# Arithen project status

Updated December 2, 2026 (Pacific time). App: Arithen; repository: N3moStudio/Arithvale-Calc84.

## Resume here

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
| Remove Storage and duplicate review; retain useful Largest Items | Implemented in this continuation: direct Largest Items destination, previews, measured sizes, empty/error/retry state and explicit Cancel/Move alert. Native validation pending. |
| Remove Choose Backup Folder while preserving Files selection | Implemented in this continuation: remove the extra import/check folder shortcut and listing. Connected-folder automatic backups are a distinct saved feature and are preserved. |
| Backup progress, navigation continuity, cancellation | Baseline has owned preparation/readback and staged progress. This continuation fixes missing cancellation after preparation and binds save callbacks to the presented request. Native validation pending. |
| Continue backups in the background | Still open. Navigation through settings continues preparation; actual background entry locks the library and cancels it. A safe background design must preserve privacy, account for iOS execution limits and test expiration/cancellation. |
| Remove "pickerless revive" | Recovered phrase is ambiguous; do not remove authenticated recovery or strand backups based solely on this phrase. |
| Calculator middle editing/history, native tabs, Files retry and media gestures | Existing baseline work is retained. Use its source-bound tests; real-device touch/glass/VoiceOver and provider behavior remain separate acceptance. |

## Current continuation changes

- Replace the Storage overview/duplicate UI with LargestItemsView. Retain original previews and the existing soft-delete operation. Measurements are tied to view lifetime; stale/cancelled work cannot publish after lock, and missing measurements are not displayed as zero bytes.
- Remove the Choose Backup Folder shortcut from BackupInputSection without changing archive decoding, file staging or connected-folder preferences.
- Allow Cancel Backup while a prepared archive waits for its save destination. Hold the busy gate until owned-file cleanup finishes. Ignore completion from an older export request.
- Add native regression coverage for prepared cancellation/retry/stale completion and UI checks for Largest Items, cancel-preserves-content, and the simpler file chooser.

## Validation and next actions

Source changes are committed remotely as `78e79d1dde5e760e57fc49fad62cea0b62b43c5d` on `codex/screenshot-fixes-2026-12-01`; the isolated local source commit is `365676f`. Before publication, 181 baseline source/test/build files were compared byte-for-byte with the remote baseline using Git blob identities. Local diff/consistency checks passed.

All 28 independent Python recovery tests passed locally against the existing Swift-produced audited fixtures (207.358 seconds). Windows has no Swift/Xcode runtime; this result is not native compilation.

[Focused native run 46839921380](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46839921380) started December 2 at 12:17 a.m. Pacific for source `78e79d1`. Its core/recovery stages passed, but native compilation failed before UI tests: Swift could not type-check the chained size-sorting expression in LargestItemsView.swift:15 within its limit. Saved compiler evidence was extracted by [diagnostic run 46842281316](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/46842281316), without rebuilding.

The correction splits filtering, measurement, sorting and projection into typed expressions. The QA workflow now prints compiler errors before the log tail and avoids a secondary measurement error when compilation did not produce an installed app. Native rerun pending at this checkpoint. Its selected scope is the setup/library/backup/Files UI journey, BackupPresentationTests and MemoryGridTests. Record the final outcome before calling this source natively verified. GitHub stores evidence artifacts with the exact source SHA.

Direct artifact download into this Windows session and browser access are unavailable, so screenshot export is not equivalent to a manual visual review. Do not claim device/LiveContainer acceptance from simulator checks. Do not build an IPA, merge main or publish a release without a request.

The researched [background backup follow-up](Docs/BACKGROUND-BACKUP-NEXT.md) identifies the current lock/cancellation boundary, iOS execution constraints, proposed ownership design and required evidence. It is a plan, not delivered background support.

After this pass, prioritize the unresolved default-off starter-code behavior and safe background backup continuation. Reuse existing recovery/media fixtures and already-passed results. Keep all seven themes, Bloom default, native glass/accessibility fallbacks, archive compatibility, operation ownership and real-device limits intact.
