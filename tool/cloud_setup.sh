#!/usr/bin/env bash
# Gets the Flutter version this app is checked with. Safe to run again.
set -euo pipefail
version=3.41.9
home=${FLUTTER_HOME:-/opt/fl}
if [ ! -x "$home/flutter/bin/flutter" ]; then
  mkdir -p "$home"
  curl -sSfL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${version}-stable.tar.xz" | tar xJ -C "$home"
fi
git config --global --get-all safe.directory | grep -qxF "$home/flutter" ||
  git config --global --add safe.directory "$home/flutter"
cd "$(dirname "$0")/.."
"$home/flutter/bin/flutter" pub get >/dev/null
echo "Ready. Run: export PATH=$home/flutter/bin:\$PATH"
