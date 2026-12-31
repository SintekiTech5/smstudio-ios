# Building the native iOS app

The native SwiftUI app is defined by `project.yml` and the Swift sources in the
workspace root. Generate the Xcode project on a Mac with XcodeGen installed:

```sh
brew install cmake xcodegen
cd ios
xcodegen generate
open SMStudio.xcodeproj
```

The target includes the existing SRT C shim and the RNNoise C shim. The Android
`libsrt.so` files cannot be linked into an iOS app. Run
`bash ios/scripts/build-dependencies.sh` on a Mac with Xcode, CMake, and
OpenSSL's build prerequisites installed. The script builds pinned OpenSSL
3.5.4 and Haivision SRT 1.5.4 from source, with SRT encryption enabled, and
builds the same pinned Xiph RNNoise revision used by Android. It creates iOS
device and simulator XCFrameworks under `ios/Vendor/` and copies the
dependencies' licenses into the app's resources. The generated frameworks are
ignored by Git and should be rebuilt by CI or locally.

Before project generation, run `bash ios/scripts/check-ios-build.sh` to verify
that all Swift, C, asset, framework, header, and license inputs are present.

In Xcode, select the `SMStudio` scheme and an iOS Simulator to build without
device signing. To install on a physical iPhone or distribute through
TestFlight, select a development team and configure the app's bundle
identifier and signing in Xcode.

This Windows workspace does not include Xcode or XcodeGen, so the iOS target
must be generated and compiled on a Mac or a hosted macOS runner.
`.github/workflows/ios-simulator.yml` builds the dependencies from source,
generates the Xcode project, builds the simulator app, runs the iOS unit tests,
and uploads the app.

## Master Production Hub foundation

The Master Hub uses the same SRT Listener contract as Android:

- Pairing codes are six ASCII digits generated for each explicit Hub session.
  They are produced with Apple's cryptographically secure random-byte API.
  Their SRT passphrase is lowercase SHA-256 hex of
  `SMSTUDIO-SRT-v1:<code>`, with a 16-byte SRT encryption key.
- The code remains active while the Hub session is active, including automatic
  network/listener recovery. It has no separate wall-clock expiry in the
  Android contract. Explicitly stopping the Hub invalidates the code; the next
  Hub session generates a new code and avoids immediately reusing the prior
  code in that app instance.
- The Hub binds the SRT Listener to port 9000 and advertises `SMSTUDIO` as
  `_multicam-srt._tcp.` in `local.`. `NSLocalNetworkUsageDescription` and the
  service type in `NSBonjourServices` allow iOS to present and enforce local
  network access. iOS does not provide a separate permission request API for
  this Bonjour operation; registration errors are shown in the Hub.
- SRT uses live mode and the message API, AES-128, the Android-compatible
  peer-idle timeout, receive buffers, and polling intervals. Each accepted
  camera connection receives Android's existing 37-byte Master video
  configuration message.
- The Hub reassembles and validates incoming SRT media messages, decodes
  compatible H264 video and consumes 48 kHz stereo remote-camera PCM audio.
  At most four concurrent camera connections are retained, matching the current
  Android remote-camera input capacity.
- Network path changes stop/re-publish Bonjour as needed. Listener failures
  retry with bounded exponential backoff while preserving the active pairing
  session; explicit stop tears down discovery/listening and expires the code.

Generate and run the test suite on macOS:

```sh
cd ios
xcodegen generate
xcodebuild test \
  -project SMStudio.xcodeproj \
  -scheme SMStudio \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
  CODE_SIGNING_ALLOWED=NO
```

The tests cover pairing lifecycle and the Android hash fixture, exact Master
configuration bytes, Bonjour service constants, repeated listener
start/stop, and a matching encrypted SRT Caller connection. Simulator tests
cannot establish physical Wi-Fi/Bonjour interoperability; test an Android
camera node on the same local network before release.

## Audio support

The iOS Remote Camera Node remains the existing video-only camera role. The
Master Production Hub accepts compatible remote camera PCM audio and mixes it
with the local microphone. The shared 48 kHz stereo program-audio output feeds
recording, publishing and future consumers. iOS voice processing is available as
the native suppression option, and the Hub also includes the Android-pinned
RNNoise backend. Apple voice processing is not claimed to be algorithmically
identical to Android `NoiseSuppressor`.

## Remote camera video reception

Stage 2 adds remote H.264 reception beneath the existing Stage 1 SRT listener:

- Each accepted SRT connection has an independent media reassembly state,
  bounded raw-stream assembler and hardware decompression session.
- Legacy, rotation, portrait and device-orientation video headers are parsed
  according to the existing Android `SrtMediaProtocol`.
- Application fragments use the 16-byte header and 1,300-byte payload size;
  malformed or mismatched fragments are dropped without stopping other cameras.
- H.264 Annex-B access units are converted to AVCC NAL lengths for
  VideoToolbox. SPS/PPS is used to create or reconfigure a decompression
  session. Decoder queues and raw assembly buffers are bounded.
- Decoded frames are enqueued on an `AVSampleBufferDisplayLayer` for each
  camera source. Obsolete frames and decoder failures are isolated to that
  source rather than blocking the Hub.
- The Hub exposes a native SwiftUI preview grid and a selected-source state.
  Disconnecting the selected camera falls back to the first remaining camera
  or an empty state.

Current Stage 2 limitations:
- Recording, clips and publishing are implemented by later stages; remote
  audio reception is implemented by the Stage 4 audio system.
- Device-ID reuse across a full reconnect is not yet merged into a persistent
  camera identity; reconnection creates a new connection source.
- Background decompression and physical-device performance require validation
  on hardware.

## Local camera and program composition

Stage 3 adds a separate local AVFoundation capture pipeline and a bounded
Core Image program-composition pipeline:

- The local capture session discovers front/rear wide, telephoto, ultra-wide,
  dual and triple devices, then selects a supported 1920x1080/30 fps format
  when available, with a 1280x720 fallback.
- Camera switching rebuilds only the capture input/session. Permission denial,
  session interruption and interruption recovery expose explicit states.
- Per-device capability probing reports the active lens ID, supported ISO range,
  frame-rate-compatible shutter presets, exposure compensation range, focus,
  white-balance and zoom support.
- Zoom, tap/point and manual focus, automatic/manual exposure, exposure
  compensation, focus/exposure locking and automatic/manual Kelvin white
  balance are available where the active device supports them.
- Camera presets persist per AVFoundation device ID, include camera controls,
  and only appear for the active device. Unsupported ISO/shutter values are
  clamped to that device's probed capabilities.
- The local preview, remote preview cards and final program preview are separate
  display layers. Preview selection does not change the program source.
- Program composition uses a fixed 1920x1080 BGRA output. Full, side-by-side,
  picture-in-picture, top/bottom and saved custom layouts compose live local
  and remote frames. Custom panes use local camera first, then connected remote
  cameras; stale or unavailable inputs render black.
- The custom-layout editor saves normalized pane positions. The compositor
  retains only the latest pixel buffer per input and limits multi-input output
  to 30 fps.
- Instant replay retains a bounded 10-second ring of composed raw frames,
  rewinds by presentation time, retimes replay samples, and forwards playback
  through the shared program-output consumers. These raw frames are individually
  decodable; the output encoders produce their own H.264 keyframes.
- Remote inputs report decoded-frame counts, frame age, decoder errors and a
  signal-lost state after three seconds without a decoded frame.
- Camera controls operate on each camera device. The existing Android-compatible
  SRT media contract carries audio/video and does not define remote control
  commands; iOS does not invent an incompatible control-message protocol.

Stage 3 does not implement audio synchronization, recording, clips, transitions,
RTMP publishing or H.264 program encoding.

## Master production audio

Stage 4 adds a bounded 48 kHz stereo production-audio bus:

- `AVAudioSession` uses play-and-record with built-in, wired, USB and Bluetooth
  route options available on the device. USB is preferred by default, with an
  operator-selectable input. Active input sample rate and channel count are
  reported; iOS does not expose a portable list of every USB device's supported
  input format through `AVAudioSession`. Input is downmixed and linearly
  resampled into bounded 480-frame, 48 kHz program blocks. Output can be routed
  to the built-in speaker; other output devices remain subject to iOS routing.
- Remote camera PCM16 stereo 48 kHz 20 ms packets use the existing Android
  `SrtMediaProtocol` type-2 header and are jitter-buffered independently by
  source. Late and duplicate timestamps are dropped; timestamp gaps insert
  silence and playback begins after a two-packet target buffer.
- The mixer supports independent local and remote channel gain/volume, mute,
  solo, master mute/volume and peak/RMS meters. The master limiter clamps the
  program bus to prevent overload above 0.98.
- Channel effects are persisted independently. Each channel supports bass/mid/
  treble tone controls, ten graphic-EQ gains, up to four parametric biquad bands,
  and gate/compressor threshold, ratio, attack and release controls.
- The shared program-audio output retains 480-frame float32 stereo packets,
  monotonic presentation timestamps and a bounded subscriber fan-out. An
  optional AVAudioConverter shares the same bus toward a 48 kHz stereo 128 kbps
  AAC-LC encoded-packet boundary for later recording/publishing consumers.
- Input route/format changes rebuild the audio graph without restarting the Hub.
  Output-only route changes are applied without rebuilding when the input route
  and format remain stable. Audio interruptions use the system audio-session
  lifecycle; optional ducking changes program gain temporarily and preserves
  the operator's master-volume value.
  Audio and video retain presentation timestamps; remote audio packets
  use their sender PTS, while local microphone PTS is derived from the 48 kHz
  10 ms program blocks.

Two microphone suppression backends are available: iOS voice processing and
RNNoise. RNNoise uses the same Xiph source revision as Android, with a
persistent denoiser state processing
480-sample, 48 kHz mono frames on the bounded audio worker. Samples are scaled
to RNNoise's PCM16 amplitude convention and clamped at the PCM16 limits. If
RNNoise cannot initialize, processing fails, or live capture repeatedly
outpaces it, the Hub falls back to iOS voice processing and exposes that state
in the UI. The default suppression mode matches Android's native mode, using
iOS voice processing because Android's `NoiseSuppressor` API is not available
on iOS. The platform-native algorithms and controls are not claimed to be
identical. The RNNoise library is distributed under its BSD-style license,
included in the app resources. Physical-device noise quality, CPU/thermal
behavior, USB routes, and interruption recovery still require verification.

## Master program recording and clips

Stage 5 branches the shared composition and mixed-audio samples into
`AVAssetWriter` recording sessions:

- Each recording or clip writer is isolated and runs on a utility-serial queue.
- Video and audio sample queues are capped at 256 samples. Overflow drops only
  the affected branch, never capture, composition or network processing.
- MP4 files are written under Documents/SMStudio/Recordings and
  Documents/SMStudio/Clips. Files are listed only after AVAssetWriter finishes
  and the result exceeds a minimum validation size.
- Recording and clip pause modes stop accepting samples while paused.
- Pause/resume removes the capture-time gap by rebasing subsequent audio and
  video sample timestamps onto the continuous output timeline.
- Manual clips support recording for up to one hour. Stopping finalizes and
  refreshes the library.
- An SQLite catalog stores media names, paths, capture dates, durations, sizes
  and health status. Existing JSON catalog data is migrated on first launch.
- Startup reconciliation indexes orphan MP4 files and marks unfinished writes
  interrupted. Operators can validate/recover playable orphaned or interrupted
  clips; unreadable files are marked possibly corrupt.
- The library supports playback, metadata-aware native sharing, rename with
  catalog synchronization, and deletion.
- Storage is monitored while the app is active. The UI warns below 5 GiB and
  blocks new captures below 512 MiB; active capture is stopped if it crosses
  that critical threshold.
- AVAssetWriter finalization drains its bounded sample queue and has a
  30-second watchdog. Finalization errors are surfaced and files are not
  reported as saved until validation completes. The watchdog cannot salvage an
  MP4 whose container metadata was never written; such files remain marked for
  recovery/corruption review.

## Master program publishing

Stage 6 adds RTMP/RTMPS publishing through pinned HaishinKit 2.1.2:

- The Swift package contributes `HaishinKit` and `RTMPHaishinKit`.
- Destination names and RTMP/RTMPS server URLs are persisted with UserDefaults.
- Stream keys are stored separately in the iOS Keychain and are not written to
  logs or destination configuration data.
- H264 video and AAC-LC audio use HaishinKit's existing encoders from the shared
  composed BGRA and mixed float32 PCM sample boundaries.
- Connection and stream status are reported in the Master Hub.
- Connection failures reconnect up to three times with 1, 2 and 4 second
  backoff. Further failures require an explicit retry.
- Recording, preview, local/remote capture and clip writers remain independent
  consumers of the shared media samples.

Desktop SRT program output is implemented as a separate iOS caller path.
Android's `SMSTUDIO-DESKTOP` / `_smstudio-desktop._tcp.` contract sends raw
H264 Annex-B plus the existing PCM audio message over SRT and is not the
remote-camera SRT input protocol. Controlled desktop-SRT and RTMP/RTMPS
testing remain required on physical iOS devices.

## Graphics, templates, Bible and operator features

Stage 7 graphics and template work includes:

- ZIPFoundation 0.9.21 is pinned in `ios/project.yml` (MIT license) to read and
  write Android-compatible template archives.
- SwiftUI drag/resize template editing, layer selection/reordering, visibility,
  locking, text/color controls, enter/exit/continuous animation selections,
  favorites, and generated template previews.
- Text, panels, shapes, QR codes, PNG/JPEG/WebP image assets, ticker,
  countdown, credits, sponsor/event rotation, and animation rendering on the
  same program-composition path used by preview, recording, and publishing.
- Android-compatible version-1 ZIP share/backup archives with `manifest.json`
  first, Android asset references, restore, and bounded image/manifest limits.
  The former iOS single-template JSON format remains importable.
- Five normalized custom layout positions are editable and persisted locally;
  concurrent live sources now feed the panes.
- Bundled KJV lookup for book/chapter/verse ranges with a 10-verse maximum.
- KJV scripture overlays integrate through the same program composition image
  path used by recording and publishing.
- Timed camera autopilot rotates through local and remote sources.

Deferred in Stage 7:

- Spoken Bible recognition is not enabled until microphone/speech authorization
  and physical listening tests are completed.
- AI/Whisper assistance, photography mode and account/settings parity are
  outside this stage.
- Android continuous effects that require audio-analysis input and particle
  rendering remain incomplete.
- ZIP import/export and graphics rendering have focused source tests, but these
  tests require macOS/Xcode and have not been run on this Windows host.

## Remaining parity modules

- The iOS Remote Camera Node now captures microphone PCM and sends Android
  type-2 48 kHz stereo blocks. Physical route/interruption tests remain required.
- Desktop SRT discovery, H264 annex-B encoding and 48 kHz PCM sending are
  source implemented separately from remote-camera SRT input.
- Account login, subscription plans, checkout, feedback and entitlements call
  the existing SMStudio API. Account and API secrets use iOS Keychain.
- OpenAI and Gemini production directives use the existing provider API
  contracts. Offline Whisper remains disabled until a validated iOS model/runtime
  is selected; Android Native Whisper is not copied directly.
- Photography mode uses AVFoundation photo capture and Core Image filters.
- Background music uses AVAudioPlayer and a Files import flow.
