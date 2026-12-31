# iOS Feature-Parity Audit and Implementation Plan

**Audit date:** 2026-12-30
**Scope:** Read-only inspection of Android and iOS source, project configuration,
documentation, tests, and CI. No Android or iOS implementation files were
changed for this audit.

## Executive summary

The Android app is the current Master Production application. It has a
multi-camera production screen, incoming SRT camera feeds, local camera
capture, audio production, program encoding, RTMP publishing, local recording
and clips, graphics/templates, Bible lookup, and additional operator/account
features.

The iOS app now contains a Master Production Hub and Remote Camera Node.
The Master side includes SRT listening, remote H.264 decoding, local capture,
composition, audio mixing, AVAssetWriter media capture, HaishinKit RTMP/RTMPS
publishing integration, graphics/templates and typed KJV lookup. These features
are source-implemented and require macOS/device verification.

An iOS build could not be run in this Windows workspace. Xcode, XcodeGen,
SwiftPM package resolution and macOS device/simulator tools are unavailable.
The repository has a macOS simulator workflow and an iOS unit-test target with
13 test files, but neither was executed here.

## 1. Project and architecture assessment

### iOS

- `MultiCameraProductionApp.swift` defines the app entry, role launcher,
  functional Master Production Hub screen, Remote Camera Node screen, and
  SwiftUI presentation for the production services.
- `RemoteCameraNode.swift` owns a serial capture queue, `AVCaptureSession`,
  hardware H.264 encoding through VideoToolbox, Bonjour browsing, connection
  setup, and video message production. It configures the back camera for
  1920x1080 at 30 fps and requests a 4 Mbps H.264 target.
- `RemoteCameraEffects.swift` provides Core Image low-light adjustment and
  manual image controls, including exposure/shadow/color adjustments and
  stylized effects.
- `SRTTransport.swift` serializes SRT operations on dispatch queues and
  supports Remote Camera Caller and Master Listener lifecycles.
- `SRTTransportShim.c/.h` wraps the existing libsrt startup, Caller, Listener,
  accept, send, receive, close, and last-error APIs.
- `ios/project.yml` defines one iOS 15 application target. It links
  AVFoundation, Core Image, Core Video, VideoToolbox, and generated SRT/OpenSSL
  XCFrameworks. The project is generated with XcodeGen.
- `ios/scripts/build-dependencies.sh` builds pinned OpenSSL 3.5.4 and Haivision
  SRT 1.5.4 for device and simulator from source. Android `.so` files are not
  reusable iOS dependencies.
- `Info.plist` declares camera, microphone, and local-network usage strings
  and the `_multicam-srt._tcp` Bonjour service.

### Android

The Android tree separates production into substantial packages:

- `network/`: SRT Caller/Listener, media protocol and reassembly, H.264 decode
  and encoding, camera node, desktop program output, RTMP publishing, and
  connection status.
- `preview/`: local camera inputs, multi-input preview, orientation, and
  program-layout editing.
- `audio/`: microphone and USB/wired routing, remote audio, music, mixing,
  processing, analysis, and program-audio output.
- `production/`: Master screen, recording, clips/library, Bible lookup, and AI
  assistant/model support.
- `graphics/`: overlay models, template persistence, behavior, animation, and
  rendering support.
- Additional app modules include photography, settings, sign-in/account,
  subscription, and feedback flows.
- Native C/C++ and JNI support the renderer, SRT, RTMP, RNNoise, and optional
  AI implementation.

Android targets API 24+ with compile SDK 36, Gradle, Java 17, and optional
native-build configuration. The source tree has 35 JVM unit-test files and one
instrumentation benchmark. Those are Android tests and do not validate iOS
behavior.

## 2. Android-to-iOS feature comparison

“Partially implemented” means there is relevant iOS code, not that the
end-to-end iOS feature is currently build-verified.

| Android capability | Android status from source/docs | iOS status | Notes |
|---|---|---|---|
| App roles and Master Production | Functional Master and Remote Camera entry points | **Implemented but not physically verified** | iOS has functional role launcher and Master Hub state/navigation. |
| Remote Camera video node | Camera capture, H.264, SRT, effects, and Master connection | **Implemented but not physically verified** | iOS captures and sends video, but Android/iOS interop and device builds remain unverified. |
| Incoming remote cameras | Android Master Listener, camera connections, H.264 decode, and preview inputs | **Implemented but not physically verified** | iOS listener, protocol parser, decoder and preview grid exist; hardware interop is unverified. |
| Local Master camera and program composition | Camera2 inputs, preview compositor, layouts, and selected program source | **Implemented but not physically verified** | AVFoundation capture and Core Image composition support 720p/1080p output at 24–30 fps; recording and RTMP use the selected output format. |
| Production audio | Shared microphone capture, device routing, audio processing/mix, AAC output | **Implemented but not physically verified** | iOS capture, mixing, preferred 44.1/48 kHz input rate, route handling, interruption recovery and shared output exist; the actual USB formats remain device-negotiated and hardware A/V sync is unverified. Optional live AI analysis uses the existing mixed program stream only when enabled. |
| Local recording and manual clips | Shared H.264/AAC program output, asynchronous MP4 writers, clips and library | **Implemented but not physically verified** | iOS uses a SQLite metadata catalog with legacy JSON migration, orphan/interrupted-file recovery, corrupt status, rename synchronization, a 30-second finalization watchdog, pause timestamp rebasing, storage warnings/blocking, and native share-sheet metadata. Playback, device stability, recovery and sharing remain unverified on hardware. |
| RTMP publishing | Android program output with RTMP destinations and status | **Implemented but not physically verified** | HaishinKit 2.1.2, Keychain destinations, selectable bitrate profiles, thermal/FPS caps and network-interface status are integrated; no external publishing test occurred. |
| Master-to-desktop SRT output | Android Caller sends raw, video-only H.264 Annex-B to a discovered desktop Listener | **Implemented but not physically verified** | iOS Bonjour/SRT output now sends video-only H.264 Annex-B at 1280x720/30 fps, matching the Android contract. |
| Camera controls, switching, presets, autopilot, diagnostics | Android camera settings/capability probing, persistent controls, source selection, automatic switching and remote-source status | **Implemented but not physically verified** | iOS probes per-device ISO/shutter/focus/white-balance/zoom support, stores device-scoped presets, offers local and Remote Camera Node controls, composes multi-input layouts, tracks signal loss and frame diagnostics, and suspends/refreshes autopilot across source and app-state changes. Android's current SRT media contract does not define remote camera-control messages; controls remain device-local rather than introducing a new wire protocol. |
| Graphics, overlays, templates, animation, QR | Android template model, persistence, editor/renderer, ZIP backup, and live graphics | **Partially implemented; not physically verified** | iOS has drag/resize editing, image assets, favorites, previews, Android-format ZIP share/backup/restore, ticker/countdown/credits/sponsor rotation, core animations, multi-input preset/custom layouts, replay labels, moving particles, and audio-driven waveform/equalizer/background effects. Program source changes now support the 12 Android transition choices; effect timing, ZIP interop and render performance still need macOS/device validation. |
| Bible lookup and references | Android bundles KJV and supports typed/spoken references and guarded AI actions | **Implemented but not physically verified** | Typed lookup and overlays work with local KJV data; speech now looks up references locally even with AI disabled. AI display/clear/sermon-point/autocam actions are permission-gated and persisted. |
| Photography mode | Android has a separate camera/photo workflow with templates and premium gating | **Implemented but not physically verified** | iOS now includes a draggable/resizable text and multi-logo event-template editor, persistent selection, logo assets, Android-shaped `template.json` ZIP import/export, AVFoundation preview/capture, filters, gallery and deletion; camera access and capture require Premium entitlement. Android archive interop and device verification remain. |
| Settings, account, subscriptions, feedback | Android includes account/session restore, daily recording caps, subscription checkout, streaming destination entitlements, AI/audio preferences, and feedback | **Implemented subset; macOS/device verification pending** | iOS now caches non-secret profile/entitlement metadata until the next local 6 a.m. boundary, refreshes on app return, preserves Keychain sessions on transient failures, and clears them only after HTTP 401. Free access is capped at two cameras, zero publishing destinations, and 600 recording seconds per local `yyyyMMdd` day; premium recording is uncapped and publishing destinations are entitlement-checked when saved and started. Checkout URLs must be HTTPS and the app refreshes account status on return. Account tokens, provider keys, and RTMP stream keys remain in Keychain; new writes use device-only accessibility, and existing account/provider keys are upgraded when restored. Production JSON settings tolerate missing fields and now drive program resolution/frame rate and audio monitoring. Android's Do Not Disturb toggle has no equivalent public iOS API and remains explicitly unsupported; backend checkout callbacks, account lifecycle, and publishing enforcement still need device/server verification. |
| Offline Whisper | Source retained, but Android docs say Local Whisper is disabled, controls are hidden, and saved selection is forced Off | **Disabled on Android** | Not a current parity requirement. Do not treat source presence as an enabled feature. |
| RNNoise | Optional Android backend; disabled by default pending device/audio-quality validation | **Implemented but not physically verified** | iOS builds the same pinned Xiph RNNoise revision and processes 48 kHz mono frames; native fallback uses iOS voice processing. Android `NoiseSuppressor` is a platform effect with no identical iOS API, so exact system-noise-suppression parity is unavailable. Listening and performance tests remain. |
| Android platform mechanisms | Camera2, MediaCodec, MediaMuxer, MediaStore, Android services/JNI | **Not applicable to iOS implementation** | Port the user-visible behavior with iOS-native APIs; do not port Android classes or binary libraries. |

### SRT compatibility requirements

The documentation and source identify two distinct SRT flows:

1. **Remote camera to Android Master:** The Master advertises `SMSTUDIO` as
   `_multicam-srt._tcp.` (default port 9000). The pairing passphrase is the
   lowercase SHA-256 hex digest of `SMSTUDIO-SRT-v1:<six-digit-code>`, with a
   16-byte SRT key length. Camera video is application-framed H.264 Annex-B
   with timestamps and optional orientation fields. Messages larger than the
   SRT live payload cap use the existing 16-byte fragment header and 1,300
   bytes of fragment payload under the 1,316-byte message cap. Android's Master
   sends a 37-byte Master video-configuration message after accepting a
   connection.
2. **Android Master program to desktop:** Android discovers
   `SMSTUDIO-DESKTOP` / `_smstudio-desktop._tcp.`, connects as a Caller, and
   sends raw H.264 Annex-B chunks only. This path has no application header,
   audio, container, or sender timestamp. It is not the camera-to-Master
   protocol.

The iOS Remote Camera Node currently browses `_multicam-srt._tcp.`, derives the
same pairing passphrase, sends type-1 video messages, and fragments them using
the application fragment magic. This is promising source-level compatibility,
not proof of a working interop path. Add byte-level protocol tests and test
against an Android Master before relying on it.

## 3. Existing iOS build status, bugs, and blockers

### Build status

- **Build result:** Not verified in this environment.
- `xcodebuild` is unavailable on Windows. The iOS build and simulator tests
  require macOS/Xcode.
- The expected `ios/Vendor` SRT/OpenSSL XCFrameworks, SRT headers, and license
  files are absent in this worktree. The iOS preflight script cannot be run
  here because Bash is unavailable; based on its explicit required paths, it
  would fail until the dependency script has generated those inputs.
- `.github/workflows/ios-simulator.yml` installs XcodeGen, builds dependencies,
  runs the preflight, generates the project, and builds/tests the simulator app
  on `macos-15`.
- The iOS XCTest target covers pairing, media protocols, production settings,
  audio, graphics/Bible, media capture, and publishing.

### Build verification status

The iOS source tree is generated by XcodeGen and includes an XCTest target,
but this Windows workspace cannot compile or link Apple SDK symbols. The former
`RemoteCameraNode.updateEffects(_:)` scope blocker has been corrected.

### Architectural and operational risks

- The single iOS app source currently combines navigation, UI, view-model
  state, and delegate implementation. Master features should be added behind
  separate models/services rather than further enlarging that file.
- SRT send/receive is serialized and bounded. Master Listener/accept/receive
  lifecycle is implemented; Android device interoperability remains unverified.
- The iOS Remote Camera Node currently uses fixed 1080p/30 capture and exposes
  device-local camera controls. Android's compatible SRT media contract has no
  camera-control message channel; no incompatible control protocol is added.
- iOS has a shared composed video and mixed audio program output feeding
  preview, recording, clips, and publishing through separate consumers.
  Encoder behavior, A/V sync, and sustained load still require device testing.
- Audio introduces microphone permission, AVAudioSession route changes,
  interruptions, timestamps, drift, and background behavior.
  `NSMicrophoneUsageDescription` is declared.
- Recording and clips now use a SQLite catalog, recoverable orphan scanning,
  explicit interrupted/corrupt states, timestamp-rebased pause/resume,
  finalization watchdogs, and low-storage thresholds. File salvage after an
  unfinalized MP4 and sustained low-storage behavior still require device tests.
- Graphics ZIP import/export follows Android's version-1 manifest and asset
  paths. The iOS renderer is a native Core Image/UIKit implementation; Android
  animation timing and platform drawing are not copied directly. Local and
  connected remote camera frames feed the selected multi-input layout; audio-
  reactive visualizers and moving particles are implemented, with performance
  still unverified on physical devices.
- The Android repository has existing local changes in the worktree (including
  an `android` path marked modified by Git). This audit did not inspect or alter
  those changes; keep Android read-only in follow-up work.

## 4. Original staged acceptance criteria

The following stage table and Stage 1 plan preserve the original audit
requirements. They are historical acceptance criteria, not a current source
gap list. The latest identified source gaps around AI actions, spoken KJV
lookup, photography entitlement, production settings, audio-reactive graphics,
and desktop SRT format have implementation updates; Mac CI and physical-device
validation remain outstanding.

The stages below follow the requested order. Each stage depends on completing
the earlier acceptance criteria. The named files are likely touchpoints, not a
commitment to put all new code into existing monolithic files.

| Stage | Dependencies and likely files | Main risks | Acceptance criteria |
|---|---|---|---|
| **1. Master Production foundation** | First restore a buildable iOS baseline. Then add Master state/navigation, pairing-code lifecycle, SRT Listener and Bonjour registration. Likely: `MultiCameraProductionApp.swift`, new Master model/service files, `SRTTransport.swift`, `SRTTransportShim.c/.h`, `Info.plist`, `ios/project.yml`, iOS test target/workflow. | Existing `updateEffects` compile blocker; SRT Listener lifecycle and socket options; maintaining encryption, Bonjour type, port, and control-message compatibility; permission and cancellation races. | Mac simulator build passes. Master generates a six-digit code, derives the existing passphrase, binds an SRT Listener, advertises `SMSTUDIO` / `_multicam-srt._tcp.` on the selected port, reports connection/error states, and sends the exact existing Master video-configuration message. Add tests for pairing and protocol encoding. |
| **2. Remote camera input and multi-camera preview** | Stage 1 listener; exact Android `SrtMediaProtocol` and `MasterVideoConfig` behavior. Likely new Swift protocol/reassembly/decoder types, Master model, preview views, and test target. | Fragment loss/order/size validation; H.264 parameter-set and keyframe handling; decoder lifecycle; Android orientation variants; bounded buffering and reconnect. | Unit tests cover message parsing, fragments, invalid metadata, and limits. An Android camera can connect with the same code and render video in an iOS Master preview; disconnect removes/stales the input correctly. |
| **3. Local camera input and program composition** | Stable remote-feed model and preview. Likely new AVFoundation capture, source-selection, and compositor components; `ios/project.yml` framework settings if needed. | Device format variation, portrait/landscape/mirroring, frame pacing, compositing cost, thermal behavior, and keeping preview separate from program output. | iOS local camera and remote inputs can be selected as program sources; source/layout/orientation behavior is deterministic; simulator build plus physical-device capture and sustained-preview checks pass. |
| **4. Production audio** | Stage 3 program timing and selected source. Likely new audio capture/mixer/encoder components, `Info.plist`, settings UI, and program pipeline. | Audio permission and route changes, interruptions, 44.1/48 kHz conversion, timestamps/drift, backgrounding, microphone monitoring/feedback, and protocol decisions for remote camera PCM. | Tests cover timestamp/state logic and PCM block handling. Physical-device checks cover mic/USB/Bluetooth/wired routes supported by product, interruption/recovery, A/V sync, and repeated route changes. Expose status/errors; do not claim Android noise-reduction parity without an iOS backend and listening tests. |
| **5. Recording and manual clips** | Implemented in `MasterMediaCaptureManager.swift`, `MediaCatalogManager.swift`, `MultiCameraProductionApp.swift`, and `ios/project.yml` using AVAssetWriter and system SQLite. | Device-level duration/codec validation, prolonged storage pressure, watchdog behavior, and whether an interrupted MP4 can be salvaged. | Source includes independent bounded writers, timestamp rebasing, SQLite/legacy migration, orphan recovery, status reporting, storage thresholds, metadata-aware sharing, and finalization timeout. Simulator XCTest and physical-device recording/recovery tests remain required. |
| **6. Program publishing** | Stable shared program video/audio output and source switching. Likely new RTMP publisher and destination/status UI; separate SRT desktop-output client; Bonjour declarations; build dependencies and license review. | RTMP library/platform support and license; destination secrets; bitrate adaptation; retry/backpressure; preserving the distinct desktop SRT contract (raw video-only Annex-B, not camera messages). | RTMP publishes the composed H.264/AAC program with visible destination status. Separately, desktop SRT discovers the exact service, uses existing pairing encryption, and sends the Android-compatible raw video-only output. Test with actual receivers; do not infer success from socket connection alone. |
| **7. Graphics, templates, Bible, and operator features** | Stable composition/rendering and program output; product decisions for ancillary parity. Likely new SwiftUI/Metal/Core Animation components, template repository/importer, KJV repository, camera controls, and photography/settings flows. | Cross-platform schema/versioning, text/image rendering performance, animation timing, KJV asset licensing/distribution, account/entitlement backend compatibility, and scope expansion. | Approved graphics/templates render consistently in preview and program output; template import/export is explicitly versioned/tested; KJV reference lookups are tested against permitted data; operator features expose accessible controls/status. Photography and account/subscription features are included only after product scope/backend requirements are confirmed. |
| **8. Final parity and release hardening** | All approved stages; macOS CI and supported physical devices. Likely all iOS targets, tests, CI workflow, `ios/BUILDING.md`, and a final parity checklist. | Simulator cannot validate camera/audio hardware, network discovery, sustained thermal load, or signing/distribution. | Mac CI runs dependency build, preflight, XcodeGen, simulator build, and iOS unit tests. Physical-device matrix covers SRT Android/iOS interop, Bonjour, camera orientation, audio routes, recording/publishing, interruption/reconnect, resource pressure, and release signing. Every deferred item is documented; no untested behavior is marked verified. |

### Original Stage 1 implementation plan (superseded)

The original plan below is retained for protocol context. Its implementation
steps have since been completed in the iOS source tree.

1. On a Mac or hosted macOS runner, generate the SRT/OpenSSL XCFrameworks,
   run `ios/scripts/check-ios-build.sh`, and establish the current Xcode build
   result.
2. Correct the `RemoteCameraNode.updateEffects(_:)` placement issue as the
   minimum build-baseline repair, add a focused regression check if practical,
   and confirm the existing Remote Camera Node still builds.
3. Add a small, testable Master state/service layer rather than placing
   networking logic in the SwiftUI view.
4. Implement only the existing Master-to-camera connection contract:
   six-digit secure pairing code, existing hash/key length, SRT Listener,
   `_multicam-srt._tcp.` Bonjour registration, and the existing 37-byte Master
   video-configuration message. Do not define new message types or begin
   decoding/compositing media in this stage.
5. Add pure unit tests for pairing derivation, exact configuration-message
   bytes, and Master start/stop/error state. Update build instructions and CI
   to run those tests.
6. Validate with an Android camera node on a physical local network before
   claiming end-to-end Stage 1 acceptance. The Android project remains
   read-only.

**Stage 1 exit gate:** Mac build and focused tests pass; existing iOS Remote
Camera Node still builds; iOS Master advertises the expected service, accepts
an encrypted Android camera connection with the matching code, and sends the
existing configuration message. This end-to-end gate has not been run on a
Mac/Android device and remains a verification item.

## 5. Testing strategy

1. **Build baseline and CI:** On macOS, build pinned native dependencies, run
   the iOS preflight, generate the Xcode project, build the simulator target,
   and run the existing iOS unit-test target. Keep CI as the reproducible baseline.
2. **Pure unit tests:** Pairing/passphrase behavior; exact SRT message bytes;
   fragment reassembly and malformed-input limits; orientation/config mapping;
   timestamp/audio block logic; recording/clip state transitions; template and
   Bible parsing.
3. **Transport integration:** Test caller/listener encryption, matching and
   incorrect pairing codes, connection closure, bounded sends/receives,
   discovery, reconnect, and protocol interoperability against an unchanged
   Android build.
4. **Simulator UI tests:** Role navigation, permission-denied/error states,
   settings accessibility, and model-driven state changes. Simulator tests do
   not substitute for camera/audio hardware tests.
5. **Physical-device matrix:** iOS-to-Android and Android-to-iOS discovery and
   feeds; supported local/remote camera combinations; orientation; audio routes
   and interruptions; A/V sync; recording/clips and low storage; RTMP and
   desktop SRT; background/foreground transitions; reconnect; thermal and
   sustained-session behavior.
6. **Release validation:** Confirm privacy strings, Bonjour service entries,
   signing, dependency licenses, resource cleanup, and that failures/incomplete
   files are clearly reported rather than shown as successes.

## Audit references

- [Android compatibility report](./ANDROID_COMPATIBILITY_REPORT.md)
- [Android SRT protocol](./ANDROID_SRT_PROTOCOL.md)
- [Media stream specification](./MEDIA_STREAM_SPECIFICATION.md)
- [Android read-only policy](./ANDROID_PROJECT_READONLY_POLICY.md)
- [Android production audio pipeline](../android/PRODUCTION_AUDIO_PIPELINE.md)
- [Android native AI build notes](../android/NATIVE_AI_BUILD.md)
- [iOS building guide](../ios/BUILDING.md)
- [iOS XcodeGen project definition](../ios/project.yml)
- [iOS simulator workflow](../.github/workflows/ios-simulator.yml)
- [iOS app and role screens](../MultiCameraProductionApp.swift)
- [iOS Remote Camera Node](../RemoteCameraNode.swift)
- [iOS effects pipeline](../RemoteCameraEffects.swift)
- [iOS SRT transport](../SRTTransport.swift)
- [iOS SRT C shim](../SRTTransportShim.c)
- [iOS SRT C shim header](../SRTTransportShim.h)
- Android Master screen and service lifecycle:
  [`MasterProductionActivity.kt`](../android/src/main/java/com/masterswitcherhub/production/MasterProductionActivity.kt)
- Android network service, SRT protocol/security, camera decoder, desktop
  output, and publisher:
  [`MasterSwitcherHubNetworkService.kt`](../android/src/main/java/com/masterswitcherhub/network/MasterSwitcherHubNetworkService.kt),
  [`SrtMediaProtocol.kt`](../android/src/main/java/com/masterswitcherhub/network/SrtMediaProtocol.kt),
  [`SrtPairingSecurity.kt`](../android/src/main/java/com/masterswitcherhub/network/SrtPairingSecurity.kt),
  [`SrtCameraDecoder.kt`](../android/src/main/java/com/masterswitcherhub/network/SrtCameraDecoder.kt),
  [`DesktopProgramOutput.kt`](../android/src/main/java/com/masterswitcherhub/network/DesktopProgramOutput.kt),
  [`GoLiveController.kt`](../android/src/main/java/com/masterswitcherhub/network/GoLiveController.kt)
- Android audio, recording/clips, graphics/templates, Bible lookup, AI, and
  photography:
  [`MasterMicrophoneCapture.kt`](../android/src/main/java/com/masterswitcherhub/audio/MasterMicrophoneCapture.kt),
  [`ClipRecorder.kt`](../android/src/main/java/com/masterswitcherhub/production/ClipRecorder.kt),
  [`LocalProductionRecorder.kt`](../android/src/main/java/com/masterswitcherhub/production/LocalProductionRecorder.kt),
  [`OverlayTemplateManager.kt`](../android/src/main/java/com/masterswitcherhub/graphics/OverlayTemplateManager.kt),
  [`KjvBibleRepository.kt`](../android/src/main/java/com/masterswitcherhub/production/KjvBibleRepository.kt),
  [`NativeProductionAiAssistant.kt`](../android/src/main/java/com/masterswitcherhub/production/NativeProductionAiAssistant.kt),
  [`PhotographyActivity.kt`](../android/src/main/java/com/masterswitcherhub/photography/PhotographyActivity.kt)
- Android unit tests:
  `android/app/src/test/java/com/masterswitcherhub/` (35 test files); the only
  instrumentation test found is
  [`RnNoiseBenchmarkTest.kt`](../android/app/src/androidTest/java/com/masterswitcherhub/audio/RnNoiseBenchmarkTest.kt).
