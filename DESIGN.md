# Calc84 design

**0.16.0 (32) · review candidate**

The calculator must work immediately, including without access to the library. The locked screen, app switcher, help and notifications must never disclose file names, thumbnails, item counts, codes or recovery material.

## Calculator and library

Use **A** for the candidate. The larger display gives long calculations more space and keeps familiar keys reachable. **B** explores a denser keypad and a compact library toolbar. Build B only in the simulator review configuration with `CALC84_REVIEW_B`. Keep it out of release builds, menus and saved preferences. Compare both to the prior build with the same synthetic data, dimensions, orientation and color scheme.

- A tap on **=** calculates. Only freshly entered digits held on **=** for half a second attempt access. Never use the calculated result for access.
- Prefer clear operator states and a readable error to a clipped expression or stale answer. Leave sufficient padding around the Home indicator and system overlays.
- Expose sorting directly. Distinguish a filtered library from an empty one. Preserve the scroll position when opening an item and returning. Support long press and VoiceOver selection. Make the number selected and the exit action legible.
- Keep import selection, authentication, review, progress and failure visibly separate. Allow cancellation at safe points. Explain whether a partial operation saved anything. Ask before a destructive action and keep a way back where recovery is supported.
- Group Create Backup, Import Backup and Check a Backup together. Identify the account and approval status before cloud transfers. Distinguish checking a backup from adding its contents.

## Settings and appearance

Retain the native navigation stack, system Back button and interactive swipe-back. Use compact grouped sections and a prominent **Make it yours** card leading to `AppearanceRoot`. Preserve the seven themes, Bloom for fresh installs and the existing Titanium migration. Preserve persisted appearance values without exposing retired layout, background, tint or surface selectors.

Use standard Liquid Glass for controls and navigation where supported, with older-iOS material and opaque accessibility fallbacks. Maintain readable foregrounds over artwork. Keep actions and destructive choices distinct through labels, layout and color. Aim for 44 × 44 pt or larger touch targets. Allow Dynamic Type, wrapping and keyboard access. Keep motion short and functional and respect Reduce Motion and Reduce Transparency.

## Review evidence

Use disposable data. Keep paired light and dark captures, gesture paths, visual defects and accessibility findings together with the build, revision and device. Share only approved, sanitized synthetic captures through the public testing workflow. A website screenshot requires separate review for visible secrets and version accuracy.

See the [settings inventory](Docs/SETTINGS-FEATURE-MAP.md), [kit integration](Docs/SETTINGS-ADOPTION.md), [device checks](DEVICE-CHECKS.md) and [prior design history](https://github.com/N3moStudio/Calc84/blob/5774c88f0d419d297ff7fed1351ef5e71911f598/DESIGN.md).
