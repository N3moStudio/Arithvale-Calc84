#!/bin/bash
# Use only an isolated GitHub-hosted Linux runner. Never address a developer's phone.
set -euo pipefail
[[ "$GITHUB_ACTIONS" == true && "$RUNNER_ENVIRONMENT" == github-hosted && "$RUNNER_OS" == Linux ]]
[[ "$1" == "$RUNNER_TEMP/capture/ArithenTestCapture.jpg" && -s "$1" ]]
export ANDROID_AVD_HOME="$RUNNER_TEMP/arithen-avds"
mkdir -p "$ANDROID_AVD_HOME"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$PATH"
image="system-images;android-35;google_apis;x86_64"
if [[ ! -w /dev/kvm ]]; then
    # Grant only the temporary runner user access to its virtual machine.
    sudo setfacl -m "u:$(id -un):rw" /dev/kvm
fi
sdkmanager --install "emulator" "$image" > "$RUNNER_TEMP/android-install.log" || {
    tail -n 20 "$RUNNER_TEMP/android-install.log"
    exit 1
}
echo no | avdmanager create avd --name ArithenDates --package "$image" --device pixel_6
device=emulator-5554
adb start-server
emulator -avd ArithenDates -port 5554 -no-window -no-snapshot -no-boot-anim \
    -no-audio -gpu swiftshader_indirect -camera-back none -camera-front none \
    > "$RUNNER_TEMP/android.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for i in {1..150}; do
    if ! kill -0 "$pid" 2>/dev/null; then tail -n 40 "$RUNNER_TEMP/android.log"; exit 1; fi
    if [[ "$(adb -s "$device" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then
        break
    fi
    sleep 2
done
[[ "$(adb -s "$device" shell getprop sys.boot_completed | tr -d '\r')" == 1 ]]
adb -s "$device" shell input keyevent 82
adb -s "$device" shell mkdir -p /sdcard/DCIM/Camera
path=/sdcard/DCIM/Camera/ArithenTestCapture.jpg
# Reset the filesystem timestamp to ensure the embedded EXIF is the only source.
touch "$1"
adb -s "$device" push "$1" "$path"
adb -s "$device" shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$path"
for i in {1..30}; do
    row=$(adb -s "$device" shell content query --uri content://media/external/images/media \
        --projection _display_name:datetaken:date_modified | grep -F 'ArithenTestCapture.jpg' || true)
    if [[ "$row" == *datetaken=* ]]; then break; fi
    sleep 2
done
# Test fixture date 2021-08-11 22:24:35.007 -07:00 is August 12 in UTC.
# Some gallery indexers store only whole seconds. Require the exact UTC second.
python3 - "$row" <<'PY'
from datetime import datetime
import re
import sys
expected = datetime.fromisoformat("2021-08-11T22:24:35.007-07:00")
row = sys.argv[1]
print("Android MediaStore returned", row or "no matching image")
matches = re.findall(r"\bdatetaken=(\d+)", row)
if len(matches) != 1 or int(matches[0]) // 1000 != int(expected.timestamp()):
    raise SystemExit("Android did not index the original capture time")
print("Verified the capture time across midnight, independent of the file timestamp.")
PY
