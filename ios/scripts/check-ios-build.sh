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
check_path "PairingCodeManager.swift"
check_path "MasterVideoConfiguration.swift"
check_path "BonjourServiceAdvertiser.swift"
check_path "MasterSRTListener.swift"
check_path "MasterProductionHub.swift"
check_path "SRTMediaProtocol.swift"
check_path "RemoteCameraH264Decoder.swift"
check_path "RemoteCameraSourceManager.swift"
check_path "LocalCameraCapture.swift"
check_path "ProgramCompositionPipeline.swift"
check_path "MasterProductionAudio.swift"
check_path "RNNoiseShim.c"
check_path "RNNoiseShim.h"
check_path "MasterMediaCaptureManager.swift"
check_path "ProgramPublishingManager.swift"
check_path "GraphicsAndOperatorFeatures.swift"
check_path "GraphicsTemplateArchive.swift"
check_path "GraphicsTemplateEditor.swift"
check_path "ProgramLayoutEditor.swift"
check_path "AccountAndAIFeatures.swift"
check_path "PhotographyAndMediaFeatures.swift"
check_path "DesktopSRTOutput.swift"
check_path "CameraPresetManager.swift"
check_path "MediaCatalogManager.swift"
check_path "ProductionSettingsManager.swift"
check_path "SRTTransportShim.c"
check_path "SRTTransportShim.h"
check_path "RemoteCameraNode-Bridging-Header.h"
check_path "src/en_kjv.json"
check_path "iosTests/PairingCodeManagerTests.swift"
check_path "iosTests/BonjourServiceConfigurationTests.swift"
check_path "iosTests/MasterSRTListenerTests.swift"
check_path "iosTests/MasterVideoConfigurationTests.swift"
check_path "iosTests/SRTMediaProtocolTests.swift"
check_path "iosTests/ProgramCompositionPipelineTests.swift"
check_path "iosTests/MasterMediaCaptureTests.swift"
check_path "iosTests/ProgramPublishingTests.swift"
check_path "iosTests/GraphicsAndOperatorFeaturesTests.swift"
check_path "iosTests/RemainingParityTests.swift"
check_path "iosTests/TwinParityTests.swift"
check_path "iosTests/ParityFeatureTests.swift"
check_path "iosTests/MasterProductionAudioTests.swift"
check_path "Assets.xcassets"
check_path "ios/Vendor/libsrt.xcframework"
check_path "ios/Vendor/libssl.xcframework"
check_path "ios/Vendor/libcrypto.xcframework"
check_path "ios/Vendor/rnnoise.xcframework"
check_path "ios/Vendor/include/srt/srt.h"
check_path "ios/Vendor/include/rnnoise.h"
check_path "ios/Vendor/licenses/OpenSSL-LICENSE.txt"
check_path "ios/Vendor/licenses/libsrt-LICENSE.txt"
check_path "ios/Vendor/licenses/RNNOISE-LICENSE.txt"

if [[ "$missing" -ne 0 ]]; then
  echo "Run the iOS dependency build script before generating or checking the Xcode project:" >&2
  echo "  bash ios/scripts/build-dependencies.sh" >&2
  exit 1
fi

echo "iOS build preflight passed."
