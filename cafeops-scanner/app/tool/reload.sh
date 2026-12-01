#!/usr/bin/env bash
# Hot reload the running dev server (tool/dev.sh). Pass --restart for a
# hot restart (resets app state; use after changing main() or providers).
set -euo pipefail
PID_FILE=/tmp/dock-scanner-dev.pid
[ -f "$PID_FILE" ] || { echo "Dev server isn't running (start tool/dev.sh)."; exit 1; }
if [ "${1:-}" = "--restart" ]; then kill -USR2 "$(cat "$PID_FILE")"; echo "Hot restart sent."
else kill -USR1 "$(cat "$PID_FILE")"; echo "Hot reload sent."; fi
