# Android Media Stream Specification

This specification distinguishes the Windows desktop program output from the
separate Android remote-camera transport. Values below are source-code
configuration, not measurements of actual device output.

## A. Master program output received by desktop

| Property | Source-verified value |
|---|---|
| Transport | SRT, `SRTT_LIVE`, message API |
| Direction | Android SRT Caller → Windows SRT Listener |
| Discovery | NSD name `SMSTUDIO-DESKTOP`; type `_smstudio-desktop._tcp.` |
| Destination IP / port | Resolved at runtime from NSD; static value is **UNKNOWN** |
| SRT stream ID | Not configured |
| SRT encryption | Pairing-derived passphrase; PB key length 16 bytes (AES-128) |
| SRT latency | Not overridden; bundled libsrt 1.5.4 header declares 120 ms live default |
| Container | None |
| Video codec | H.264 / AVC |
| Video elementary-stream format | Annex-B NAL units |
| Encoder input | Android surface from the Master preview composition |
| Configured resolution | 1280x720 |
| Configured aspect ratio | 16:9 |
| Configured frame rate | 30 fps |
| Initial bitrate target | 4,000,000 bit/s |
| Bitrate mode/profile | CBR + AVC Baseline are preferred; encoder setup retries less-specific options if unsupported |
| Keyframe interval | 2 seconds configured; periodic sync-frame requests are made |
| Codec configuration | SPS/PPS are prepended to IDR frames |
| Audio codec / samples / channels | No audio track or audio payload on this output |
| Sender timestamps | MediaCodec PTS is received by callback but not sent |
| Message framing | Raw Annex-B byte stream split into independent SRT messages up to 16 KiB |
| Frame boundaries | Not represented by SRT message boundaries; AUD presence is not guaranteed |

The configured values come from `DesktopProgramOutput` constructing
`H264SurfaceEncoder(initialBitrate = 4_000_000, width = 1280, height = 720)`.
The encoder's default frame rate is 30 fps and keyframe interval is 2 seconds.
The source tries Baseline/CBR first, but falls back through other supported
MediaCodec format options. Therefore the exact emitted profile, level, cadence,
and actual bitrate are **UNKNOWN per device** without analyzing the emitted
bitstream and runtime encoder statistics.

## B. Remote Android camera to Android Master (not the desktop program output)

| Property | Source-verified value |
|---|---|
| Transport | SRT Caller to Android SRT Listener |
| Master endpoint | NSD `SMSTUDIO` / `_multicam-srt._tcp.`, default port 9000; direct host/port also supported |
| Video codec | H.264 / AVC, Annex-B access units |
| Video profile | Baseline preferred by shared `H264SurfaceEncoder`; device/fallback result may differ |
| Capture resolution | Defaults to 1920x1080; can be supplied dynamically, and output dimensions can change with aspect/orientation transforms |
| Camera frame rate | Defaults/configures 30 fps |
| Video bitrate | 4,000,000 bit/s initial target |
| Video timestamps | H.264 encoder presentation time in microseconds is included in video message header |
| Audio codec | None; uncompressed PCM |
| Audio sample format | Signed 16-bit samples, little-endian wire encoding |
| Audio sample rate / channels | 48,000 Hz, stereo |
| Audio block duration | 20 ms (1,920 interleaved samples per block = 960 frames) |
| Container | None; custom app-level SRT messages |
| Multiplexing | Video, audio, and device identity are interleaved as typed custom messages on one SRT connection when connecting to Android Master |
| Desktop-camera-slot mode | Sends raw H.264 chunks; microphone capture is skipped |

For Android Master camera connections, each custom media message has the
`SrtMediaProtocol` magic/type header. Video metadata includes dimensions,
presentation timestamp and optional rotation/orientation. Audio payload
contains a timestamp plus 3,840 PCM bytes. Larger messages are fragmented
using the application-defined 16-byte fragment header, with 1,300 bytes of
fragment payload under the 1,316-byte message cap. A separate control message
carries a stable UUID device ID.

This camera-to-Master flow does not imply that the desktop program output
contains PCM. The `DesktopProgramOutput` code does not invoke `sendAudio()`;
the custom PCM message format is used in `AndroidRemoteCameraNode` only when
its target is the Android Master.

## C. Master Listener control message

After accepting a camera connection, the Android Master sends a 37-byte
`MASTER_VIDEO_CONFIG` control message. It carries config version, production
width/height, frame rate, bitrate, aspect ratio in thousandths, rotation,
mirroring, scaling and orientation policy fields. This is not emitted by
`DesktopProgramOutput`. `SrtCaller` logs and ignores the received Master config
for remote-camera capture.

## D. Source references

- [DesktopProgramOutput.kt](../android/src/main/java/com/masterswitcherhub/network/DesktopProgramOutput.kt)
- [H264SurfaceEncoder.kt](../android/src/main/java/com/masterswitcherhub/network/H264SurfaceEncoder.kt)
- [SrtCaller.kt](../android/src/main/java/com/masterswitcherhub/network/SrtCaller.kt)
- [SrtMediaProtocol.kt](../android/src/main/java/com/masterswitcherhub/network/SrtMediaProtocol.kt)
- [AndroidRemoteCameraNode.kt](../android/src/main/java/com/masterswitcherhub/network/AndroidRemoteCameraNode.kt)
- [MasterVideoConfig.kt](../android/src/main/java/com/masterswitcherhub/network/MasterVideoConfig.kt)
- [AacAudioEncoder.kt](../android/src/main/java/com/masterswitcherhub/network/AacAudioEncoder.kt) — separate AAC encoder; not used by the desktop-output SRT path.
- [SrtMediaProtocolTest.kt](../android/app/src/test/java/com/masterswitcherhub/network/SrtMediaProtocolTest.kt)
