#!/usr/bin/env bash
# Builds Vega and copies it to /Applications.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"

"$ROOT/scripts/build.sh"

pkill -x "$APP_NAME" 2>/dev/null || true
rm -rf "/Applications/$APP_NAME.app"
cp -R "$APP_PATH" "/Applications/$APP_NAME.app"
echo "Installed to /Applications/$APP_NAME.app"
