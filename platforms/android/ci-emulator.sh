#!/bin/bash
# Runs the typing tests on the connected device and prints a small screenshot.
set -u
cd "$(dirname "$0")"
out=app/build/outputs/apk
adb install -r $out/release/app-release.apk && adb install -r $out/androidTest/release/app-release-androidTest.apk || exit 1
# A freshly booted emulator is slow enough for "System UI isn't responding"
# dialogs, which would cover the app.
adb shell settings put global hide_error_dialogs 1
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS > /dev/null
adb logcat -c
sleep 40
result=$(adb shell am instrument -w -r com.kalas.tamiltypewriter.test/androidx.test.runner.AndroidJUnitRunner)
echo "$result" | grep -vE '^INSTRUMENTATION_STATUS: (class|id|numtests|current)'
adb logcat -d -b crash | tail -30
adb logcat -d | grep -E 'ANR in|KalasTamil|am_crash|Displayed com.kalas' | tail -20
adb pull /sdcard/Android/data/com.kalas.tamiltypewriter/files/keyboard.png /tmp/keyboard.png || adb exec-out screencap -p > /tmp/keyboard.png
python3 -c "import PIL" 2>/dev/null || pip install -q pillow
python3 - <<'PY'
import base64, io
from PIL import Image
im = Image.open('/tmp/keyboard.png').convert('RGB'); im.thumbnail((540, 1200))
b = io.BytesIO(); im.save(b, 'JPEG', quality=70)
print('SCREENSHOT', *[base64.b64encode(b.getvalue()).decode()[i:i + 4000] for i in range(0, 200000, 4000)], sep='\nIMG:')
PY
echo "$result" | grep -q '^OK (' 
