set -eu
adb install -r "$RUNNER_TEMP/entrega/FightMascota-0.1.1.apk"
adb shell wm size 1080x2340
adb shell wm density 420
adb shell am start -W -n com.osostudiogames.fightmascota/.GameActivity
for attempt in $(seq 1 24); do
  adb shell uiautomator dump /sdcard/window.xml >/dev/null 2>&1 || true
  if adb shell cat /sdcard/window.xml | grep -q 'Jugar con Luma'; then
    echo 'La app firmada presenta la pantalla de adopción en Android.'
    python3 fight-mascota-app/qa/android-play.py
    exit 0
  fi
  sleep 2
done
exit 1
