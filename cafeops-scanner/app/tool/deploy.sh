#!/usr/bin/env bash
# Deploys build/web to Vercel (project "dock-scanner"). Preview by default;
# pass --prod for production. Run tool/build_web.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."
npx --yes vercel@65.2.0 deploy build/web --project dock-scanner --create-if-missing --yes "$@"
