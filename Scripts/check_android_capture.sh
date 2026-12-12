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
sdkmanager --install "emulator" "$image" "platforms;android-35" "build-tools;35.0.0" > "$RUNNER_TEMP/android-install.log" || {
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
# A throwaway gallery app owns the inserted row. Separate adb shell processes
# cannot reliably query pending rows on a newly booted Android instance.
work="$RUNNER_TEMP/arithen-gallery"
mkdir -p "$work"/{classes,dex,assets}
cp "$1" "$work/assets/ArithenTestCapture.jpg"
cd "$work"
platform="$ANDROID_HOME/platforms/android-35/android.jar"
tools="$ANDROID_HOME/build-tools/35.0.0"
cat > AndroidManifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="studio.n3mo.capturetest">
    <uses-sdk android:minSdkVersion="30" android:targetSdkVersion="35"/>
    <application android:allowBackup="false" android:testOnly="true">
        <activity android:name=".CaptureActivity" android:exported="true"/>
    </application>
</manifest>
XML
cat > CaptureActivity.java <<'JAVA'
package studio.n3mo.capturetest;
import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.database.Cursor;
import android.media.ExifInterface;
import android.net.Uri;
import android.os.Bundle;
import android.provider.MediaStore;
import android.provider.MediaStore.MediaColumns;
import android.util.Log;
import java.io.InputStream;
import java.io.OutputStream;
import java.time.OffsetDateTime;

public final class CaptureActivity extends Activity {
    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        new Thread(new Runnable() {
            @Override public void run() {
                try { verify(); }
                catch (Throwable error) { Log.e("ArithenDates", "FAIL", error); }
                finally {
                    runOnUiThread(new Runnable() {
                        @Override public void run() { finish(); }
                    });
                }
            }
        }).start();
    }

    private void verify() throws Exception {
        String name = "ArithenTestCapture.jpg";
        try (InputStream jpg = getAssets().open(name)) {
            ExifInterface exif = new ExifInterface(jpg);
            String wall = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL);
            String zone = exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL);
            Log.i("ArithenDates", "Original EXIF " + wall + " offset " + zone);
            if (!"2021:08:11 22:24:35".equals(wall) || !"-07:00".equals(zone))
                throw new AssertionError("Unexpected original date or offset");
        }

        ContentResolver resolver = getContentResolver();
        ContentValues values = new ContentValues();
        values.put(MediaColumns.DISPLAY_NAME, name);
        values.put(MediaColumns.MIME_TYPE, "image/jpeg");
        values.put(MediaColumns.RELATIVE_PATH, "Pictures/Arithen/");
        values.put(MediaColumns.IS_PENDING, 1);
        Uri uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values);
        if (uri == null) throw new AssertionError("Unable to create a MediaStore entry");
        int size = 0;
        try (InputStream in = getAssets().open(name); OutputStream out = resolver.openOutputStream(uri)) {
            byte[] buffer = new byte[8192];
            int n;
            while ((n = in.read(buffer)) != -1) { out.write(buffer, 0, n); size += n; }
        }
        values.clear();
        values.put(MediaColumns.IS_PENDING, 0);
        if (resolver.update(uri, values, null, null) != 1) throw new AssertionError("Publish failed");
        // No filesystem dates or capture date were passed to MediaStore.
        long expected = OffsetDateTime.parse("2021-08-11T22:24:35.007-07:00").toInstant().toEpochMilli();
        String[] columns = {MediaColumns.DATE_TAKEN, MediaColumns.SIZE, MediaColumns.IS_PENDING};
        for (int attempt = 0; attempt < 30; attempt++) {
            try (Cursor row = resolver.query(uri, columns, null, null, null)) {
                if (row != null && row.moveToFirst() && !row.isNull(0) && row.getInt(2) == 0 && row.getInt(1) == size) {
                    long taken = row.getLong(0);
                    Log.i("ArithenDates", "MediaStore DATE_TAKEN=" + taken + " expected=" + expected + " bytes=" + size);
                    if (taken / 1000 == expected / 1000) {
                        Log.i("ArithenDates", "PASS original UTC second across midnight");
                        return;
                    }
                }
            }
            Thread.sleep(500);
        }
        throw new AssertionError("Android did not index the original capture time");
    }
}
JAVA
javac --release 8 -classpath "$platform" -d classes CaptureActivity.java
"$tools/d8" --min-api 30 --lib "$platform" --output dex classes/studio/n3mo/capturetest/*.class
"$tools/aapt" package -f -M AndroidManifest.xml -I "$platform" -A assets -F gallery.apk
zip -q -j gallery.apk dex/classes.dex
"$tools/zipalign" -f 4 gallery.apk aligned.apk
keytool -genkeypair -keystore ephemeral.jks -alias test -dname CN=ArithenTest -keyalg RSA \
    -validity 1 -storepass android -keypass android
"$tools/apksigner" sign --ks ephemeral.jks --ks-pass pass:android --out signed.apk aligned.apk
adb -s "$device" install -t signed.apk
adb -s "$device" shell am start -W -n studio.n3mo.capturetest/.CaptureActivity
for i in {1..50}; do
    result=$(adb -s "$device" logcat -d -s ArithenDates:I AndroidRuntime:E)
    if [[ "$result" == *'PASS original'* || "$result" == *'ArithenDates: FAIL'* ]]; then break; fi
    sleep 1
done
printf '%s\n' "$result"
grep -q 'PASS original UTC second across midnight' <<< "$result"
