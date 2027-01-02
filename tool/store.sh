#!/bin/bash
# The Play Store version. Only on the owner's computer.
#   tool/store.sh key     makes the upload key (once), asks for a password and shows the fingerprints for Firebase
#   tool/store.sh build   makes the file to upload and checks it
set -euo pipefail
cd "$(dirname "$0")/.."
APP_ID=in.fleet1.logistics
NEEDS="login-store.json maps-store.json"
KEYTOOL="$(command -v "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" keytool | head -1)"
stop() { echo "$1" >&2; exit 1; }
fingerprints() { printf '%s\n' "$1" | "$KEYTOOL" -list -v -keystore android/upload.jks -alias upload 2>/dev/null | grep -E 'SHA1:|SHA256:'; }

case "${1:-}" in
key)
  [ ! -e android/upload.jks ] || stop "android/upload.jks exists already. Google accepts only that one, so it is not replaced."
  read -rsp "New password for the key (at least 12 letters, no spaces): " word; echo
  read -rsp "The same again: " again; echo
  [ "$word" = "$again" ] || stop "The two are not the same."
  [[ ${#word} -ge 12 && "$word" != *[[:space:]\\]* ]] || stop "At least 12 letters, without spaces or backslashes."
  umask 077
  printf '%s\n%s\n' "$word" "$word" | "$KEYTOOL" -genkeypair -keystore android/upload.jks -alias upload -keyalg RSA -keysize 2048 \
    -validity 10000 -dname "O=Shagoon Softech Private Limited, C=IN" 2>/dev/null
  printf 'storeFile=../upload.jks\nstorePassword=%s\nkeyAlias=upload\nkeyPassword=%s\n' "$word" "$word" > android/key.properties
  fingerprints "$word"
  echo "Copy android/upload.jks and the password to a safe place outside this computer. Put the two lines above into Firebase." ;;
build)
  for f in $NEEDS; do [ -s "$f" ] || stop "$f is missing. docs/play-store/README.md in the Fleet-1 repository says what belongs in it."; done
  for f in $NEEDS android/key.properties android/upload.jks; do
    [ -s "$f" ] || stop "$f is missing. Run: tool/store.sh key"
    git check-ignore -q "$f" || stop "$f is not ignored by git. This repository is public, so nothing was built."
  done
  defines=(); for f in $NEEDS; do defines+=("--dart-define-from-file=$f"); done
  flutter build appbundle --release --dart-define=USE_SAMPLE_DATA=false "${defines[@]}"
  file=build/app/outputs/bundle/release/app-release.aab
  unzip -p "$file" base/manifest/AndroidManifest.xml | LC_ALL=C grep -aq "$APP_ID" || stop "The file does not carry the name $APP_ID. Do not upload it."
  "${KEYTOOL%keytool}jarsigner" -verify "$file" 2>/dev/null | grep -q "jar verified" || stop "The file is not signed. Do not upload it."
  echo "Ready: $PWD/$file ($(grep '^version:' pubspec.yaml)). Raise the number after + before the next one." ;;
*) stop "Use: tool/store.sh key   or   tool/store.sh build" ;;
esac
