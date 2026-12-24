#!/bin/bash
# Checks the app: code problems, then all tests. Uses sample data only.
set -euo pipefail
cd "$(dirname "$0")"
flutter pub get
dart analyze lib test
flutter test -j 3 -r failures-only
echo "All checks passed"
