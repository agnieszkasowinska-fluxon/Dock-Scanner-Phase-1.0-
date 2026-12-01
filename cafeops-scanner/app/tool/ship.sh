#!/usr/bin/env bash
# Ship: from the local emulator to the phone. Checks the code, builds the
# release, tests the build the way a phone uses it (fake camera filming a
# printed barcode, offline start), deploys to production and checks the
# live site. Stops at the first failure; nothing is deployed unless every
# check before it passed.
#
#   tool/ship.sh              all five steps, ends on https://dock-scanner.vercel.app
#   tool/ship.sh --no-deploy  steps 1-3 only (build and QA, no deploy)
set -euo pipefail
cd "$(dirname "$0")/.."

PROD_URL="https://dock-scanner.vercel.app"
deploy=1
[ "${1:-}" = "--no-deploy" ] && deploy=0
steps=$((deploy ? 5 : 3))

step() { printf '\n\033[1m%s/%s  %s\033[0m\n' "$1" "$steps" "$2"; }

# The label the phone shows on New receiving: commit, uncommitted changes, time.
sha="$(git rev-parse --short HEAD)"
dirty="$([ -n "$(git status --porcelain -- .)" ] && echo '+changes' || true)"
export DOCK_BUILD="$sha$dirty $(date '+%b %-d %H:%M')"
echo "Shipping build \"$DOCK_BUILD\""

step 1 "Analyze and unit/widget tests"
flutter analyze
flutter test

step 2 "Release build"
tool/build_web.sh

step 3 "QA on the build"
node tool/qa/check_build.mjs build/web "$DOCK_BUILD"
port=8091
python3 -m http.server "$port" --bind 127.0.0.1 --directory build/web >/dev/null 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true' EXIT
for _ in $(seq 50); do curl -sf "http://127.0.0.1:$port/" >/dev/null && break; sleep 0.2; done
node tool/qa/smoke.mjs "http://127.0.0.1:$port" "$DOCK_BUILD"

if [ "$deploy" = 0 ]; then
  printf '\nBuild passed QA. Not deployed (--no-deploy).\n'
  exit 0
fi

step 4 "Deploy to production"
tool/deploy.sh --prod

step 5 "Checks on the live site"
node tool/qa/check_live.mjs "$PROD_URL" "$DOCK_BUILD"
node tool/qa/smoke.mjs "$PROD_URL" "$DOCK_BUILD"

printf '\n\033[1mLive: %s  (Build %s)\033[0m\n' "$PROD_URL" "$DOCK_BUILD"
echo "On the phone: open Dock Scanner. If New receiving shows an older build,"
echo "tap Reload on the \"A new version is ready\" notice, or close and reopen the app."
