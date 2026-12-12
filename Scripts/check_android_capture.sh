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
# Import through the same scoped MediaStore lifecycle as a gallery app. No
# path access, file timestamp or host-side capture time is passed to Android.
collection=content://media/external_primary/images/media
for i in {1..45}; do
    if adb -s "$device" shell content query --uri "$collection" --projection _id 2>&1 | grep -Eq 'No result|Row:'; then
        break
    fi
    sleep 2
done
adb -s "$device" shell content insert --uri "$collection" \
    --bind _display_name:s:ArithenTestCapture.jpg --bind mime_type:s:image/jpeg \
    --bind relative_path:s:Pictures/ --bind is_pending:i:1
pending=$(adb -s "$device" shell content query --uri "$collection" --projection _id:_display_name:is_pending)
id=$(printf '%s\n' "$pending" | sed -nE '/ArithenTestCapture.jpg/s/.*_id=([0-9]+).*/\1/p')
if [[ ! "$id" =~ ^[0-9]+$ ]]; then
    echo "Could not find the temporary MediaStore row: $pending" >&2
    exit 1
fi
item="$collection/$id"
adb -s "$device" shell -T content write --uri "$item" < "$1"
adb -s "$device" shell content update --uri "$item" --bind is_pending:i:0
for i in {1..30}; do
    row=$(adb -s "$device" shell content query --uri "$item" \
        --projection _display_name:datetaken:date_modified:_size:is_pending)
    if [[ "$row" =~ datetaken=[0-9]+ ]]; then break; fi
    sleep 2
done
# Test fixture date 2021-08-11 22:24:35.007 -07:00 is August 12 in UTC.
# Some gallery indexers store only whole seconds. Require the exact UTC second.
python3 - "$row" "$1" <<'PY'
from datetime import datetime
from pathlib import Path
import re
import sys
expected = datetime.fromisoformat("2021-08-11T22:24:35.007-07:00")
row = sys.argv[1]
print("Android MediaStore returned", row or "no matching image")
if "ArithenTestCapture.jpg" not in row or "is_pending=0" not in row or \
        re.findall(r"\b_size=(\d+)", row) != [str(Path(sys.argv[2]).stat().st_size)]:
    raise SystemExit("The media file was not fully imported")
matches = re.findall(r"\bdatetaken=(\d+)", row)
if len(matches) != 1 or int(matches[0]) // 1000 != int(expected.timestamp()):
    raise SystemExit("Android did not index the original capture time")
print("Verified the capture time across midnight, independent of the file timestamp.")
PY
