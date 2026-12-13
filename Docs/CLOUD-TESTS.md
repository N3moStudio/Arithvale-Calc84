# Testing a cloud backup

Branch `codex/arithen-cloud-qa-2026-12-12` separates automated tests,
the optional live-account workflow and the on-device connection check.
Ordinary builds and signed iPhone apps contain no test accounts.

## Test an approved connection on iPhone

In **Settings → Cloud Copies**, choose your approved MEGA or Koofr account.
Tap **Test Connection** and confirm the account. The app creates a 4 KiB
synthetic sample, encrypts it with a temporary key, uploads it under a random
test name, downloads it and verifies the decrypted bytes. Cleanup is limited
to the sample created by this test. A cancellation, network loss or missing
provider proof of ownership can leave encrypted test data behind.

A pass confirms that the account handled this small transfer. Run **Test
Cloud Recovery** separately to verify an actual backup with its recovery key.

## What a green check means

| Check | Evidence | Boundary |
| --- | --- | --- |
| [Arithen cloud verification](https://github.com/N3moStudio/Arithvale-Calc84/actions?query=workflow%3A%22Arithen+cloud+verification%22) | Swift encrypts five disposable archives on a Mac. A fresh Linux runner downloads them, checks SHA-256 and runs independent Python recovery. The artifact expires after one day. | Tests GitHub artifact transport. The fixture key and synthetic originals are public. |
| Provider TLS | Checks the MEGA API certificate and the unsigned Koofr WebDAV authentication challenge. | No sign-in, storage or quota check. |
| Private WebDAV | A temporary HTTPS server on the runner receives three encrypted resources and a catalog from the Swift fixture. New connections read the files back. The test checks original bytes, duplicate-write protection and rejection of corrupted data. | Tests the protocol and Python recovery. The server runs on loopback with an ephemeral certificate and credentials. No cloud account is used. |
| iPhone simulator | Compiles the real adapters, checks controlled HTTP responses, interrupted writes, cleanup and setup navigation. A separate in-memory rehearsal exercises the account test runner. | No real provider data. |
| iPhone Photos | Restores synthetic photos and a video, checks the new Photos assets and inspects the EXIF in exported JPEG copies. Includes an adjusted asset date and missing-date and privacy checks. | The iPhone simulator uses a disposable Photos library. |
| [Validate Arithen source](https://github.com/N3moStudio/Arithvale-Calc84/actions/workflows/validate.yml) on the branch above | Uses each configured test account for real encrypted uploads, fresh reads, reconnect, recovery and cleanup. Missing or incomplete account settings fail the job. | Runs manually. The probe isolates object names, so testing ordinary account catalog discovery and iPhone background behavior still requires a separate device check. |

The iPhone simulator checks the original timestamp, UTC offset, millisecond
precision and GPS removal directly in the generated JPEG. The image stays on
that simulator. A separate iPhone runs the longer setup and accessibility tests.
MEGA and Koofr sign-in checks use a private test Keychain to verify upload
approval after account changes, relaunch, library changes and legacy sign-ins.

The automated suite also covers 5,000 simulated item records, 2,000 encrypted
one-pixel images, interrupted and damaged video parts, selective recovery,
insufficient temporary space and a short synthetic 4K video. The archive
transfer test uses separate local directories for two libraries. Testing
AirDrop delivery, sustained video throughput and battery use requires devices.

## Set up a dedicated account

Use an empty test account and a permanent address you control. Koofr
[removes accounts registered with throwaway addresses](https://koofr.eu/help/create-account/can-I-use-a-disposable-temporary-or-throwaway-email-for-koofr-signup/).
Keep personal passwords, recovery keys, calculator
codes and two-factor codes out of GitHub, issue comments and chat. A session
token gives access to the account. Treat it like a password.

1. Open [GitHub Environments](https://github.com/N3moStudio/Arithvale-Calc84/settings/environments) and choose **arithen-cloud-tests**. Before adding secrets, verify the environment allows only the exact QA branch above and zero tags. Review the latest commit and who can push to that branch. Add a required reviewer if you're working with collaborators.
2. In **Environment secrets**, add the complete set for one or both providers. Use separate secrets for each value. Do not add a secret as a variable or commit it to a file.
3. Open **Actions → Validate Arithen source → Run workflow**. Select the branch above and verify its commit before running. The default branch runs the existing build validation. This branch runs the live check.
4. After testing, revoke the test session or app password and remove the secrets when no longer needed. Check for leftover probe files after an interrupted run.

| Provider | Environment secrets |
| --- | --- |
| Koofr | `KOOFR_TEST_EMAIL` and `KOOFR_TEST_APP_PASSWORD`. Generate a separate [Koofr app password](https://koofr.eu/help/linking-koofr-with-desktops/how-to-generate-an-application-specific-password-in-koofr/). |
| MEGA | `MEGA_TEST_APP_KEY` plus `MEGA_TEST_SESSION` from the official SDK. A session takes precedence. A dedicated account that can sign in without a one-time code can instead use `MEGA_TEST_EMAIL` and `MEGA_TEST_PASSWORD` with the app key. Keep two-factor authentication enabled on personal accounts. |

## What the live test writes

The simulator creates a temporary library with a random recovery key, two
synthetic items and an exclusion. It uploads one eligible object and its catalog,
checks that unchanged content needs no new backup, adds one item and uploads
only the new encrypted object and updated catalog. A second connection reads the
catalog and both objects. The test authenticates the catalog, assembles a portable
archive and restores a new library. It compares both originals byte for byte and
checks the excluded item stayed out.

The simulator maps all four files to random names under
`c84/v1/transfer-probes/<uuid>.bin`. It never reads a personal recovery catalog.
It attempts cleanup on both success and failure, restricted to files it created.
A timed-out, cancelled or interrupted job may leave encrypted test files, empty
folders or items in the provider's trash. Do not remove any real library folders.
A successful run requires the simulator to return a fresh random completion
value after cleanup. Skipped tests and stale results fail this check.

Only the manual job references environment secrets. The live job supplies
credentials only to the configuration check and the probe
runner. The runner strips them from child-process environments and puts the
selected provider's settings in a temporary file inside the disposable simulator.
The test reads and removes it. No live Xcode logs or result bundles are uploaded.

For a real library, use **Test Cloud Recovery** after backup and periodically
afterward. Keep an independent encrypted Files copy and its recovery key in
separate safe places. These checks validate one-way backups. They do not merge
changes between phones.
