#!/usr/bin/env bash
# For notify.sh and film.sh, which read it: starts a Servera of its own on this runner and connects the release build
# on the emulator to it. `project` and `environment` are for them.
#
#   <script> <a checkout of servera-build/servera at a release> <the release>
# shellcheck disable=SC2034
app=build.servera.app
servera=$(cd "$1" && pwd)
version=$2
here=$(cd "$(dirname "$0")" && pwd)
kind=$(basename "$0" .sh)
url=http://servera.localhost
jar=$(mktemp)
password=$(openssl rand -hex 16)
mkdir -p pictures

step() { printf '\n▸ %s\n' "$*"; }
ok() { printf '✔ %s\n' "$*"; }
api() { curl -sS --fail-with-body -b "$jar" -c "$jar" -X "$1" "$url/api/v1$2" -H 'Content-Type: application/json' -H "Origin: $url" ${3:+-d "$3"}; }
of() { python3 -c "import json, sys; d = json.load(sys.stdin); print($1)"; }
picture() { adb exec-out screencap -p >"pictures/$kind-$1.png"; }
press() { python3 "$here/press.py" "$@"; sleep 2; }
see() { python3 "$here/press.py" --see "$@"; }
# The titles of the notifications the app shows now.
titles() {
  adb shell dumpsys notification --noredact | tr -d '\r' | awk -v app="pkg=$app " '
    /NotificationRecord\(/ { ours = index($0, app) > 0 }
    ours && /android.title=String/ { sub(/.*android.title=String \(/, ""); sub(/\)$/, ""); print }'
}
# Waits until the app shows one with this title. Not read from the screen: a clock that counts in it keeps that from being read.
told() {
  local from=$SECONDS
  while [ $((SECONDS - from)) -lt "${2:-90}" ]; do
    if titles | grep -cx "$1" >/dev/null; then ok "\"$1\" after $((SECONDS - from)) s"; return; fi
    sleep 1
  done
  echo "\"$1\" did not come in ${2:-90} s; shown: $(titles | paste -sd, -)"
  return 1
}
stack() {
  SERVERA_SERVER_IMAGE=ghcr.io/servera-build/servera-server:$version SERVERA_AGENT_IMAGE=ghcr.io/servera-build/servera-agent:$version \
    SERVERA_POSTGRES_IMAGE="ghcr.io/servera-build/servera-postgres:<major>-<version>" \
    docker compose -f "$servera/deploy/dev/compose.yaml" --env-file "$servera/deploy/dev/.env" "$@"
}
trap '[ $? = 0 ] || { picture failed; adb exec-out cat /sdcard/screen.xml >pictures/$kind-failed.xml; adb logcat -d | grep -E "Firebase|FirebaseMessaging|AndroidRuntime: (FATAL|Process|java|\s+at build)|ActivityManager.*$app" | tail -n 40; stack logs --tail=60 servera-server; }' EXIT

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
