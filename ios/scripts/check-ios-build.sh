#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

missing=0

check_path() {
  local path="$1"
  if [[ ! -e "$ROOT_DIR/$path" ]]; then
    echo "::error::Missing iOS build path: $path" >&2
    missing=1
  fi
}

check_path "ios/project.yml"
check_path "Info.plist"
check_path "MultiCameraProductionApp.swift"
check_path "RemoteCameraNode.swift"
check_path "RemoteCameraEffects.swift"
check_path "SRTTransport.swift"
check_path "SRTTransportShim.c"
check_path "SRTTransportShim.h"
check_path "RemoteCameraNode-Bridging-Header.h"
check_path "Assets.xcassets"
check_path "ios/Vendor/libsrt.xcframework"
check_path "ios/Vendor/libssl.xcframework"
check_path "ios/Vendor/libcrypto.xcframework"
check_path "ios/Vendor/include/srt/srt.h"
check_path "ios/Vendor/licenses/OpenSSL-LICENSE.txt"
check_path "ios/Vendor/licenses/libsrt-LICENSE.txt"

if [[ "$missing" -ne 0 ]]; then
  echo "Run the iOS dependency build script before generating or checking the Xcode project:" >&2
  echo "  bash ios/scripts/build-dependencies.sh" >&2
  exit 1
fi

echo "iOS build preflight passed."
