# iOS Final Release Audit

Audit scope: current iOS source, unit-test files, project configuration, Android
protocol references and available local build tools.

## Verification legend

- **Implemented and source-verified**: source and tests inspect the implementation,
  but Apple or physical-device behavior is not claimed.
- **Implemented but not physically verified**: source implementation exists;
  no physical-device or external-server result is available.
- **Deferred**: intentionally outside the approved Stage 1-7 implementation.

## Feature parity matrix

| Feature | Android | iOS status | Evidence and remaining verification |
|---|---|---|---|
| Master/Remote role launcher | Implemented | Implemented and source-verified | SwiftUI navigation |
| Master Bonjour advertising | Implemented | Implemented but not physically verified | `SMSTUDIO`, `_multicam-srt._tcp.`, port 9000 |
| Pairing | Implemented | Implemented and source-verified | Six digits and Android SHA-256 fixture |
| Remote-camera SRT input | Implemented | Implemented but not physically verified | Listener, accept, receive and four-client limit |
| H264 remote decoding | Implemented | Implemented but not physically verified | SPS/PPS and VideoToolbox; actual streams untested |
| Local camera capture | Implemented | Implemented but not physically verified | AVFoundation, permission and route lifecycle |
| Camera controls | Implemented | Implemented but not physically verified | Zoom, focus, exposure and white balance |
| Program composition | Implemented | Implemented but not physically verified | Configurable 720p/1080p Core Image output at 24–30 fps |
| Remote/local camera selection | Implemented | Implemented but not physically verified | Independent preview and program selection |
| Production microphone | Implemented | Implemented but not physically verified | AVAudioSession/AVAudioEngine |
| Remote camera PCM audio | Implemented | Implemented but not physically verified | Android type-2 48 kHz stereo packets |
| Audio mixer | Android production mixer | Implemented subset, not physically verified | Gain, volume, mute, solo and limiter |
| RNNoise | Optional/deferred on Android | Implemented but not physically verified | Same pinned Xiph RNNoise revision; iOS native fallback differs from Android `NoiseSuppressor` |
| Graphics and templates | Implemented | Implemented subset, not physically verified | Text/panel/QR, audio-reactive visualizers, and JSON templates |
| KJV lookup | Implemented | Implemented subset, not physically verified | Typed and spoken local lookup; guarded AI directives |
| Camera autopilot | Implemented | Implemented subset, not physically verified | Timed source rotation |
| Recording | Implemented | Implemented but not physically verified | AVAssetWriter and bounded writer queues |
| Manual clips | Implemented | Implemented but not physically verified | AVAssetWriter, up to one hour |
| Media library | Implemented | Implemented subset, not physically verified | Playback, share and delete |
| RTMP/RTMPS publishing | Implemented | Implemented but not physically verified | HaishinKit 2.1.2, H264/AAC, Keychain secrets |
| Desktop SRT output | Implemented on Android | Implemented but not physically verified | Raw video-only H.264 Annex-B at 1280x720/30 fps |
| Photography | Implemented on Android | Implemented subset, not physically verified | AVFoundation capture, filters, photo gallery and Premium gate |
| Account/settings/feedback | Implemented on Android | Implemented subset, not physically verified | API, Keychain and subscription UI |
| Instant replay/AI/Whisper | Disabled or product-dependent | Partially implemented | Provider AI and Speech implemented; offline native Whisper not direct parity |
| Remote camera microphone | Implemented on Android | Implemented subset, not physically verified | iOS camera node now captures and sends 48 kHz stereo PCM |
| Desktop SRT program output | Implemented on Android | Implemented but not physically verified | Separate Bonjour/SRT sender and H264/Pcm branches exist |
| Account login/subscription | Implemented on Android | Implemented but not physically verified | Backend API and Keychain account session |
| System Do Not Disturb | Android can request DND during production | Unsupported on iOS | iOS exposes no public API to toggle system Focus/DND; no nonfunctional control is presented. |
| Feedback | Implemented on Android | Implemented but not physically verified | Backend API submission |
| OpenAI/Gemini production AI | Implemented on Android | Implemented but not physically verified | Keychain API keys, JSON directives, and persisted per-action permissions |
| Spoken Bible recognition | Implemented on Android | Implemented but not physically verified | iOS Speech framework with local KJV lookup independent of AI |
| Photography mode | Implemented on Android | Implemented subset, not physically verified | AVFoundation capture, filters and photo library |
| Background music | Implemented on Android | Implemented but not physically verified | AVAudioPlayer file playback |

## Protocol verification

- Remote-camera Bonjour name/type/port match Android:
  `SMSTUDIO` / `_multicam-srt._tcp.` / port 9000.
- Pairing code is six ASCII decimal digits.
- SRT passphrase is the lowercase SHA-256 hexadecimal digest of
  `SMSTUDIO-SRT-v1:<code>`.
- Listener uses live mode, message API, AES-128 and Android-compatible timeouts.
- Remote camera video uses Android magic/type headers and fragment reassembly.
- Remote camera audio uses the Android type-2 20 ms, 48 kHz stereo PCM block.
- Desktop SRT remains a separate implementation and is source-integrated.
- Desktop SRT emits raw 720p/30 H.264 Annex-B only; it does not send PCM audio.
- Master production settings configure 720p/1080p composition and 24–30 fps
  for recording and RTMP; audio monitoring plays the final mix and is off by
  default to avoid unexpected feedback.
- iOS does not expose a public API to toggle system Do Not Disturb/Focus. The
  Android setting remains unsupported rather than being represented by a
  nonfunctional iOS control.

## Architecture

The app has separate Hub state, listener, protocol parsing, camera source,
decoder, local capture, composition, audio, recording, publishing and graphics
components. Shared composed video and mixed audio samples feed recording,
clipping and publishing branches independently. Network, decode and media writer
work is dispatched away from the UI thread.

## Build and test environment

Static Swift parsing and `git diff --check` completed successfully in the
Windows workspace. Xcode, XcodeGen, macOS SDK frameworks, SwiftPM resolution,
XCTest execution and iOS device/simulator builds are unavailable here.

The macOS workflow must build dependencies, run the preflight, generate the
Xcode project and execute:

```sh
bash ios/scripts/build-dependencies.sh
bash ios/scripts/check-ios-build.sh
cd ios
xcodegen generate
xcodebuild test \
  -project SMStudio.xcodeproj \
  -scheme SMStudio \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest'
```

## Unit-test inventory

Tests source includes pairing, Bonjour configuration, listener lifecycle,
video configuration, protocol/fragment parsing, composition, audio, media
capture, publishing and graphics/Bible cases.

No XCTest result is available from this environment.

## Security and lifecycle audit

- Pairing codes and derived passphrases are not intentionally logged.
- RTMP stream keys use Keychain generic-password storage.
- Destination URL/name configuration is kept outside Keychain.
- Incoming media validates packet sizes and fragment metadata.
- Camera, decoder and writer resources have explicit stop paths.
- Hub shutdown stops audio, composition, capture, media capture and publishing.
- Publishing and media capture are stopped on app deactivation where wired.

Remaining security verification requires Keychain, logs and network behavior on
an actual iOS build.

## Outstanding physical-device work

- Android/iOS remote-camera interop.
- Actual Bonjour and local-network permission behavior.
- H264 SPS/PPS/reconfiguration and sustained decoding.
- Microphone, Bluetooth, USB and wired-route behavior.
- A/V synchronization and remote audio jitter.
- AVAssetWriter playback, pause/resume and low-storage behavior.
- RTMP/RTMPS external-server publishing.
- Recording plus publishing stability.
- Graphics, QR, template import/export and KJV performance.
- CPU, memory, thermal, battery and long-run stability.
- iPhone/iPad and portrait/landscape UI/accessibility behavior.
- App signing and TestFlight.
- Remote-camera microphone PCM and desktop-SRT sender interop.
- Account, checkout, feedback and Keychain account-session behavior.
- OpenAI/Gemini/Spoken-Speech network and permission behavior.
- Photography capture, filters and gallery storage.

## Release readiness

The application is not release-ready. It is suitable for source review and
preparation for a macOS/Xcode internal-test build. External publishing,
interoperability, hardware media behavior and sustained lifecycle behavior
remain unverified.
