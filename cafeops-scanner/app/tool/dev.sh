#!/usr/bin/env bash
# Local test environment: debug build with hot reload, camera always
# simulated (DOCK_SIM). Open http://127.0.0.1:5180/emulator.html
#
# Hot reload: press r here, or run tool/reload.sh (R = hot restart).
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$PATH"
PORT="${PORT:-5180}"
echo "Emulator: http://127.0.0.1:${PORT}/emulator.html"
exec flutter run -d web-server \
  --web-hostname 127.0.0.1 --web-port "$PORT" \
  --dart-define=DOCK_SIM=true --dart-define=DOCK_BUILD=dev \
  --pid-file /tmp/dock-scanner-dev.pid
