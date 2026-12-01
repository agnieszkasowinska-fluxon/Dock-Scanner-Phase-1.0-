#!/usr/bin/env bash
# Release build of the PWA: Flutter web (CanvasKit served from our own host
# so it works offline) plus a Workbox service worker.
# DOCK_BUILD=<label> stamps the build (tool/ship.sh sets commit and time);
# the app shows it on New receiving and build.json reports it.
set -euo pipefail
cd "$(dirname "$0")/.."
label="${DOCK_BUILD:-local}"
flutter build web --release --no-web-resources-cdn --dart-define=DOCK_BUILD="$label"
# The emulator page is a local dev tool; it never ships.
rm -f build/web/emulator.html
printf '{"build": "%s"}\n' "$label" > build/web/build.json
npx --yes workbox-cli@7.4.1 generateSW tool/workbox-config.cjs
cp vercel.json build/web/vercel.json
echo "Built build/web ($label)"
