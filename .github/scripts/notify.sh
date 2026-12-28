#!/usr/bin/env bash
# Receives real notifications (docs/push.md, "Trying it"): starts a Servera of its own on this runner, connects the
# release build on the emulator to it, turns notifications on as a person does, and lets services crash while the app
# is open, away, ended, and the phone asleep. They come through the project's relay and Google.
#
#   notify.sh <a checkout of servera-build/servera at a release> <the release>
set -euo pipefail
app=build.servera.app
servera=$(cd "$1" && pwd)
version=$2
here=$(cd "$(dirname "$0")" && pwd)
url=http://servera.localhost
jar=$(mktemp)
password=$(openssl rand -hex 16)
mkdir -p pictures

step() { printf '\n▸ %s\n' "$*"; }
ok() { printf '✔ %s\n' "$*"; }
api() { curl -sS --fail-with-body -b "$jar" -c "$jar" -X "$1" "$url/api/v1$2" -H 'Content-Type: application/json' -H "Origin: $url" ${3:+-d "$3"}; }
of() { python3 -c "import json, sys; d = json.load(sys.stdin); print($1)"; }
picture() { adb exec-out screencap -p >"pictures/notify-$1.png"; }
press() { python3 "$here/press.py" "$1"; sleep 2; }
see() { python3 "$here/press.py" --see "$1"; }
stack() {
  SERVERA_SERVER_IMAGE=ghcr.io/servera-build/servera-server:$version SERVERA_AGENT_IMAGE=ghcr.io/servera-build/servera-agent:$version \
    docker compose -f "$servera/deploy/dev/compose.yaml" --env-file "$servera/deploy/dev/.env" "$@"
}
trap '[ $? = 0 ] || { picture failed; adb exec-out cat /sdcard/screen.xml >pictures/notify-failed.xml; adb logcat -d | grep -E "Firebase|FirebaseMessaging|AndroidRuntime: (FATAL|Process|java|\s+at build)|ActivityManager.*$app" | tail -n 40; stack logs --tail=60 servera-server; }' EXIT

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

step "Servera $version"
edge=$(sed -n 's/.*servera-edge:\([^}]*\)}.*/\1/p' "$servera/deploy/production/compose.yaml" | head -n 1)
docker pull -q "ghcr.io/servera-build/servera-edge:$edge"
docker tag "ghcr.io/servera-build/servera-edge:$edge" servera/edge:dev
"$servera/scripts/dev-env.sh" >"$servera/deploy/dev/.env"
sudo fuser -k 80/tcp 443/tcp >/dev/null 2>&1 || true
stack up -d --no-build --quiet-pull
for _ in $(seq 1 120); do curl -sf "$url/api/v1/setup" >/dev/null && break; sleep 2; done
token=$(sed -n 's/^SERVERA_SETUP_TOKEN=//p' "$servera/deploy/dev/.env")
api POST /setup "{\"email\":\"owner@example.com\",\"name\":\"Owner\",\"password\":\"$password\",\"setupToken\":\"$token\"}" >/dev/null
made=$(api POST /projects '{"name":"shop"}')
project=$(of 'd["project"]["id"]' <<<"$made")
environment=$(of 'd["environment"]["id"]' <<<"$made")
ok "it runs, with a project"

step "Connect the phone"
adb shell settings put global window_animation_scale 0
adb logcat -c
adb install apk/release/*.apk
# The app speaks without HTTPS only to the phone itself, so the phone's own port leads to the runner's.
adb reverse tcp:8080 tcp:8080
link=$(api POST /account/devices/pairing | python3 -c '
import json, sys, urllib.parse as u
link = u.urlsplit(json.load(sys.stdin)["link"])
print("servera://pair?" + u.urlencode({**dict(u.parse_qsl(link.query)), "url": "http://localhost:8080"}))')
adb shell "am start -W -a android.intent.action.VIEW -d '$link' $app" >/dev/null
press Connect
see shop
ok "connected"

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
