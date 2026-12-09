# Shared settings, sourced by the other scripts. Not meant to be run directly.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Vega"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
APP_PATH="$BUILD_DIR/$APP_NAME.app"
