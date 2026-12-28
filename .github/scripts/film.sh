#!/usr/bin/env bash
# Films what Google asks to see of the foreground service (docs/play-store.md, "Forms"): a person starts a deploy and
# the download of a backup, leaves the app, and both go on in a notification.
set -euo pipefail
# shellcheck source=.github/scripts/beside.sh
. "$(dirname "$0")/beside.sh"

# deployed <service>: waits until its newest deployment runs.
deployed() {
  local state
  for _ in $(seq 1 180); do
    state=$(api GET "/services/$1/deployments?environment=$environment&limit=1" | of 'd[0]["status"]')
    [ "$state" != active ] || return 0
    sleep 1
  done
  echo "it does not run: $state"
  return 1
}
# at <service> <tab>: opens the app there.
at() { adb shell "am start -W -a android.intent.action.VIEW -d 'servera://open?installation=$installation&project=$project&environment=$environment&service=$1&tab=$2' $app" >/dev/null; sleep 4; }
shade() { adb shell cmd statusbar expand-notifications; }

step "A service that takes a while, and a database with something in it"
installation=$(python3 -c 'import sys, urllib.parse as u; print(dict(u.parse_qsl(u.urlsplit(sys.argv[1]).query))["id"])' "$link")
web=$(api POST "/projects/$project/services" '{"name":"web","source":{"type":"image","image":"busybox:1.37"}}' | of 'd["id"]')
api PUT "/services/$web/config?environment=$environment" '{"source":{"type":"image","image":"busybox:1.37"},"build":{},"deploy":{"startCommand":"sh -c \"mkdir -p /www; sleep 20; echo ok >/www/index.html; exec httpd -f -p 80 -h /www\"","healthcheckPath":"/"},"networking":{"port":80},"backup":{}}' >/dev/null
api POST "/services/$web/deployments?environment=$environment" >/dev/null
db=$(api POST "/projects/$project/services" '{"template":"postgres","name":"postgres"}' | of 'd["id"]')
deployed "$web"
deployed "$db"
container=$(docker ps --filter "label=dev.servera.service=$db" --format '{{.Names}}' | head -n 1)
docker exec "$container" sh -c 'PGPASSWORD=$POSTGRES_PASSWORD psql -qh 127.0.0.1 -U postgres -d app -c "create table orders as select g as id, md5(g::text) || md5((g * 7)::text) as reference from generate_series(1, 1200000) g"'
api POST "/services/$db/backups?environment=$environment&wait=true" | of '{k: d.get(k) for k in ("status", "sizeBytes")}'
ok "both run, and there is a backup"

step "Film"
adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS
adb shell settings put system show_touches 1
adb shell cmd notification list | tr -d '\r' | { grep -v "$app" || true; } | while read -r key; do
  [ -z "$key" ] || adb shell "cmd notification snooze --for 3600000 '$key'" </dev/null >/dev/null || true
done
# A backup is there at once over a cable this short: as slow as a phone's own connection it can be seen.
sudo tc qdisc add dev lo root tbf rate 24mbit burst 256k latency 200ms
at "$web" deployments
adb shell screenrecord --bit-rate 6000000 --time-limit 175 /sdcard/film.mp4 &
film=$!
sleep 2
press --starts 'More for '
press Redeploy
press Deploy
sleep 2
adb shell input keyevent KEYCODE_HOME
sleep 1
shade
told 'web is deploying'
sleep 3
picture deploying
told 'web is live'
sleep 2
picture live
adb shell cmd statusbar collapse
sleep 1

at "$db" backups
press --starts 'More for the backup from '
press Download
press Save
sleep 2
adb shell input keyevent KEYCODE_HOME
sleep 1
shade
told 'Downloading a backup'
sleep 2
picture downloading
told '.* saved'
sleep 2
picture saved
adb shell pkill -INT screenrecord
wait "$film" || true
sleep 2
adb pull /sdcard/film.mp4 pictures/film.mp4
ok "filmed"
