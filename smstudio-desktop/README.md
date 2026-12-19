# SMSTUDIO DESKTOP

SMSTUDIO DESKTOP is a Windows-first broadcast production application foundation
built with C++20, Qt 6 Quick/QML, GStreamer, CMake, and SQLite. Stage 1 provides
the application shell, modular service contracts, navigation, persistent
settings, logging, error handling, display enumeration, and clean startup and
shutdown. Stage 2 adds an SRT Listener for the Android Master’s raw H.264
desktop output, DNS-SD discovery, decoded video preview, and receiver controls.
Stage 3 adds monitor selection, confirmed Windows display-mode changes, and
independent fullscreen programme output windows fed from the program
composition. Stage 4 adds a persisted graphics-layer editor and a shared
composition view for camera and graphics output. Stage 5 adds a persistent
media library and independent image/video background playback for Preview and
Program. Stage 6 adds a SQLite-backed Bible presentation module with locally
imported, properly licensed translations and a scripture Preview/Take workflow.
Stage 7 adds SQLite-backed announcements, scheduled and sequential
presentations, worship lyric libraries, reusable templates, alert tickers,
timers, and Studio quick actions. Stage 8 adds isolated Preview and Program
scenes, transitions, freeze/black/restore controls, scene management, and
reusable transition presets. Stage 9 adds persistent `.smproj` projects,
automatic save and recovery, project/library operations, and settings
backup/restore. The Android desktop-output protocol does not contain audio.

The project is isolated in `smstudio-desktop/`; it does not build from or modify
the Android project.

## Requirements

- Windows 10 or later (Windows 11 recommended)
- CMake 3.24 or later
- C++20 compiler: Visual Studio 2022/MSVC or MinGW-w64 UCRT64
- Qt 6.5 or later modules: Core, Gui, Network, Qml, Quick, Quick Controls 2,
  Quick Dialogs, Quick Effects, and Test
- GStreamer 1.20 or later development/runtime installation with the SRT source,
  H.264 parser, video conversion, and H.264 decoder plugins; `gstreamer-1.0`,
  `gstreamer-app-1.0`, and `gstreamer-video-1.0` must be discoverable through
  `pkg-config`
- SQLite3 development library
- Ninja (recommended) or another CMake generator

### MSYS2 UCRT64 setup

From an MSYS2 UCRT64 terminal, install a compatible toolchain and dependencies:

```sh
pacman -S --needed \
  mingw-w64-ucrt-x86_64-gcc \
  mingw-w64-ucrt-x86_64-cmake \
  mingw-w64-ucrt-x86_64-ninja \
  mingw-w64-ucrt-x86_64-qt6-base \
  mingw-w64-ucrt-x86_64-qt6-declarative \
  mingw-w64-ucrt-x86_64-gstreamer \
  mingw-w64-ucrt-x86_64-gst-plugins-base \
  mingw-w64-ucrt-x86_64-gst-plugins-good \
  mingw-w64-ucrt-x86_64-gst-plugins-bad \
  mingw-w64-ucrt-x86_64-gst-libav \
  mingw-w64-ucrt-x86_64-sqlite3 \
  mingw-w64-ucrt-x86_64-pkgconf
```

The Qt and GStreamer runtime directories must remain on `PATH` when launching
the executable. CMake uses `pkg-config` to locate GStreamer. With MSYS2, run
the commands below from the UCRT64 terminal so its compiler, Qt, and package
metadata are selected together. The GStreamer bad plugins provide `srtsrc` and
`h264parse`; `gst-libav` provides an H.264 decoder.

For Android Master SRT reception, put both devices on the same local network,
start production on Android, and enter the displayed six-digit pairing code;
the Master searches for SMSTUDIO Desktop automatically. Windows Firewall must allow SMSTUDIO on a Private
network for inbound SRT UDP port 9001 and mDNS UDP port 5353. The workspace
Refresh action intentionally disconnects the receiver; reconnect with the
pairing code afterward.

## Configure, build, test, launch

```sh
cmake -S . -B build -G Ninja
cmake --build build
ctest --test-dir build --output-on-failure
./build/smstudio_desktop.exe
```

For a Visual Studio build, open a Developer PowerShell with the required Qt,
GStreamer, and SQLite paths configured, then select an MSVC generator:

```powershell
cmake -S . -B build -G "Visual Studio 17 2022" -A x64 `
  -DCMAKE_PREFIX_PATH="C:\Qt\6.x\msvc2022_64" `
  -DPKG_CONFIG_EXECUTABLE="C:\gstreamer\1.0\msvc_x86_64\bin\pkg-config.exe"
cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
```

## Runtime data

The application writes its SQLite settings database and structured JSON-line
logs under Qt's `AppLocalDataLocation` for `SMSTUDIO DESKTOP`. Imported graphic
files are copied into a `graphics/assets` directory beside the settings
database, and media files and thumbnails are copied into `media/assets` and
`media/thumbnails`. Media metadata, favourites, categories, folders, recent
history, and playlists are stored in SQLite. The QML shell is
resizable and presents navigation for Studio, Bible, Graphics, Backgrounds,
Announcements, Media Library, Templates, Displays, Projects, and
Settings. Modules not yet implemented show explicit placeholders rather than
simulated functionality.

## Graphics and workspace refresh

The Graphics page supports ordered, visible/hidden, lockable layers; text,
image, background, lower-third, announcement, scripture, ticker, alert,
countdown, and QR layer types; position, size, rotation, opacity, typography,
colour, border, shadow, and animation settings; built-in and saved single-layer
templates; undo/redo; and camera-only, camera-with-graphics, background,
picture-in-picture, split-screen, announcement, and scripture modes. The
Studio Preview renders the editable scene snapshot; Program and audience
outputs render an independent on-air snapshot. Graphic edits stay off Program
until TAKE and do not restart the SRT receiver. QR payloads are currently
limited to 106 UTF-8 bytes.

The Templates page provides searchable, categorized, favourite templates;
editable built-ins; persistent custom overlays; delete and restore-default
actions; and Preview staging for overlays and camera layouts. Default behavior
presets include date/time, countdown, ticker, credits, sponsor/slide rotation,
replay labeling, animated equalizer graphics, and animated backgrounds.
Transition presets select the effect used on the next TAKE. The replay preset
does not create or retrieve a video replay, and the equalizer animation is not
connected to live audio levels. Template scheduling, sharing, and import/export
are not currently supported.

## Media library and backgrounds

The Media Library and Backgrounds pages import and organize supported image,
video, and audio files; search and filter the SQLite catalog; mark favourites
and recent media; and manage ordered playlists. Imports and image decoding run
off the UI thread. Images are validated when imported, while video and audio
decoding depends on the installed GStreamer plugins. Preview and Program use
separate playback pipelines; taking or replacing a background updates the
appropriate scene without restarting the SRT receiver. The background page
provides playback, seek, loop, mute/volume, playlist auto-advance, and
cross-fade controls. Install the matching GStreamer plugins for the codecs
used by your media.

## Bible presentation

The Bible page browses books and chapters, searches text or scripture
references, prepares consecutive verses, and saves favourites, collections,
and recent passages. The operator can customize scripture typography and
background, then take it full-screen or as an overlay over the existing camera
composition. Preparing or changing scripture does not restart the SRT
receiver. No translation text is bundled or fetched from the internet.

Import a translation only when you have the right to use it. Use a UTF-8 JSON
file with `schemaVersion: 1`, a `translation` object containing `id`, `name`,
`language`, `license`, `licenseUrl` (HTTP or HTTPS), and `copyrightNotice`, and
a `books` array. Each book has a unique `name`, `abbreviation`, `testament`
(`OT`/`NT` or `Old Testament`/`New Testament`), and `chapters`, represented as
an ordered array of verse arrays. A verse may be a string or an object with a
`text` string. Verse arrays must be non-empty and in canonical order. Import
replaces an existing translation with the same ID atomically. License metadata
is recorded for attribution; it does not verify that you have permission to
import or use the dataset.

The Bible page can load the local `BIBLE/` folder as a batch or add one or more
JSON files. The included folder's legacy format is a 66-book JSON array with
`name`, `abbrev`, and nested `chapters` arrays. Importing these files requires
checking the local-use permission confirmation; the app labels their license
metadata as unverified, does not redistribute the files, and does not infer a
translation license. `KJV` is selected first when present. Keep the original
JSON files locally; packaged builds do not embed this folder.

## Announcements and worship presentations

The Announcements workspace stores editable announcements and reusable
announcement templates in SQLite, supports one-time local date/time schedules,
and plays ordered announcement playlists sequentially. The same workspace
manages text-file lyric imports, songs divided into slides (with optional
Verse/Chorus/Bridge headings), song playlists, and previous/next/TAKE controls.
Built-in event presets cover Sunday services, worship, conferences, special
programmes, sermons, prayer, announcements, and giving information.

The ticker supports direction, speed, text and background colours, transparent
backgrounds, placement, pause/resume, entrance/exit transitions, and emergency
styling. Service/event/custom countdowns, stopwatches, and count-up clocks have
configurable appearance and position. Studio quick actions switch between
camera, background, scripture, announcement, ticker, and timer output, or
black out and restore the previous program. These controls update the shared
composition; they do not stop the Android SRT receiver. Output overlays are
not written back into the received video stream.

## Preview and Program

Studio displays independent Preview and Program monitors. Prepare a scene by
editing graphics or loading a saved scene into Preview, choose a transition
style and duration, then press TAKE. CUT, fade, dissolve, slide, and wipe
transitions are supported; scene snapshots and named transition presets are
stored locally. Program remains on air while Preview is edited. Projector and
television windows render Program only. Freeze holds the last Program camera
frame without pausing or disconnecting the SRT receiver. Saved scenes can be
renamed, duplicated, reordered, and deleted.

The toolbar Refresh action clears decoded graphics render caches, refreshes the
display list, and reloads the active page. It does not erase SQLite settings,
delete imported media, or stop/restart the SRT receiver.

## Projects and settings

Projects can be created, opened, saved, saved as, duplicated, renamed, and
deleted from the Projects page. Project files include Preview/Program scenes,
graphics and saved graphics templates, scene and transition catalogs,
project-related display/composition preferences, media-library references and
playlists, Bible collections/favourites/recent references, and announcement,
song, and presentation-template data. Changes are automatically saved after a
short debounce; an unsaved workspace recovery file is maintained for restart
recovery.

Project files store references to imported media and locally installed Bible
translations; they do not copy media binaries or redistribute scripture text.
SRT listener state, pairing codes, and passphrases are excluded from project
settings. The Settings page covers desktop-side receiver, decoding, rendering,
graphics, transition, display, media, Bible, appearance, and shortcut
preferences. Settings can be exported to and restored from `.smbak` files.

## Android pairing

The Studio connection panel requires only the six-digit Android pairing code.
The desktop advertises its receiver through DNS-SD, binds on port 9001, and
uses the receiver's built-in latency, timeout, and reconnection defaults. The
AES-128 passphrase is derived locally from the code and is not stored. Keep
both devices on the same local network and start Master production on Android.
If no Android caller arrives within the connection timeout, the panel switches
to a waiting status while keeping the listener available. After a caller
disconnects, the receiver reopens the listener so Master production can be
started again without restarting the desktop app.

The receiver bounds its encoded and decoded GStreamer queues and coalesces
pending GUI frame updates to the latest frame, preventing UI stalls from
building an unbounded frame backlog. The Video Input panel reports frames
coalesced for GUI delivery. Decoded frames are checked for valid dimensions,
stride, and a 64 MiB allocation limit; a stream that sends data but produces
no decodable frames times out with a diagnostic. GStreamer `decodebin` selects
from installed decoders by plugin rank, so hardware decoding is available only
when a compatible hardware decoder plugin is installed and selected.

The local encrypted SRT integration test covers H.264 reception, initial wait,
reconnection, and GUI-frame coalescing. It is not a substitute for testing the
actual Android app, network interruptions, external displays, a two-hour soak,
or a clean Windows release installation. SMSTUDIO DESKTOP must not be treated
as production-ready until those deployment-specific checks have been completed.

## Emergency presentation controls

The Studio workspace provides LIVE, ALERT, BLACK, BACKGROUND, and RESTORE
controls. LIVE returns to the incoming camera without stopping the receiver.
ALERT displays the title and message configured in Settings as a full-screen
emergency card. BACKGROUND switches to a configured still image from the media
library; the output stays black while that image loads. RESTORE returns to the
previous composition and, when applicable, reloads the prior Program
background. Select the fallback still image and enter a non-empty emergency
message in Settings before the corresponding actions are used.

All five actions have editable shortcuts under Settings > Keyboard shortcuts.
Defaults are Ctrl+Alt+Shift+1 through Ctrl+Alt+Shift+5 in LIVE, ALERT, BLACK,
BACKGROUND, RESTORE order. These shortcuts are scoped to the application
window; they are not registered as system-wide hotkeys. Enter portable Qt
shortcut sequences in Settings; blank disables a shortcut, and invalid or
duplicate emergency sequences are rejected.

## Project layout

- `src/` — C++ modules and module interfaces
- `resources/qml/` — Qt Quick application and reusable components
- `resources/` — icons and future visual assets
- `database/` — SQLite schema
- `docs/` — architecture and links to Stage 0 compatibility reports
- `tests/` — focused CTest/Qt Test coverage

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for module and threading
boundaries and the supported Android receiver protocol.
