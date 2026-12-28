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

adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS
adb shell cmd uimode night yes
# The status bar as in every store picture: 9:41, full bars, a full battery, nobody's notifications.
adb shell settings put global sysui_demo_allowed 1
bar enter
bar clock -e hhmm 0941
bar network -e wifi show -e level 4 -e fully true
bar network -e mobile show -e datatype none -e level 4 -e fully true
bar battery -e level 100 -e plugged false
bar notifications -e visible false

look warm-up /projects
sleep 4
for size in phone tablet; do
  if [ "$size" = tablet ]; then
    adb shell "wm size 2560x1600; wm density 320"
    sleep 4
  fi
  look "$size-projects" /projects
  look "$size-map" /projects/storefront
  look "$size-service" '/projects/storefront?service=api'
  look "$size-deployments" '/projects/storefront?service=api&tab=deployments'
  look "$size-logs" '/projects/storefront?service=api&tab=logs'
  look "$size-health" '/projects/storefront/health'
  look "$size-state" /projects state
  look "$size-servers" /servers
done
adb shell "wm size reset; wm density reset"
sleep 4

# The notifications, and a deploy followed in one, over the list of projects and on the lock screen.
adb shell "am start -n $app/.MainActivity --ez demo true --es look dark --es at /projects --es show notices" >/dev/null
sleep 4
adb shell cmd statusbar expand-notifications
sleep 2
picture phone-notifications
adb shell cmd statusbar collapse
adb shell input keyevent KEYCODE_SLEEP
sleep 2
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
picture phone-lock-screen
adb shell wm dismiss-keyguard
bar exit
adb logcat -d -b crash >pictures/store/crashes.txt
