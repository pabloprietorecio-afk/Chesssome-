set -eu
adb install -r "$RUNNER_TEMP/entrega/FightMascota-0.1.0.apk"
adb shell wm size 1080x2340
adb shell wm density 420
adb shell am start -W -n com.osostudiogames.fightmascota/.GameActivity
python3 fight-mascota-device-test/android-play.py
adb exec-out screencap -p > /tmp/fight-device.png
