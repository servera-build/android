#!/usr/bin/env bash
# Takes the screens for the pictures on Google Play, of the demo in a development build, dark, on the emulator that
# runs. scripts/store-pictures.py makes the pictures of them (docs/play-store.md).
set -euo pipefail
app=build.servera.app
mkdir -p pictures/store
picture() { adb exec-out screencap -p >"pictures/store/$1.png"; }
look() {
  adb shell "am start -n $app/.MainActivity --ez demo true --es look dark --es at '$2' ${3:+--es show $3}" >/dev/null
  sleep 5
  picture "$1"
}
bar() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }

# Sets the emulator's own clock, so that the times in the demo fit the 9:41 of the status bar.
clock() { adb shell "date -u $(date -u +%m%d)$1$(date -u +%y).00" >/dev/null; }
# The status bar as in every store picture: 9:41, a full battery, nobody's notifications.
clean() {
  bar enter
  bar clock -e hhmm 0941
  bar battery -e level 100 -e plugged false
  bar notifications -e visible false
}
signal() {
  bar network -e wifi show -e level 4 -e fully true
  bar network -e mobile show -e datatype none -e level 4 -e fully true
}
notify() {
  adb shell am force-stop "$app"
  adb shell "am start -n $app/.MainActivity --ez demo true --es look dark --es at /projects --es show $1" >/dev/null
  sleep 6
}

adb root
sleep 3; adb wait-for-device
adb shell settings put global auto_time 0
adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS
adb shell cmd uimode night yes
adb shell settings put global sysui_demo_allowed 1
clock 0938
# The demo counts from when the app started, which was at another time.
adb shell am force-stop "$app"
clean
signal

shots() {
  look "$1-projects" /projects
  look "$1-map" /projects/storefront
  look "$1-service" '/projects/storefront?service=api'
  look "$1-logs" '/projects/storefront?service=api&tab=logs'
  look "$1-health" '/projects/storefront/health'
  look "$1-state" /projects state
  look "$1-servers" /servers
}
look warm-up /projects
sleep 4
shots phone

# The emulator's own notifications, about its console and its keyboard, are put off.
adb shell cmd notification list | tr -d '\r' | { grep -v "$app" || true; } | while read -r key; do
  [ -z "$key" ] || adb shell "cmd notification snooze --for 3600000 '$key'" </dev/null >/dev/null || echo "stays: $key"
done
# A deploy that is under way, among the notifications. The signal set above would stand there beside the real one.
bar exit
clean
notify deploys
adb shell cmd statusbar expand-notifications
sleep 3
picture phone-notifications
adb shell cmd statusbar collapse
# A service that is down, on the lock screen, whose clock is the real one. Only the button locks at once.
adb shell locksettings set-disabled false
notify trouble
clock 0941
adb shell input keyevent KEYCODE_POWER
sleep 3
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
picture phone-lock-screen
adb shell wm dismiss-keyguard

adb shell "wm size 2560x1600; wm density 320"
sleep 4
bar exit
clean
signal
shots tablet
# Small again, as a phone that folds: nothing keeps the measures of the large screen.
adb shell "wm size reset; wm density reset"
sleep 4
look folded /projects
bar exit
adb logcat -d -b crash >pictures/store/crashes.txt
