#!/usr/bin/env bash
# Serves the release build locally (no caching headers needed locally; the
# service worker is skipped on localhost).
set -euo pipefail
cd "$(dirname "$0")/../build/web"
exec python3 -m http.server "${PORT:-8080}" --bind 127.0.0.1
