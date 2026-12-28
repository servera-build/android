#!/usr/bin/env bash
# Receives real notifications (docs/push.md, "Trying it"): connects the app to a Servera beside the emulator, turns
# notifications on as a person does, and lets services crash while the app is open, away, ended, and the phone asleep.
# They come through the project's relay and Google.
set -euo pipefail
# shellcheck source=.github/scripts/beside.sh
. "$(dirname "$0")/beside.sh"

# The titles of the notifications the app shows now.
titles() {
  adb shell dumpsys notification --noredact | tr -d '\r' | awk -v app="pkg=$app " '
    /NotificationRecord\(/ { ours = index($0, app) > 0 }
    ours && /android.title=String/ { sub(/.*android.title=String \(/, ""); sub(/\)$/, ""); print }'
}
# Waits until the app shows one with this title.
told() {
  local from=$SECONDS
  while [ $((SECONDS - from)) -lt "${2:-90}" ]; do
    if titles | grep -cxF "$1" >/dev/null; then ok "\"$1\" after $((SECONDS - from)) s"; return; fi
    sleep 1
  done
  echo "\"$1\" did not come in ${2:-90} s; shown: $(titles | paste -sd, -)"
  return 1
}
# Deploys a service that ends with an error after 20 seconds, and waits until Servera has seen it.
crash() {
  local id state
  id=$(api POST "/projects/$project/services" "{\"name\":\"$1\",\"source\":{\"type\":\"image\",\"image\":\"busybox:1.37\"}}" | of 'd["id"]')
  api PUT "/services/$id/config?environment=$environment" '{"source":{"type":"image","image":"busybox:1.37"},"build":{},"deploy":{"startCommand":"sh -c \"sleep 20; exit 3\"","restartPolicy":"never"},"backup":{}}' >/dev/null
  api POST "/services/$id/deployments?environment=$environment" >/dev/null
  for _ in $(seq 1 120); do
    state=$(api GET "/services/$id/deployments?environment=$environment&limit=1" | of 'd[0]["status"]')
    [ "$state" != crashed ] || return 0
    sleep 1
  done
  echo "$1 did not crash: $state"
  return 1
}

step "Turn notifications on"
press Settings
press Notifications
picture off
press 'Notifications on this phone'
press Allow
see 'What it gets'
picture on
ok "Google gave the phone an address, the relay a grant, and Servera has both"

step "While the app is open"
press 'What it gets'
# The button is below every kind of event.
for _ in 1 2 3; do adb shell input swipe 400 1900 400 500 200; sleep 1; done
press 'Send a Test'
told Test 30
crash open
told 'open is down'

step "While it is away"
adb shell input keyevent KEYCODE_HOME
crash away
told 'away is down'

step "While its process is ended, as the phone does for memory"
adb shell am kill "$app"
sleep 2
[ -z "$(adb shell pidof "$app")" ] || echo "it still runs"
crash ended
told 'ended is down'

step "While the phone sleeps (Doze)"
adb shell input keyevent KEYCODE_SLEEP
adb shell dumpsys battery unplug
adb shell dumpsys deviceidle force-idle deep
crash asleep
adb shell dumpsys deviceidle get deep
told 'asleep is down'
adb shell dumpsys deviceidle unforce
adb shell dumpsys battery reset
adb shell input keyevent KEYCODE_WAKEUP
sleep 2
picture lock-screen
adb shell wm dismiss-keyguard

step "A tap opens the service"
adb shell cmd statusbar expand-notifications
sleep 2
picture shade
press 'asleep is down'
# Several of one project stand together: the first tap unfolds them.
adb shell dumpsys activity activities | grep "topResumedActivity.*$app" >/dev/null || { picture shade-unfolded; press 'asleep is down'; }
adb shell cmd statusbar collapse
see asleep
picture opened

step "Turn them off"
adb shell input keyevent KEYCODE_BACK
sleep 1
adb shell am force-stop "$app"
adb shell am start -W -n "$app/.MainActivity" >/dev/null
press Settings
press Notifications
press 'Notifications on this phone'
sleep 5
crash quiet
sleep 20
if titles | grep -cxF 'quiet is down' >/dev/null; then echo 'one came after they were turned off'; exit 1; fi
ok "nothing comes any more"
