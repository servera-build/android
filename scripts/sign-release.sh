#!/usr/bin/env bash
# Signs the bundle of a release for Google Play with the upload key of this computer (docs/play-store.md):
#   scripts/sign-release.sh app-release.aab
# Makes the key the first time. It and its password stay in ~/.servera-android.
set -euo pipefail
[ $# = 1 ] && [ -f "$1" ] || { sed -n '2,4p' "$0" | cut -c3- >&2; exit 2; }
bundle=$1
home=${SERVERA_ANDROID_KEYS:-$HOME/.servera-android}
key=$home/upload.jks
word=$home/upload.password
export JAVA_HOME=${JAVA_HOME:-$(ls -d /opt/homebrew/opt/openjdk@21 "/Applications/Android Studio.app/Contents/jbr/Contents/Home" 2>/dev/null | head -n 1)}
tool() { "$JAVA_HOME/bin/$1" "${@:2}"; }

umask 077
mkdir -p "$home"
if [ ! -f "$key" ]; then
  openssl rand -base64 33 | tr -d '\n' >"$word"
  tool keytool -genkeypair -keystore "$key" -storetype PKCS12 -storepass:file "$word" -alias upload \
    -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Servera, O=Servera"
  echo "Made $key. Keep a copy of it and of $word somewhere safe."
fi

signed=${bundle%.aab}-signed.aab
tool jarsigner -keystore "$key" -storepass:file "$word" -sigalg SHA256withRSA -digestalg SHA-256 -signedjar "$signed" "$bundle" upload >/dev/null
tool jarsigner -verify "$signed" | grep -q 'jar verified'
echo "Signed: $signed"
echo "The upload key's fingerprint:"
tool keytool -list -v -keystore "$key" -storepass:file "$word" -alias upload | grep 'SHA256:'
