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
args=(-project "$sim/ArithenSimulator.xcodeproj" -scheme Arithen
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$sim/DerivedData"
    -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES)

run_step() {
    local name="$1"; shift
    if ! xcodebuild "$@" "${args[@]}" > "$sim/$name.log" 2>&1; then
        grep -E 'error:|failed \(|Test Case .*failed|fatal error' "$sim/$name.log" | head -n 45 || true
        tail -n 20 "$sim/$name.log"
        return 1
    fi
    if [[ "$name" != build ]]; then
        grep -E "Test Case .*passed|Executed .* tests?" "$sim/$name.log" | tail -n 12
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
        run_step providers test-without-building -only-testing:ArithenAppTests/BlompStoreTests \
            -only-testing:ArithenAppTests/MegaStoreTests -only-testing:ArithenAppTests/KoofrStoreTests \
            -only-testing:ArithenAppTests/CloudProbeTests/testOnlyExactProbePathsCanBeRemoved
        for suite in BlompStoreTests MegaStoreTests KoofrStoreTests CloudProbeTests; do
            grep -Fq "Test Suite '$suite' passed" "$sim/providers.log" || {
                echo "Missing or failed provider suite: $suite" >&2
                exit 1
            }
        done
        ;;
    regressions)
        run_step regressions test-without-building -only-testing:ArithenAppTests/DeviceAccessTests \
            -only-testing:ArithenAppTests/BackupPresentationTests -only-testing:ArithenAppTests/FilesImportModelTests \
            -only-testing:ArithenAppTests/MemoryGridTests
        ;;
    setup)
        xcrun simctl launch "$device" com.apple.DocumentsApp
        xcrun simctl addmedia "$device" AppIcon.png
        xcrun simctl install "$device" "$sim/DerivedData/Build/Products/Debug-iphonesimulator/FilesSampleExporter.app"
        failures=0
        for test in testSetupKeyboardAndValidation testSetupKeyboardAndValidationAtLargeText testCalculatorSetupLibraryAndBackupJourneys; do
            xcrun simctl uninstall "$device" studio.n3mo.calc84 || true
            if ! run_step "$test" test-without-building -only-testing:"ArithenUITests/ArithenUITests/$test"; then
                failures=1
            fi
        done
        exit "$failures"
        ;;
    *) echo "Expected build, providers, regressions or setup" >&2; exit 2 ;;
esac
