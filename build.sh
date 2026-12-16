#!/bin/bash
# The build steps of QuaX, shared by the CI, the release and the F-Droid recipe
# (fdroid/com.teskann.quax.yml), so that they all build the same APKs. Uses the flutter and dart
# found in the PATH.
#
#   ./build.sh sources          generates the icons, fetches the dependencies, generates the sources
#   ./build.sh release [ABI…]   builds the release APKs into build/app/outputs/release: the
#                               universal one and one per ABI, or only the ABIs given
#                               (x86_64, armeabi-v7a, arm64-v8a)
set -euo pipefail
cd "$(dirname "$0")"

RELEASE_DIR=build/app/outputs/release

sources() {
  python3 -m venv .venv
  .venv/bin/pip install --require-hashes -r requirements.txt
  .venv/bin/python generate_icons.py

  flutter config --no-analytics
  flutter pub get --enforce-lockfile
  dart run dart_pubspec_licenses:generate
  dart run intl_utils:generate
  dart run flutter_iconpicker:generate_packs --packs material
}

target_platform() {
  case "$1" in
    x86_64) echo android-x64 ;;
    armeabi-v7a) echo android-arm ;;
    arm64-v8a) echo android-arm64 ;;
    *) echo "Unknown ABI: $1" >&2; exit 1 ;;
  esac
}

build_abi() {
  local platform
  platform=$(target_platform "$1")
  flutter build apk --release --no-tree-shake-icons --split-per-abi --target-platform="$platform"
  mv build/app/outputs/apk/release/*.apk "$RELEASE_DIR"
}

release() {
  mkdir -p "$RELEASE_DIR"
  if [ $# -eq 0 ]; then
    flutter build apk --release --no-tree-shake-icons
    mv build/app/outputs/apk/release/*.apk "$RELEASE_DIR"
    set -- x86_64 armeabi-v7a arm64-v8a
  fi
  for abi in "$@"; do
    build_abi "$abi"
  done
}

command="${1:-}"
shift || true
case "$command" in
  sources) sources ;;
  release) release "$@" ;;
  *) echo "Unknown command: $command" >&2; exit 1 ;;
esac
