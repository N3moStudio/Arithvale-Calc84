# Changelog

## Calc84 0.16.0 (32) · Review candidate

- Align the app name, icon, product, tests, support links and packaging under Calc84. Preserve the bundle identifier, library storage, settings, account bindings and prior recovery formats.
- Refresh the calculator and library presentation. Keep standard Liquid Glass and existing appearance choices.
- Include the Calc84 Source License, earlier MIT text and readable component notices. Keep the website separate from the app package.
- See [current test status](PROJECT_STATUS.md). This entry describes a review candidate. Historical release names below identify their original files and builds.

## 0.15.2 cloud backup candidate

**December 12–13, 2026 · Build 31 · Historical test candidate**

- Return originals to iPhone Photos with their saved capture dates. **Photo Copies with Capture Date** makes JPEG stills for Android and other galleries with the date, time offset and milliseconds embedded. These copies omit GPS and are limited to 4096 pixels on the longest edge.
- Fill missing dates when restoring exact duplicates while keeping existing date adjustments. Offline recovery reports capture dates and import dates separately.
- Choose MEGA or Koofr for encrypted backups. Each keeps independent selections and exclusions. New Koofr connections start with no items selected. Confirm the destination after sign-in. The retired provider connection and its local credentials are removed.
- Connect an iCloud Drive or Files folder from Cloud Copies for full encrypted archives. The folder includes Recently Deleted and items excluded from individual cloud services.
- Verify new uploads before publishing a recovery catalog. If the service briefly cannot read a new file, Arithen retries the read without uploading another copy.
- Keep the saved-key switch clear of the version label during setup. Use Done to close the keyboard and review the remaining requirements for creating a library.
- See [verification status](PROJECT_STATUS.md) and [cloud test instructions](Docs/CLOUD-TESTS.md) before relying on a provider.

## 0.14.0 · Native Files import

**November 24, 2026 · Build 28 · Verified test build**

- Open the system Files picker from the unlocked library. Review an authenticated backup, including its incoming item names, before adding it. Ordinary documents also show their filenames before import.
- Verified on iPhone 17 Pro / iOS 26.2 under **On My iPhone → Arithen Samples → Downloads**, a test-only app folder. The system picker selected a current .arithenbackup export, the same archive renamed .bin, a plain .txt file and an invalid archive. Cancel, retry and persistence after relaunch passed. A signed-in iCloud Drive provider and physical installations still need device testing. [Simulator and build results](https://github.com/N3moStudio/Calc84/actions/runs/45500316596/attempts/2)

## 0.13.2 · Calculator taps

**November 23, 2026 · Build 27 · Verified test build**

- The keypad accepts taps across each button, including the full AC half of the shared capsule. Scrolling is available when the calculator needs more vertical space.
- The iPhone 17 Pro simulator verified off-center taps, repeated digits, ordinary Equals and hold-to-unlock. All 234 automated tests passed. [Verification run](https://github.com/N3moStudio/Calc84/actions/runs/45325814299)

## 0.13.1 · Recovery and calculator reliability

**November 23, 2026 · Build 26 · Verified test build**

- Recover originals with long Unicode names and preserve their full names in the metadata. Bound exported filenames to fit on disk.
- Match cloud recovery evidence to the exact checked snapshot and avoid repeating unchanged automatic cloud backups. Keep Blomp cancellation from publishing incomplete transfers.
- Show and announce calculator errors, and apply +/− to the current operand.
- Verified the arm64 IPA and 183 core, 28 independent recovery and 22 simulator tests at `a2331f2`. The simulator exercised the real Photos picker and save flow, calculator and library access, and interrupted transfers. Compared all 15 UI screenshots with build 25. [Verification run](https://github.com/N3moStudio/Calc84/actions/runs/45318353340)

## 0.13.0 · Recoverable backups

**November 22, 2026 · Build 25 · Test build**

- Replace new portable exports with indexed `.arithenbackup` files containing redundant authenticated catalogs and individually verified encrypted resources. Keep established AES-256-GCM, with per-snapshot HKDF catalog keys.
- Recover through either intact catalog; report spare-catalog recovery. Add explicit Recover Intact Files with omission counts and confirmation before import. Keep source backups and the current library safe.
- Authenticate cloud inventory before recovery downloads; reconstruct the new portable format from unchanged encrypted cloud objects. Keep old readers and receipt-owned seven-copy retention.
- Preserve restored photo/video capture dates, including embedded-date fallback, and include the interruption, inbox, transfer, accessibility and privacy fixes below.
- Add corruption/partial-recovery tests and independent Python recovery support. Verified by GitHub run 45008145545: 176 core, 27 independent recovery and 20 simulator tests passed, with native IPA/package verification. See Docs/BACKUP-DESIGN-2026-11-22.md for evidence and device/provider limits.

## 0.12.8 · Backup and import reliability

**November 22, 2026 · Build 24 · Test build**

- Fix interrupted backup operation ownership, stale cloud status after vault reset, damaged received-file recovery and failed replacement selection. Preserve existing encryption and backup formats.
- Verify Blomp transfer lengths, clean owned export files on teardown, and batch library changes into atomic manifest updates.
- Improve accessibility layouts, theme refresh, inactive video pause and explicit code-change cooldown feedback; reduce repeated album/scroll computations.
- Expand GitHub simulator coverage with native backup/recovery/lock/picker tests and a populated Photos import journey. See Docs/RELIABILITY-2026-11-21.md for dispositions and validation limits.
- Preserve captured dates when saving older restored items to Photos by reading original EXIF/QuickTime metadata before falling back to Photos' defaults. Add timezone/subsecond and GPS parsing for file imports; saved Photos adjustments take priority. Test real photo/video saves after archive recovery in the disposable simulator.

## 0.12.7 · Library and backup refinement

**November 14, 2026 · Build 23 · Test build**

- Expose sorting in Library, Search and album details using the existing saved sort settings; retain the count's context menu.
- Distinguish empty Photos, Videos, Favs and albums from an empty library, with direct clear-search/show-all actions.
- Let library progress/cancellation stack at accessibility text sizes; keep calculator header/display width independent of short-window keypad sizing and announce the display value to VoiceOver.
- Add Details to the media options menu while retaining swipe-up; group the existing glass overlay controls without changing paging/zoom/return behavior.
- Separate file choice, recovery key, import action, progress and errors. Expose Cancel Import in the Files screen, clarify Create/Import/Check, and correct obsolete appearance/picker guidance.
- Preserve seven themes, stored preferences, immediate authenticated entry, encryption, reset safeguards and automatic backup retention. See Docs/REFINEMENT-2026-11-14.md for the source review; the requested GitHub build adds native and simulator evidence.
- Add a separate simulator job with screenshot attachments and ordinary setup/navigation/lock checks, using production app sources and real native dependencies. No test-only access path is included in the IPA.

- Fix the simulator-confirmed crash when reselecting Albums from Recently Deleted: remove unused published presentation flags from teardown while retaining immediate media privacy cleanup.
- Replace the unavailable calculator mode symbol with a supported arithmetic symbol; include MEGA HTTP/zxcvbn helper sources required by simulator linking.
- GitHub run **43657145638**, source `ffb987ff55eea2fc495d6a72110f05697d886f24`: **141 core tests, 13 recovery tests, native build/package checks and one complete simulator UI journey passed**. Eleven planned screenshots reviewed. Largest accessibility text still causes awkward tab-label wrapping and crowded header controls; signed-device/provider/media acceptance remains pending.
- Delivered only **Arithen-0.12.7.ipa** to the Desktop project IPA folder, replacing 0.12.6 and preserving other apps. No public release.

## 0.12.6 · Direct Files and recovery reset

**November 12, 2026 · Build 22 · Test build**

Built and delivered from `1849f48` via GitHub run 43383774456: 141 core tests, 13 recovery tests, native compile and package checks passed. Physical-device acceptance remains pending.

- Hide the duplicate native tab bar while retaining the custom dock and independent Albums navigation.
- Add Choose Backup File and multi-file Choose Files alongside sharing; keep authenticated backup checks and encrypted inbox staging.
- Add locked-library Erase and Start Over with typed confirmation, final destructive confirmation, identity-bound erasure and fresh setup keys. External backups stay untouched.
- Keep 160160 as recovery/setup entry, never an unlock code. Retain existing-code access and recovery-key authentication.
- Shorten primary settings text; keep optional help, error feedback and data-loss warnings.
- Add source-only GitHub validation (core/recovery tests and iPhone compile, no IPA). See Docs/DIRECT-FILES-AND-RESET.md for platform research and device checks.

## 0.12.5 · Focused settings and independent album navigation

**November 12, 2026 · Build 21 · Test build**

- Keep Recently Deleted inside Albums, preserve its route when switching tabs, and return to Albums home when reselecting the tab.
- Put Check a Backup beside Create and Import; remove circular Storage/Backups routes and open only the chosen cloud provider.
- Improve folder connection ownership, error handling and bookmark validation; clarify direct-install and LiveContainer sharing.
- Default missing reminder/cellular preferences on without overwriting opt-outs. Standardize Liquid Glass with accessibility fallbacks; retire Titanium to Bloom.
- Reserve rights in new original additions while retaining historical MIT rights and third-party notices.
- GitHub native build and regression results are recorded with the artifact; physical-device folder/provider and layout acceptance remain required.

## 0.12.4 · Native settings presentation

**November 7, 2026 · Build 20 · Test build · iOS 17+**

- Adopt Native Settings Kit 0.1.0 through Arithen's existing appearance system: larger branded appearance cards, adaptive theme tiles, compact rounded text and simple native rows on coherent themed surfaces.
- Split Backup Center into focused folder, status, reminder and help pages while retaining Create/Import/Test, real progress/errors, storage estimates and original picker/task ownership. Keep cloud/provider/recovery behavior and every mapped setting/action.
- Preserve existing themes, Theme default/Solid/Liquid Glass values, reset defaults, app identity, credentials, backups and calculator access safety. Add the complete feature map and adoption/native-validation checklist.
- Requested GitHub test build; no public release. See [settings adoption](Docs/SETTINGS-ADOPTION.md) and the build's verification report for actual evidence and remaining native/device checks.

## 0.12.3 · Faster calculator entry

**November 6, 2026 · Build 19 · Test build · iOS 17+**

- Recognize hold Equals after 0.5 seconds, without waiting for finger release, and reveal the private screen without a modal slide after authentication succeeds. Ordinary taps still calculate.
- Prevent overlapping unlock requests and reject an entry that was evaluated or changed while verification was running. Code verification, retry limits, recovery entry, and encryption stay unchanged.
- Includes the guarded daily backup retention from 0.12.2. Physical-device gesture and opening latency checks remain pending; use the build's verification report for native compilation and automated-test evidence.

## 0.12.2 · Bounded automatic backups

**November 4, 2026 · Build 18 · Local test build · iOS 17+**

- Limit automatic connected-folder backups to one successful snapshot per 24 hours when the library changes. Catch up while open and unlocked; manual backups remain available anytime.
- Keep the newest seven automatic copies created and tracked by this installation, separately for each folder and library. Existing older files, explicit saves, and MEGA/Blomp objects are outside cleanup.
- Save and read back the replacement, persist its receipt, then recheck all seven retained copies before cleanup. Changed files, inaccessible retained copies, failed saves, invalid history, and cancellation prevent unsafe deletion. Cleanup failures preserve extra copies and are reported.
- Keep archive formats, recovery keys, app identity, and the approved design. See [backup retention](Docs/BACKUP-RETENTION.md) for policy, verification, and device checks.
- Fix stale cached file-size metadata when sharing an updated file from the same URL again, found by the Mac regression run. Each received copy keeps its own original bytes.

## 0.12.1 · Focused UI polish

**October 30, 2026 · Build 17 · Local test build · iOS 17+**

- Give accessibility-sized library headings room to wrap, keep filter labels reachable, and center wrapping dock/action labels.
- Use singular labels for one snap/item/file and format large counts consistently.
- Show processing, ready, and attention states for received files instead of always saying “Files received.”
- Respect Reduce Motion in viewer-button press feedback while retaining native paging, zoom, dismissal, and navigation motion.
- See Docs/POLISH-2026-10-30.md for skill routing, scope, and validation limits. This local test IPA includes the polish changes absent from 0.12.0 build 16.

## 0.12.0 · Compact library and shared imports

**October 29, 2026 · Build 16 · Local test build · iOS 17+**

- Replace legacy appearance controls with eight complete themes and Theme default / Solid / Liquid Glass surfaces. Default and resets use Bloom; preserve independent surface overrides, accessibility sizes, branding, keys, and data.
- Use rounded compact text, smaller calculator numerals, a four-column portrait grid, Snaps counts, Photos / Videos / Favs filters, and a floating three-tab dock.
- Long-press selection with Share, Add to Album, and Delete; Cancel or an empty selection exits. Recently Deleted retains Restore and permanent-delete confirmation.
- Use full-screen media with quick lock and top-right options; swipe up for metadata, with a VoiceOver action alternative.
- Merge Files / Folder into Import from Files, with encrypted pending shares and an explicit Import action. Simplify shared backup addition to recovery key + Import; keep the independent backup test in Backup Center.
- Remove the pre-import review; keep runtime storage checks and concise, verified-original deletion choices after Photos import.
- Move About to its own settings entry, put Photo Indexing in Privacy & Access, and keep recovery/storage help in Backups. Indexing defaults on, honors a saved opt-out, and runs after imports finish with power/privacy gates.
- Local test IPA requested for Downloads. No GitHub release, website deployment, or Elsepin edits. Regression evidence and outstanding device checks are recorded in Docs/UI-REDESIGN.md and the generated release kit.


## 0.11.0 · Privacy & Efficiency

**October 29, 2026 · Build 15 · Test build · iOS 17+**

- Add a visible lock shortcut to the library and photo/video viewer.
- Add optional reminders for changed libraries without a recent Files backup,
  with a one-day snooze and a direct route to Backup Center. No public notifications.
- Keep verified-original deletion opt-in; add failed-file retry in the import review
  and regression coverage for a missing Live Photo companion.
- Batch grid publication during imports, reuse search/album indexes on query changes,
  and cancel offscreen thumbnail decoding work.
- Replace automatic-backup polling with state-triggered scheduling; defer optional
  work while inactive, in Low Power Mode, or at serious/critical thermal pressure.
- Pause private text indexing on inactivity or power limits, restrict speculative
  full-photo preparation, and avoid repeated dirty-receipt writes during imports.
- Retain paused background loops under covering sheets; prepare only a still image
  for private backgrounds when motion is disabled. Locking clears private resources.
- Keep Clear Glass, purple branding, all gallery layouts, existing keys and archive
  formats. No new guided restore test. Physical-device performance is unmeasured.

[Changes, usage and device checks](Docs/UPDATE-0.11.0.md)

## 0.10.0 · Library Tools

**October 28, 2026 · Build 14 · Test build · iOS 17+**

- Add a Backup Center with Create, Import and Test actions; separate Files/MEGA/
  Blomp coverage, working-space estimates and direct Files-share instructions.
- Bind recovery-test results to the exact archive digest or provider snapshot;
  older tests cannot certify newer backups.
- Add optional on-device text recognition for photos/screenshots, an encrypted
  local search index, pause/resume indexing, and search across names/albums/tags/text.
- Add encrypted storage usage, largest-item review and exact-duplicate scans.
  Removals require explicit selection; recoverable deletion remains the default.
- Add an import review before Photos/files/folders enter the vault. Report unknown
  provider sizes honestly and keep runtime free-space checks.
- Add multiple album memberships, tags, pinned albums, custom covers, compatible
  archive metadata and privacy-filtered provider snapshots without duplicating media.
- Add loop start/length, crop positioning, a chosen Low Power Mode still frame,
  silent previews and re-editing for personal video backgrounds in both areas.
- Preserve existing keys, bundle identity, archive encryption, cloud exclusions,
  Clear Glass default, purple branding and all six gallery layouts.
- Add migration, recovery, storage, search authentication, duplicate and wallpaper
  policy tests. Physical-device and live-provider checks remain pending.

[Detailed changes, usage, privacy and compatibility](Docs/UPDATE-0.10.0.md)

## 0.9.0 · Arithen — Glass & Personal Backgrounds

**October 26, 2026 · Build 13 · Test prerelease · iOS 17+**

Arithvale is now **Arithen**. This release brings the approved purple Aperture A
identity, glass controls throughout the calculator and library, and separate
personal video backgrounds for each area. Clear Glass remains the default;
all six gallery layouts remain available.

### New identity and glass controls

- Apply the Arithen name to the Home Screen, in-app identity, permission text,
  backup descriptions, current documentation, and release assets.
- Install the approved purple Aperture A app icon and matching in-app icon.
- Add native Liquid Glass to calculator keys, History, mode and Settings
  controls, library actions, filter chips, floating navigation, selection controls,
  and the viewer's Details handle on iOS 26+. Earlier iOS versions use translucent
  material. Reduce Transparency and increased contrast use opaque controls.
- Keep the familiar calculator keypad, shared backspace/AC capsule, scientific
  buttons, and session history. A top-right gear opens Calculator Settings.
- Offer separate Plum, Neutral, Blue, Mint, Rose, and Amber tints for the
  calculator and library. Purple is the default.

### Personal video backgrounds

- Choose a personal video from Photos for the calculator, or an already-imported
  encrypted library video for the private area. The selections are independent.
- Prepare a reduced-size 720p loop from up to the first 30 seconds, with no audio
  track. Original files stay unchanged. Sources above 256 MB are rejected with a
  trimming suggestion.
- Pause background playback in Low Power Mode, Reduce Motion, Reduce
  Transparency, increased contrast, or serious/critical thermal conditions.
- Stop playback while the surface is covered or inactive. Prevent decorative
  playback from keeping the screen awake or routing to an external display.
- Add background softness, replacement, removal, and static-background options.
  The initial Purple Glow background is still; video is opt-in.
- Keep private background sources encrypted. Protected temporary playback copies
  are cleared on leaving or locking. Missing/deleted sources use a still fallback.
- Keep calculator backgrounds separate from encrypted library storage. They are
  visible before unlock and excluded from system backup. Background selections
  are local preferences and are not part of portable library backups.

### Where to customize

- **Calculator:** top-right gear → Glass Tint & Video Background.
- **Library:** Settings → Appearance → Library Glass & Video Background.
  Import a video with Library → + → Photos & Videos before selecting it here.

### Compatibility and recovery

- Preserve bundle ID `studio.n3mo.calc84`, Keychain services, encrypted library
  paths, backup formats, cloud prefixes, and the received-backup inbox.
- Updating an existing library does not rotate its recovery key. Existing
  `.c84backup` archives retain their original keys.
- Choosing a library video as a background does not change its cloud selection
  or Never Upload exclusions. Removing the background does not delete the video.
- The optional Files picker is not claimed fixed for every LiveContainer host.
  Files → Share → LiveContainer → Arithen remains the alternative receipt route.

### Validation

- **92 Swift tests passed**, including playback-policy combinations, video ID
  validation, duration bounds, and background-softness bounds.
- **12 independent Python recovery tests passed.**
- Native iPhone arm64 release build and source-bound IPA inspection passed.
- App icon, name, version/build, expected settings, architecture, backup type,
  privacy manifest, and the copied IPA checksum were checked.
- iPhone/LiveContainer rendering, imports, gestures, power-mode transitions,
  battery use, VoiceOver, and real MEGA/Blomp account transfers remain device
  checks. The downloadable IPA is unsigned.

### Updating

Download `Arithen-0.9.0-test.ipa` and update the existing signed app or LiveContainer
entry/data container after saving a checked external backup and its recovery key.
Keep your existing calculator code. On an empty installation, enter `160160` and
hold `=` to begin setup, then save the new recovery key and choose your own code.

## 0.8.0 · Gallery Motion · Build 12

Included in 0.9.0; not previously published as a separate GitHub release.

- Add native thumbnail-to-viewer zoom on iOS 18+, including a return transition
  to the currently viewed photo; retain standard presentation on iOS 17.
- Separate settled-page state from requested navigation so canceled swipes and
  rapid Previous/Next taps keep the correct item and playback state.
- Keep metadata behind Info or the dedicated Details handle, away from photo
  panning, PDF scrolling, Live Photo interaction, and video scrubbing.
- Cache gallery filtering, grouping, and selection mappings; preserve the visible
  item's offset where possible when switching layouts.
- Add explicit backup preparation, authentication, and import progress labels.
- Respect Reduce Motion in transitions, layout changes, and navigation highlights.

[Detailed 0.8.0 notes](Docs/UPDATE-0.8.0.md)

## 0.7.0 · Fresh Keys for New Libraries · Build 11

Included in 0.9.0; not previously published as a separate GitHub release.

- Generate a fresh recovery secret, encryption key, salt, and library identity
  for every new destination, including setup from existing Files or cloud backups.
- Require acknowledgment and last-eight-character confirmation of the new key.
- Authenticate sources with their original keys, then re-encrypt into an isolated
  staged destination before committing a complete new library.
- Combine multiple backup sources, skip exact-content duplicates, and preserve
  dates, albums, favorites, deleted status, Live Photo associations, and cloud blocks.
- Preserve existing libraries and their keys during updates and later backup imports.
  Source archives remain unchanged; legacy formats remain readable.

[Detailed 0.7.0 notes](Docs/UPDATE-0.7.0.md)

## Earlier releases

See [GitHub Releases](https://github.com/N3moStudio/Calc84/releases) for 0.6.0
and earlier assets and historical release notes.
