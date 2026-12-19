# Architecture

SMSTUDIO DESKTOP is a Windows-first C++20 / Qt 6 Quick application. Stage 2
receives the Android Master desktop-output stream as an SRT Listener, parses
and decodes the H.264 Annex-B elementary stream, and publishes decoded frames
to the program composition. Stage 3 routes that composition to independent
windowed or fullscreen output windows. Stage 4 adds an independent graphics
engine and shared QML scene renderer. Stage 8 adds independent scene
snapshots, transition playback, and scene management. Stages 6–7 add
scripture, announcements, lyrics, live tickers, timers, and quick presentation actions.
Audio-source workflows remain unimplemented.

## Module boundaries

| Module | Responsibility / contract |
|---|---|
| Application Core | Startup, shutdown, error reporting, structured logging, worker pool |
| SRT Receiver | `SrtProgramReceiver` implements `ISrtReceiver`, owns the SRT Listener pipeline, and emits message/error callbacks |
| Networking | `DnsSdServiceAdvertiser`; advertises `SMSTUDIO-DESKTOP` / `_smstudio-desktop._tcp.` for Android NSD |
| Media Decoder | GStreamer `h264parse ! decodebin`; consumes the continuous Annex-B byte stream asynchronously |
| Audio Engine | `IAudioEngine`; consumes PCM packets independently of UI |
| Video Renderer | `IVideoRenderer`; accepts decoded frames for display |
| Graphics Engine | `GraphicsEngine` implements `IGraphicsEngine`; manages persistent, editable layers, templates, undo/redo, image cache, and QR generation |
| Composition Engine | `ProgramComposition` provides a stable decoded program-frame source; `CompositionView.qml` composites it with graphics without changing receiver state |
| Scene Manager | `SceneManager` snapshots Preview and Program independently, promotes Preview on TAKE, and persists scenes and transition presets |
| Presentation Engine | `PresentationManager`; mirrors the program composition into dedicated output windows |
| Bible Module | `BibleModule` implements `IBibleModule`; stores locally imported translation metadata and verses, search/navigation state, favourites, collections, and recent passages in SQLite |
| Worship Presentation | `WorshipPresentationModule`; manages announcements, schedules, announcement templates, lyric slides, playlists, event presets, ticker state, timers, and program quick actions |
| Media Library | `IMediaLibrary`; catalog and rescan boundary |
| Transition Engine | `TransitionEngine` implements `ITransitionEngine`; drives cut, fade, dissolve, slide, and wipe timing without touching SRT |
| Display Manager | `WindowsDisplayManager`; live monitor enumeration, supported display modes, and guarded Win32 mode switching |
| Project Manager | `IProjectStore`; atomic `.smproj` lifecycle, autosave/recovery, project-state serialization, and settings backup/restore |
| Settings Manager | `ISettingsStore`; SQLite-backed key/value persistence with transactional backup restoration |

Interfaces live in their respective module directories. The UI communicates
with the application controller and Qt properties/signals only; QML does not
own GStreamer pipelines, SRT sockets, or decoder objects. Studio Preview reads
the editor snapshot; the operator Program monitor and external outputs read
the Program snapshot. Transitions render both snapshots over the same live
camera source. Graphics edits do not alter Program until TAKE and never restart
SRT reception. The Graphics
page supports image/text layers, lower thirds, announcements, scripture,
tickers, alerts, countdowns and QR codes; normalized layer geometry, opacity,
graphic rotation, typography, colour, border, shadow, entrance/exit effects,
ordering, visibility, locking, built-in/user templates, undo and redo.
Composition modes include camera only, camera with graphics, full-screen
background, picture-in-picture, split-screen, full-screen announcement, and
scripture presentation. The shared composition also renders presentation
cards, ticker and timer overlays, and a final blackout layer.

The Stage 5 Media Library stores imported assets and their metadata, favourites,
recent-use timestamps, category/folder organization, and playlists in SQLite.
Imports and thumbnail generation run in a worker pool. `BackgroundPlaybackEngine`
owns independent GStreamer playback slots for Preview and Program and decodes
images off the UI thread. Program frames are published to `ProgramComposition`,
so replacing a background does not restart or modify the SRT receiver. Static
images and video backgrounds use the same composition view beneath graphics;
audio-only media can be previewed but cannot be sent to Program.

Layer and template data are stored as JSON values in the SQLite settings store.
Imported image files are copied to `graphics/assets` beside the settings
database to keep paths stable. The workspace Refresh action clears the
in-memory graphics image cache and Qt pixmap cache, refreshes display
enumeration, and reloads the current QML page. It intentionally does not clear
persistent settings or interrupt the SRT listener.

## Bible presentation

`BibleModule` owns its Bible SQLite database connection on the application
thread. Translation imports are parsed and written on a single-worker pool;
each import uses a transaction so replacing a translation cannot leave a
partially imported catalog. JSON imports require schema version 1 and
translation, language, license, license URL, and copyright-notice metadata.
Books and their verses are supplied in canonical order. The application stores
the declared license details but cannot determine whether the user is
authorized to import or display a translation; it neither scrapes nor bundles
translation content.

Search results and the prepared passage remain operator-side until TAKE.
TAKE/clear updates scripture state on `ProgramComposition`; its shared
`CompositionView.qml` renders scripture over the camera composition or in
full-screen mode without modifying the SRT stream. Bible background choices
reuse the media library and background playback engine.

## Worship presentation

`WorshipPresentationModule` stores announcements, announcement templates,
song slide sequences, and ordered announcement/song playlists in the existing
SQLite database. Schedules are interpreted using local date/time input,
normalized to UTC, and delivered in order. Playlist advancement, schedule
delivery, lyric navigation, ticker state, and timer state are application
services rather than UI-owned playback logic.

The module sends validated presentation-card, ticker, and timer state to
`ProgramComposition`, and `SceneManager` captures the on-air state for Program.
`CompositionScene.qml` renders each state; `CompositionView.qml` composites
Preview, Program, and transition layers. Announcement and
lyric cards can be full-screen or layered over the camera/background
composition. Countdown, count-up, and stopwatch values use a monotonic-in-use
elapsed-time calculation based on wall-clock deltas; pausing preserves elapsed
time. Studio quick actions change the composition mode or blackout state but
do not stop the receiver. Blackout stores the prior visible composition state
and Restore reinstates it.

Event presets are built-in style definitions; announcement templates and
playlists are user data stored locally. Imported lyric files are read as plain
UTF-8 text and divided into slides on blank lines; recognized first-line
section headings are retained as Verse/Chorus labels.

## Preview and Program scenes

`GraphicsEngine` remains the editable scene model. `SceneManager` captures its
layers and composition mode into Preview while retaining separate Program and
previous-Program snapshots. Scripture, cards, tickers, timers, blackout, and
background IDs are included in each scene; the decoded camera frame remains a
live shared source. TAKE promotes the prepared Preview state, then
`TransitionEngine` advances the selected transition. External output windows
render Program only. Freeze suppresses new camera frames in Program renderers;
receiver decoding continues. Scene catalogs and named transition presets are
serialized through the SQLite-backed settings store, with generated preview
thumbnails in the scene catalog.

## Projects and settings

`ProjectManager` captures the `SceneManager` Preview/Program snapshots and
scene/transition catalogs, project-scoped desktop preferences, and the
project-owned rows for media references/playlists, Bible collections and
passage references, announcements, songs, and worship playlists. Project writes
use `QSaveFile` and a versioned JSON schema. A debounced autosave follows
persistable scene, template, library, and preference changes; a separate
workspace recovery document allows unsaved work to be restored after restart.
Settings backups serialize the full SQLite key/value store and are restored in
a transaction.

Project settings explicitly exclude SRT/receiver connection keys, pairing
codes, and passphrases. Imported media files and licensed Bible translation
content remain in their local libraries; projects store paths/IDs and
scripture references, not copies of those assets. Opening a project restores
its library records into the local catalog and refreshes the media model.

## External displays

The Displays page lists connected screens and their current modes, and exposes
Disabled, Windowed preview, fullscreen projector/television, and mirrored
output modes. Fullscreen audience outputs are borderless, topmost, cursor-free,
and exclude the screen currently hosting the operator window. Fit preserves
the program aspect ratio; Fill explicitly crops to fill the target. Windows
mode changes are applied only after confirmation and the saved original modes
are restored when output is disabled or the app shuts down. Windows desktop
notifications remain controlled by the operating system; enable Focus Assist
for uninterrupted projection. Physical multi-display behavior still requires
verification with the intended projector/TV setup.

## Threading and shutdown

The application shell keeps QML work on the GUI thread. `SrtProgramReceiver`
owns its listener and polls the GStreamer bus on a worker thread. GStreamer
performs parsing and decoding on streaming threads; decoded frames are copied
into `QImage` values and posted to the GUI thread. The UI never owns a socket
or media pipeline. `MediaTaskExecutor` remains available for future decode,
I/O, and catalog work. SRT payload bytes crossing threads are copied into
owned `QByteArray` values.

Shutdown order is: stop SRT reception and background playback, stop accepting
new worker tasks and wait for image/import jobs, close presentation windows
and restore display modes, stop worship timers and scheduling, close project
services, release GStreamer, close the SQLite databases, then flush and close
structured logs.

## Compatibility inputs

The authoritative Stage 0 reports remain at the workspace root under
[`../docs`](../../docs/ANDROID_COMPATIBILITY_REPORT.md). Android calls the
desktop's Listener after resolving its DNS-SD advertisement. The stream has
AES-128 encryption derived from the six-digit pairing code, no stream ID, and
raw video-only H.264 Annex-B at a configured 1280x720/30-fps/4-Mbit/s target.
PTS, audio, and container framing are absent. The preview preserves decoded
orientation and aspect ratio; Fit is non-cropping and Fill is an explicit crop.
Audio meters and controls are unavailable because this source emits no audio.
