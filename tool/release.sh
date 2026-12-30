#!/usr/bin/env bash
# Releases the version in app/pubspec.yaml on GitHub. The app on every phone
# finds it there. Before it: raise the version (0.2.0+2 -> 0.3.0+3), commit and
# push to main.
#
#   bash tool/release.sh "Finds more dates.
#   Looks better."
#
# With --dry everything is built and checked, and nothing is published.
set -euo pipefail
cd "$(dirname "$0")/.."

dry=no
if [ "${1:-}" = --dry ]; then dry=yes; shift; fi
notes=${1:?Say what is new, in quotes}
stop() { echo "Not released: $1" >&2; exit 1; }

version=$(sed -n 's/^version: *//p' app/pubspec.yaml | tr -d '\r')
name=${version%+*}
code=${version#*+}
[[ $name =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $code =~ ^[0-9]+$ ]] ||
  stop "the version in app/pubspec.yaml has to look like 0.3.0+3"
repo=Vignesh150606/W-Assist

if [ $dry = no ]; then
  [ -z "$(git status --porcelain)" ] || stop "commit your changes first"
  git fetch -q origin main
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
    stop "push this commit to main first"
  # Every version needs the same key, or no phone can update.
  [ -f app/android/key.properties ] || stop "app/android/key.properties is missing"
fi

# A phone only takes a version whose number after the + is higher.
last=$(curl -sfL "https://github.com/$repo/releases/latest/download/update.json" |
  sed -n 's/.*"code": *\([0-9]*\).*/\1/p' || true)
[ "$code" -gt "${last:-0}" ] ||
  stop "the number after the + has to be higher than $last"

(cd packages/deadline_engine && dart test -r failures-only)
(cd app && flutter test -r failures-only &&
  flutter build apk --release --target-platform android-arm,android-arm64 </dev/null)

out=app/build/release
rm -rf "$out" && mkdir -p "$out"
apk=$out/DeadlineRadar.apk
cp app/build/app/outputs/flutter-apk/app-release.apk "$apk"

signer=$(ls -d "${ANDROID_HOME:?}"/build-tools/*/ | sort -V | tail -1)
owner=$(java -jar "${signer}lib/apksigner.jar" verify --print-certs "$apk")
if [ $dry = no ] && grep -q "Android Debug" <<<"$owner"; then
  stop "the app is signed with the debug key"
fi

NOTES=$notes python - "$apk" "$name" "$code" "$out/update.json" <<'P'
import hashlib, json, os, sys
apk, name, code, out = sys.argv[1:]
data = open(apk, 'rb').read()
json.dump({'code': int(code), 'name': name, 'size': len(data),
           'sha256': hashlib.sha256(data).hexdigest(),
           'notes': os.environ['NOTES']}, open(out, 'w'), indent=1)
P
echo "$owner" | grep -i "SHA-256"
cat "$out/update.json"; echo
[ $dry = no ] || { echo "Dry run: $apk is ready, nothing was published"; exit 0; }

# Both files at once: a phone never sees one without the other.
gh release create "v$name" "$apk" "$out/update.json" \
  --repo "$repo" --target main --title "Deadline Radar $name" --notes "$notes"
