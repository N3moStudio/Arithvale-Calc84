#!/bin/bash
# One disposable simulator per runner. Live credentials are never supplied here.
set -euo pipefail
sim=.build/simulator
if [[ "${1:-}" == build ]]; then
    brew install xcodegen
    python3 Scripts/prepare_mega.py --simulator
    python3 Scripts/prepare_simulator.py
fi
device=$(cat "$sim/device-id.txt")
args=(-project "$sim/Calc84Simulator.xcodeproj" -scheme Calc84
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$sim/DerivedData"
    -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES)

run_step() {
    local name="$1"; shift
    echo "Running $name"
    if ! xcodebuild "$@" "${args[@]}" > "$sim/$name.log" 2>&1; then
        python3 Scripts/review_gates.py "$sim/$name.log"
        return 1
    fi
    if [[ "$name" != build ]]; then
        grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$sim/$name.log"
    fi
}

case "${1:-}" in
    build)
        xcrun simctl boot "$device" || true
        xcrun simctl bootstatus "$device" -b
        run_step build build-for-testing
        ;;
    providers)
        run_step providers test-without-building -only-testing:Calc84AppTests/CloudHTTPTests \
            -only-testing:Calc84AppTests/MegaStoreTests -only-testing:Calc84AppTests/KoofrStoreTests \
            -only-testing:Calc84AppTests/CloudConsentTests \
            -only-testing:Calc84AppTests/CloudConnectionTests \
            -only-testing:Calc84AppTests/CloudProbeTests/testOnlyExactProbePathsCanBeRemoved
        for suite in CloudHTTPTests MegaStoreTests KoofrStoreTests CloudConsentTests CloudConnectionTests CloudProbeTests; do
            grep -Fq "Test Suite '$suite' passed" "$sim/providers.log" || {
                echo "Missing or failed provider suite: $suite" >&2
                exit 1
            }
        done
        grep -Eq "Test Case .*CloudConsentTests .* passed" "$sim/providers.log"
        ;;
    regressions)
        run_step regressions test-without-building -only-testing:Calc84AppTests/DeviceAccessTests \
            -only-testing:Calc84AppTests/BackupPresentationTests -only-testing:Calc84AppTests/FilesImportModelTests \
            -only-testing:Calc84AppTests/PhotoBackupGuardTests -only-testing:Calc84AppTests/OfflineTransferTests \
            -only-testing:Calc84AppTests/LibraryContentStoreTests \
            -only-testing:Calc84AppTests/MemoryGridTests
        for suite in PhotoBackupGuardTests OfflineTransferTests LibraryContentStoreTests; do
            grep -Fq "Test Suite '$suite' passed" "$sim/regressions.log"
        done
        ;;
    dates)
        run_step dates test-without-building -only-testing:Calc84AppTests/MediaMetadataTests \
            -only-testing:Calc84AppTests/DatedPhotoCopyTests
        for suite in MediaMetadataTests DatedPhotoCopyTests; do
            grep -Fq "Test Suite '$suite' passed" "$sim/dates.log"
        done
        ;;
    photos)
        xcrun simctl addmedia "$device" AppIcon.png
        xcrun simctl uninstall "$device" studio.n3mo.calc84 || true
        run_step photoAccess test-without-building -only-testing:Calc84UITests/Calc84UITests/testPhotoAccessForRestore
        grep -Eq "Test Case .*testPhotoAccessForRestore.* passed" "$sim/photoAccess.log"
        # Keep the same installation after accepting the real picker prompt.
        # Reinstallation or a simctl privacy grant alone can leave read/write
        # access at notDetermined on this runtime.
        run_step photos test-without-building -only-testing:Calc84AppTests/PhotosRestoreTests
        grep -Fq "Test Suite 'PhotosRestoreTests' passed" "$sim/photos.log"
        ;;
    setup)
        failures=0
        for test in testSetupKeyboardAndValidation testSetupKeyboardAndValidationAtLargeText; do
            xcrun simctl uninstall "$device" studio.n3mo.calc84 || true
            if ! run_step "$test" test-without-building -only-testing:"Calc84UITests/Calc84UITests/$test"; then
                failures=1
            fi
        done
        exit "$failures"
        ;;
    journey)
        xcrun simctl launch "$device" com.apple.DocumentsApp
        xcrun simctl addmedia "$device" AppIcon.png
        xcrun simctl install "$device" "$sim/DerivedData/Build/Products/Debug-iphonesimulator/FilesSampleExporter.app"
        xcrun simctl uninstall "$device" studio.n3mo.calc84 || true
        run_step journey test-without-building -only-testing:Calc84UITests/Calc84UITests/testCalculatorSetupLibraryAndBackupJourneys
        ;;
    *) echo "Expected build, providers, regressions, dates, setup, journey or photos" >&2; exit 2 ;;
esac
