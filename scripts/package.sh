#!/usr/bin/env bash
# Builds Vega and zips it for a GitHub release: build/Vega-<version>.zip
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"

"$ROOT/scripts/build.sh"

zip_path="$BUILD_DIR/$APP_NAME-$VERSION.zip"
rm -f "$zip_path"
ditto -c -k --keepParent "$APP_PATH" "$zip_path"
echo "Packaged $zip_path"
