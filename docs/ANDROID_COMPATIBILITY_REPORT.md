# Android Compatibility Report

## Executive finding

The Android source does not currently send a combined Master program
audio/video stream to the Windows desktop. Its `DesktopProgramOutput` is an
SRT Caller that sends **video-only raw H.264 Annex-B** to a discovered desktop
SRT Listener. Audio, timestamps, track metadata, and a container are absent on
this path.

Android camera nodes have a separate SRT path to the Android Master. That path
interleaves custom-framed H.264 messages with uncompressed PCM audio. It is not
the Master-to-desktop program output. The Windows receiver must first implement
the actual video-only desktop-output contract; receiving audio from the Master
program will require a separately specified future protocol change. No Android
change is made or proposed as part of this Stage 0 analysis.

## Compatibility matrix

| Area | Verified Android behavior | Desktop implication |
|---|---|---|
| Program-output role | Android Caller; Windows endpoint must be Listener | Do not connect to Android port 9000 to receive the program output |
| Desktop discovery | NSD service `SMSTUDIO-DESKTOP`, type `_smstudio-desktop._tcp.` | Advertise this exact service name/type |
| Destination address/port | Resolved dynamically from the desktop NSD record | Exact address and port are runtime values; no Android hard-coded endpoint |
| SRT stream ID | Not set in Android JNI or caller | No stream ID is required by the observed contract |
| Encryption | Pairing-code-derived SRT passphrase; AES-128 key length | Derive the same passphrase from the active six-digit pairing code |
| SRT mode | `SRTT_LIVE`, message API enabled | Use SRT message-compatible receive semantics |
| Live latency | Android does not override latency; bundled libsrt 1.5.4 header declares 120 ms default | Use compatible default initially; actual negotiated timing is not measured by source |
| Video | H.264/AVC Annex B; 1280x720; configured 30 fps; 4 Mbps target | Decode a continuous Annex-B H.264 stream |
| Profile | Baseline/CBR requested first, with encoder-format fallbacks | Exact profile emitted by a device encoder is not guaranteed by source |
| Audio | No audio sent by `DesktopProgramOutput` | Do not expect audio packets or synthesize an audio track |
| Container | None; SRT messages carry raw video chunks | No MPEG-TS/MP4 demuxing on this path |
| Timestamps | Encoder PTS is discarded by `DesktopProgramOutput` | No sender PTS is available; receiver needs a 30-fps clock unless protocol changes |
| Packet/message boundaries | `sendRawStream()` emits chunks up to the 1,316-byte bundled live-mode payload limit | SRT messages are not H.264 frame boundaries; concatenate/parse Annex B |

## Two Android SRT paths

### Master program to desktop

`MasterProductionActivity.startProductionServices()` starts both the Master
camera Listener and `DesktopProgramOutput`. The desktop output browses NSD,
connects as a Caller, creates a dedicated H.264 encoder on the Master preview,
and sends the encoded bytes with `sendRawStream()`.

This output uses a fixed 1280x720, 4 Mbps, 30 fps configuration. It does not
consult `MasterVideoConfig`, send audio, or transmit the encoder timestamps.
This is the stream contract the desktop receiver must implement for the
requested main program view.

### Diagnosed and verified Android send fix

Before the fix, the connected TECNO device's Master-to-desktop output resolved
`192.168.1.56:9001`, connected successfully, attached the H.264 encoder, and
failed when sending the first encoded access unit. The live log reported
`SRT media send failed: Operation not supported: Incorrect use of Message API
(sendmsg/recvmsg)`.

The failure was caused by the Android sender splitting raw stream data into
16 KiB messages, exceeding the 1,316-byte live-mode maximum. LiveCC rejected
the first oversized message in `srt_sendmsg()` with `SRT_EINVALMSGAPI`, before
media reached the Windows receiver. The sender now caps raw chunks at the
existing 1,316-byte SRT message limit; an Android unit test checks the bound and
that splitting preserves every byte. After installing the update, the TECNO
connected and sent its first encoded access unit without a send error, and the
operator confirmed video appeared in the desktop preview. NSD, pairing,
encryption, and connection establishment were already working.

### Remote camera to Android Master (separate contract)

`MasterSwitcherHubNetworkService` listens on port 9000 and advertises
`SMSTUDIO` / `_multicam-srt._tcp.`. Remote Android camera nodes call that
listener and send custom `SrtMediaProtocol` messages. When not connecting as a
desktop camera slot, a camera node sends H.264 video, 48 kHz stereo PCM
microphone blocks, and a stable device ID on the same SRT connection. When
connecting to a desktop camera slot, the node sends raw video and does not
start microphone capture.

The Master Listener sends its `MasterVideoConfig` control message to a camera
caller. That direction is not the desktop program stream. The camera decoder
is video-oriented and ignores received audio messages.

## Recommended Windows receiver architecture

1. **SRT transport:** Use native libsrt 1.5.4-compatible code for the Windows
   Listener, SRT message API, live mode, and AES-128 passphrase. A small native
   C++ transport component is the lowest-ambiguity match to Android's bundled
   libsrt. A managed UI can call it through a narrow P/Invoke boundary.
2. **Discovery:** Advertise `SMSTUDIO-DESKTOP` as
   `_smstudio-desktop._tcp.` through Windows-compatible DNS-SD/mDNS. Choose a
   UDP port, bind the SRT Listener to it, and publish that same port. Support
   Windows Firewall authorization and local-network discovery.
3. **Pairing:** Obtain the six-digit code shown by the Android Master and
   derive lowercase SHA-256 hex of `SMSTUDIO-SRT-v1:<code>`. Apply the result
   as the SRT passphrase with a 16-byte PB key length. Do not treat the code
   itself as the SRT passphrase or as an SRT stream ID.
4. **Media receive:** Read each SRT message into a byte queue and concatenate
   chunks. Feed a continuous Annex-B H.264 parser/decoder; use SPS/PPS supplied
   at IDR frames. The receiver must not equate SRT message boundaries with
   video access units. FFmpeg or Windows Media Foundation can provide H.264
   decode/rendering, but the SRT message-to-byte-stream bridge remains
   application-owned.
5. **Timing:** Since Android drops PTS for this path, use a local nominal
   30-fps playback clock and tolerate cadence variation. Do not claim
   source-accurate A/V synchronization.
6. **Audio:** The current Master-to-desktop path has no audio contract.
   Implementing audio reception alone cannot produce Master program audio;
   a future explicitly approved Android protocol change would be needed to
   transmit it. Keep the receiver's media model capable of adding a separately
   specified audio track later, without interpreting the camera-to-Master PCM
   protocol as if it were already present in this output.

## Unknowns / items not promised by source

- Desktop receiver's actual IP address and port before its NSD record exists.
- Exact H.264 profile/level selected by each Android hardware encoder after
  fallback; there is no device-independent profile guarantee or emitted
  bitstream inspection in the desktop-output code.
- Achieved frame cadence, actual on-wire bitrate, and end-to-end/negotiated
  latency under device/network load.
- Any audio payload from the Master program output: none is implemented.
- Windows receiver project location: the current workspace contains no
  separate Windows `.sln`, `.csproj`, or desktop project directory. These
  reports are placed in the workspace-level `docs/` folder pending a dedicated
  desktop project root.

## Evidence references

- [MasterProductionActivity.kt](../android/src/main/java/com/masterswitcherhub/production/MasterProductionActivity.kt) — production-service startup, pairing-code generation, port, listener setup, restart schedule.
- [DesktopProgramOutput.kt](../android/src/main/java/com/masterswitcherhub/network/DesktopProgramOutput.kt) — desktop NSD lookup, connection retries, output encoder and raw send.
- [H264SurfaceEncoder.kt](../android/src/main/java/com/masterswitcherhub/network/H264SurfaceEncoder.kt) — codec configuration and Annex-B output.
- [SrtCaller.kt](../android/src/main/java/com/masterswitcherhub/network/SrtCaller.kt) — send/receive semantics and raw chunk splitting.
- [AndroidRemoteCameraNode.kt](../android/src/main/java/com/masterswitcherhub/network/AndroidRemoteCameraNode.kt) — separate camera caller and PCM capture path.
- [SrtMediaProtocol.kt](../android/src/main/java/com/masterswitcherhub/network/SrtMediaProtocol.kt) — camera-stream framing.
- [MasterSwitcherHubNetworkService.kt](../android/src/main/java/com/masterswitcherhub/network/MasterSwitcherHubNetworkService.kt) — Android Master Listener and NSD service.
- [srt_jni.cpp](../android/src/main/cpp/srt_jni.cpp) — concrete native SRT options and encryption setup.
