# Arithen project status

Updated December 12, 2026 (Pacific time). Repository: N3moStudio/Arithvale-Calc84.

## Cloud backup verification · December 12

**0.15.2 build 31** is a development candidate on
`codex/arithen-cloud-qa-2026-12-12`. The last verified IPA remains build 30.

- MEGA and Koofr support independent manual selections and automatic backups.
  Each sign-in requires approval for uploads to the current library. Retired provider credentials and receipts are cleared locally.
- iCloud Drive & Files uses the existing full-library folder backups, including
  Recently Deleted. Remote availability depends on the Files provider.
- [Cross-runner recovery](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/49023926526)
  transferred five synthetic encrypted archives from macOS through GitHub Actions
  to Linux. All five SHA-256 values matched and 28 independent recovery tests passed.
- [Simulator verification](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/49027317613)
  passed the encrypted transfer rehearsal after the runner started checking test
  discovery and retrieving the result from the current app container. The longer
  setup journey now dismisses the keyboard before moving to the next field.
- [Account-free WebDAV testing](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/49029731347)
  passed against a disposable HTTPS server on Linux. The test restored three
  authenticated originals and rejected a damaged copy. The same run verified
  the public MEGA TLS endpoint and Koofr's unsigned authentication challenge.
- [Photo dates](Docs/BACKUP-AND-PHOTOS.md) now distinguish the original capture
  time from library import time. Dated JPEGs retain offsets and omit GPS.
  Originals keep their bytes. iPhone Photos uses the saved capture date, with
  embedded metadata as a fallback.
- [Android 15 import](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/49035791348)
  read the bytes of an [iPhone simulator export](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/49030046789/job/150811626252).
  The source job passed the JPEG checks but failed later on UI confirmation
  text and Photos permission. The Android check used the generated JPEG alone.
  Android read August 11, 2021 at 22:24:35.007 UTC−07:00. MediaStore returned
  exactly `1628745875007` milliseconds since the Unix epoch. The test app
  supplied no date to MediaStore.

No account was connected. [Real transfer and restore checks](Docs/CLOUD-TESTS.md)
require a dedicated test account. Signed iPhone, LiveContainer, background
behavior and cross-device Files sync still need separate checks. These are
one-way backups with explicit recovery.

## Earlier setup correction - December 3

The user reported Create Library staying disabled and an undismissable number pad,
then requested a plain cloud-recovery heading and clearer MEGA/Blomp navigation.
Candidate **0.15.2 build 31**, remote source `6000688100ba8cc613adef81d4eb3171a1d4a24f`,
branch `codex/setup-keyboard-2026-12-03`; local source checkpoint `c9120e3`.

- Preserve saved full-key acknowledgement, last-eight-character verification, and
  matching valid calculator codes. Explain missing/incorrect fields beside Create.
- Add explicit shared focus, a reachable navigation Done button while editing,
  interactive scroll dismissal and navigation focus clearing without losing drafts.
- Make Bring your memories back a plain section heading; use prominent native
  provider links with action descriptions and accessibility hints.
- Add independent UI journeys at normal and largest accessibility text, including
  incomplete/wrong key suffixes, missing/mismatched code confirmation, eight-digit
  creation/unlock, scroll/Done dismissal and a cloud/provider navigation round trip.
- Run each setup case after a fresh simulator install in setup-qa.yml. The broad
  media suite skips those two isolated-install cases; its existing setup/backup
  journey remains included, and setup-qa also reruns that journey and native access,
  backup, Files and grid tests before core/recovery/release/package validation.

All 12 published files matched reviewed local contents; metadata and diff checks
passed. Native verification has NOT yet run; GitHub had not created an Actions run
at the latest check. Do not deliver build 31 or call the new behavior tested yet.
No user's real code/key is included in source, fixtures or logs. Real cloud account
transfers remain unverified. The completed build-30 evidence below is historical.
## Resume here

The user requested continued fixes, complete automated verification, and an IPA. Version **0.15.1, build 30**, tested app source **5710a750f24b1d787eb80b0815d089fdc36de812** on `codex/screenshot-fixes-2026-12-01`.

**Complete: automated native verification, release compilation and package validation passed. Latest verified unsigned IPA is ready for delivery.**

- [Full verification run 47099846077](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/47099846077), native job 144230406984: core and independent recovery passed; simulator **63 passed, 0 failed, 1 skipped**, 64 total. The skipped case is the opt-in greater-than-4-GiB capacity fixture. Full UI, integration and Reduce Motion suites completed December 3 around 4:51 a.m. Pacific.
- [Focused verification run 47099862125](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/47099862125): **27 passed, 0 failed, 0 skipped** with identical app/test code. Covers actual background lock, authentication and ready-archive re-offer, Save-sheet cancellation/retry, backup and ordinary Files pickers, removed-share controls, and native backup/grid/Files tests.
- [Successful IPA build 47123645600](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/47123645600), job **144314013100**, completed December 3 at **6:16 a.m. Pacific**, source **ff72232c8b33e5ef1435b18bc5b397f3921c52b7** on `codex/verified-ipa-2026-12-03`: macOS 15 Arm / Xcode 26.2. Workflow compares every changed path against native-tested source 5710a750 and allows only the packaging checker and this workflow to differ. All app/test inputs matched the successful native run. Fresh **192 core tests passed, 0 failed, 1 optional capacity test skipped; 28 recovery tests passed, 0 failed**. Native arm64 release compilation and package validation both passed.
- Prior Arm build 47118745432 / 144307383357 passed core, recovery and native release compilation, then rejected packaging because the short title `Largest Items` is absent as contiguous bytes in the optimized executable. The title/screen already passed native UI tests. Checker now requires its long `Move Selected to Recently Deleted` label instead, consistent with existing small-string handling. Do not deliver the rejected artifact 15730684369.
- The earlier Intel IPA job 144265414634 failed without retrievable logs or an artifact; exact cause unconfirmed. Do not use that attempt as build evidence.

## Verified IPA delivery

[Download Arithen 0.15.1 build 30 bundle](https://github.com/N3moStudio/Arithvale-Calc84/actions/runs/47123645600/artifacts/15732440847). Unzip and use `Releases/Arithen-0.15.1-test-7065950f/Arithen-0.15.1-test.ipa`. It is unsigned; update using the existing installer/signing identity and data container. Do not uninstall the current library.

IPA SHA-256: `7065950fa3f2c6736df4d68bf0de5288ee9a06b5a7d3c6272edbf5427656418f`.
Artifact ZIP SHA-256: `3bc94fca8c8378fa82eb138a36b5b50e31eccd8a714e0ab3e80883640b5d48a1`; size 16,621,615 bytes; artifact 15732440847, expires March 3, 2027. Bundle contains BUILD-RESULT.json, source snapshot, logs and device checks. Local network materialization is unavailable, so delivery uses the verified GitHub artifact URL. No public release or main merge was requested.

## Implemented changes

- **User's explicit correction: remove Share -> Arithen; keep the Files picker.** Incoming Share/Open In registration, external URL routing and share instructions are removed. In-app file selection and access to previously staged encrypted copies remain. No staged data is erased by this change.
- Manual backups use a detached encrypted snapshot worker and iOS 26 continued-processing adapter. Private UI and engine lock immediately on background. A finished encrypted archive can be offered after authentication to the same library. Explicit Lock cancels/discards; cancellation and expiration retain operation ownership until the worker drains.
- Save presentation responds to both visibility and pending request. Prepared backups can be cancelled while awaiting a destination; stale save callbacks cannot finish a newer request.
- Largest Items replaces Storage/duplicate review, retaining previews, measured sizes, retry/empty states and explicit Cancel/Move confirmation.
- Choose Backup Folder shortcut is removed; ordinary Files selection and connected-folder automatic backups remain.
- About uses the packaged version/build. Current candidate is 0.15.1 (30).
- UI tests now recognize native Files navigation in both Recents and Browse and dismiss the actual Save sheet. Earlier selector failures did not prove missing Save presentation. Workflow stops promptly on failed prerequisites.

## Verification limits

Actual iPhone/LiveContainer scheduling of long background tasks and live MEGA/Koofr transfers remain unverified. The simulator verifies background lock and authenticated archive re-offer; native model tests exercise grant, cancellation and drain behavior. Physical touch, VoiceOver, provider behavior and the user's exact media workload remain device acceptance items.

The full simulator benchmark imported 150/150/150/250 synthetic items in 7.31/8.01/7.62/16.07 seconds and verified original bytes/capture dates for an image and two 30-minute 4K movies. These are simulator measurements, not phone performance guarantees.

## Recovery provenance and workspace

The original conversation stopped loading. Recovery used available conversation excerpts, existing source, Docs/NEW-CHAT-HANDOFF.md, Docs/RESEARCH-PREP-2026-12-01.md and source-bound GitHub evidence. The complete voice-to-text transcript and original screenshots were not recovered. Do not claim every historical request is captured or finished.

Original checkout: `C:\Users\naith\OneDrive\Documents\ChatGPT\iOS Apps\Arithvale-Calc84`. Preserve its intentional changes; do not reset it. Active isolated checkout: `work/Arithvale-Calc84`, local branch `codex/recovered-requests-2026-12-01`. Local and remote histories differ; transfer reviewed files rather than force-pushing the local branch. Earlier failed runs and superseded candidates remain in Git history.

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
