#include "BackgroundPlaybackEngine.h"

#include "composition/ProgramComposition.h"
#include "MediaLibrary.h"

#include <QFileInfo>
#include <QImageReader>
#include <QLoggingCategory>
#include <QMetaObject>
#include <QPointer>
#include <QUrl>

#include <gst/video/video.h>

#include <algorithm>

namespace {
Q_LOGGING_CATEGORY(backgroundPlaybackLog, "smstudio.library.backgrounds")

struct SampleContext {
    QPointer<BackgroundPlaybackEngine> engine;
    bool program = false;
    quint64 generation = 0;
};

QString gstMessageText(GstMessage* message) {
    GError* error = nullptr;
    gchar* debug = nullptr;
    gst_message_parse_error(message, &error, &debug);
    QString result = error ? QString::fromUtf8(error->message)
                           : QStringLiteral("GStreamer reported a playback error.");
    if (debug && *debug) {
        result += QStringLiteral(" (%1)").arg(QString::fromUtf8(debug));
    }
    if (error) {
        g_error_free(error);
    }
    g_free(debug);
    return result;
}

QImage sampleToImage(GstSample* sample) {
    GstCaps* caps = gst_sample_get_caps(sample);
    GstBuffer* buffer = gst_sample_get_buffer(sample);
    GstVideoInfo info;
    gst_video_info_init(&info);
    if (!caps || !buffer || !gst_video_info_from_caps(&info, caps)) {
        return {};
    }

    GstVideoFrame mapped;
    if (!gst_video_frame_map(&mapped, &info, buffer, GST_MAP_READ)) {
        return {};
    }
    const QImage view(
        static_cast<const uchar*>(GST_VIDEO_FRAME_PLANE_DATA(&mapped, 0)),
        GST_VIDEO_INFO_WIDTH(&info),
        GST_VIDEO_INFO_HEIGHT(&info),
        GST_VIDEO_FRAME_PLANE_STRIDE(&mapped, 0),
        QImage::Format_ARGB32);
    QImage result = view.copy();
    gst_video_frame_unmap(&mapped);
    return result;
}

QImage defaultPreviewFrame(const QVariantMap& item) {
    const QString thumbnailPath =
        item.value(QStringLiteral("thumbnailPath")).toString();
    QImage image(thumbnailPath);
    if (!image.isNull()) {
        return image;
    }
    image = QImage(480, 270, QImage::Format_ARGB32_Premultiplied);
    image.fill(QColor(QStringLiteral("#151c25")));
    return image;
}
}

BackgroundPlaybackEngine::BackgroundPlaybackEngine(MediaLibrary* library,
                                                   ProgramComposition* composition,
                                                   QObject* parent)
    : QObject(parent),
      m_library(library),
      m_composition(composition) {
    m_imagePool.setMaxThreadCount(2);
    m_updateTimer.setInterval(100);
    connect(&m_updateTimer, &QTimer::timeout,
            this, &BackgroundPlaybackEngine::updatePlaybackState);
    m_autoAdvanceTimer.setSingleShot(true);
    connect(&m_autoAdvanceTimer, &QTimer::timeout,
            this, &BackgroundPlaybackEngine::advanceProgramPlaylist);
}

BackgroundPlaybackEngine::~BackgroundPlaybackEngine() {
    shutdown();
}

bool BackgroundPlaybackEngine::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (!m_library || !m_composition) {
        const QString message = QStringLiteral(
            "Background playback requires a media library, worker pool, and composition.");
        if (errorMessage) {
            *errorMessage = message;
        }
        setErrorMessage(message);
        return false;
    }
    m_acceptImageLoads = true;
    m_acceptVideoSamples = true;
    m_initialized = true;
    return true;
}

void BackgroundPlaybackEngine::shutdown() noexcept {
    m_autoAdvanceTimer.stop();
    m_updateTimer.stop();
    m_acceptImageLoads = false;
    m_acceptVideoSamples = false;
    m_imagePool.clear();
    m_imagePool.waitForDone();
    releasePlayer(m_preview);
    releasePlayer(m_program);
    if (m_composition) {
        m_composition->clearBackground();
    }
    m_initialized = false;
}

QImage BackgroundPlaybackEngine::previewFrame() const { return m_preview.frame; }
bool BackgroundPlaybackEngine::hasPreviewFrame() const { return !m_preview.frame.isNull(); }
QString BackgroundPlaybackEngine::previewMediaId() const { return m_preview.mediaId; }
QString BackgroundPlaybackEngine::previewName() const { return m_preview.name; }
QString BackgroundPlaybackEngine::previewMediaType() const { return m_preview.mediaType; }
QString BackgroundPlaybackEngine::previewState() const { return m_preview.state; }
double BackgroundPlaybackEngine::previewPositionMs() const { return m_preview.positionMs; }
double BackgroundPlaybackEngine::previewDurationMs() const { return m_preview.durationMs; }
bool BackgroundPlaybackEngine::previewCanSeek() const {
    return m_preview.mediaType == QStringLiteral("video") && m_preview.durationMs > 0;
}
bool BackgroundPlaybackEngine::previewLoop() const { return m_preview.loop; }
double BackgroundPlaybackEngine::previewVolume() const { return m_preview.volume; }
bool BackgroundPlaybackEngine::previewMuted() const { return m_preview.muted; }
QString BackgroundPlaybackEngine::programMediaId() const { return m_program.mediaId; }
QString BackgroundPlaybackEngine::programName() const { return m_program.name; }
QString BackgroundPlaybackEngine::programMediaType() const { return m_program.mediaType; }
QString BackgroundPlaybackEngine::programState() const { return m_program.state; }
double BackgroundPlaybackEngine::programPositionMs() const { return m_program.positionMs; }
double BackgroundPlaybackEngine::programDurationMs() const { return m_program.durationMs; }
bool BackgroundPlaybackEngine::programCanSeek() const {
    return m_program.mediaType == QStringLiteral("video") && m_program.durationMs > 0;
}
bool BackgroundPlaybackEngine::programLoop() const { return m_program.loop; }
double BackgroundPlaybackEngine::programVolume() const { return m_program.volume; }
bool BackgroundPlaybackEngine::programMuted() const { return m_program.muted; }
bool BackgroundPlaybackEngine::autoAdvance() const { return m_autoAdvance; }
int BackgroundPlaybackEngine::autoAdvanceSeconds() const { return m_autoAdvanceSeconds; }
QString BackgroundPlaybackEngine::autoAdvancePlaylist() const { return m_autoAdvancePlaylist; }
int BackgroundPlaybackEngine::transitionDurationMs() const {
    return m_transitionDurationMs;
}
QString BackgroundPlaybackEngine::errorMessage() const { return m_errorMessage; }

bool BackgroundPlaybackEngine::loadPreview(const QString& mediaId) {
    return load(m_preview, false, mediaId);
}

void BackgroundPlaybackEngine::clearPreview() {
    releasePlayer(m_preview);
    const quint64 nextGeneration = m_preview.loadGeneration + 1;
    m_preview = PlayerSlot{};
    m_preview.loadGeneration = nextGeneration;
    emit previewChanged();
    emit previewFrameChanged();
}

bool BackgroundPlaybackEngine::takePreviewToProgram() {
    if (m_preview.mediaId.isEmpty() || m_preview.frame.isNull()
        || m_preview.mediaType == QStringLiteral("audio")) {
        setErrorMessage(QStringLiteral("Prepare an image or video in Preview first."));
        return false;
    }
    return loadProgram(m_preview.mediaId);
}

bool BackgroundPlaybackEngine::loadProgram(const QString& mediaId) {
    const QVariantMap item = m_library ? m_library->itemById(mediaId) : QVariantMap{};
    if (item.value(QStringLiteral("mediaType")).toString()
        == QStringLiteral("audio")) {
        setErrorMessage(QStringLiteral(
            "Audio-only files can be previewed, but cannot be used as a visual background."));
        return false;
    }
    return load(m_program, true, mediaId);
}

void BackgroundPlaybackEngine::clearProgram() {
    m_autoAdvanceTimer.stop();
    releasePlayer(m_program);
    const quint64 nextGeneration = m_program.loadGeneration + 1;
    m_program = PlayerSlot{};
    m_program.loadGeneration = nextGeneration;
    if (m_composition) {
        m_composition->clearBackground();
    }
    emit programChanged();
}

void BackgroundPlaybackEngine::playPreview() {
    if (!m_preview.player) {
        return;
    }
    if (gst_element_set_state(m_preview.player, GST_STATE_PLAYING)
        == GST_STATE_CHANGE_FAILURE) {
        setErrorMessage(QStringLiteral("The preview video could not start."));
        return;
    }
    m_preview.state = QStringLiteral("Playing");
    m_updateTimer.start();
    emit previewChanged();
}

void BackgroundPlaybackEngine::pausePreview() {
    if (!m_preview.player) {
        return;
    }
    gst_element_set_state(m_preview.player, GST_STATE_PAUSED);
    m_preview.state = QStringLiteral("Paused");
    emit previewChanged();
}

void BackgroundPlaybackEngine::stopPreview() {
    if (!m_preview.player) {
        return;
    }
    gst_element_set_state(m_preview.player, GST_STATE_READY);
    m_preview.positionMs = 0;
    m_preview.state = QStringLiteral("Stopped");
    emit previewChanged();
}

void BackgroundPlaybackEngine::seekPreview(double positionMs) {
    seek(m_preview, false, positionMs);
}

void BackgroundPlaybackEngine::playProgram() {
    if (!m_program.player) {
        return;
    }
    if (gst_element_set_state(m_program.player, GST_STATE_PLAYING)
        == GST_STATE_CHANGE_FAILURE) {
        setErrorMessage(QStringLiteral("The programme background video could not start."));
        return;
    }
    m_program.state = QStringLiteral("Playing");
    m_updateTimer.start();
    emit programChanged();
}

void BackgroundPlaybackEngine::pauseProgram() {
    if (!m_program.player) {
        return;
    }
    gst_element_set_state(m_program.player, GST_STATE_PAUSED);
    m_program.state = QStringLiteral("Paused");
    emit programChanged();
}

void BackgroundPlaybackEngine::stopProgram() {
    if (!m_program.player) {
        return;
    }
    gst_element_set_state(m_program.player, GST_STATE_READY);
    m_program.positionMs = 0;
    m_program.state = QStringLiteral("Stopped");
    emit programChanged();
}

void BackgroundPlaybackEngine::seekProgram(double positionMs) {
    seek(m_program, true, positionMs);
}

void BackgroundPlaybackEngine::setPreviewLoop(bool enabled) {
    setSlotLoop(m_preview, false, enabled);
}
void BackgroundPlaybackEngine::setPreviewVolume(double volume) {
    setSlotVolume(m_preview, false, volume);
}
void BackgroundPlaybackEngine::setPreviewMuted(bool muted) {
    setSlotMuted(m_preview, false, muted);
}
void BackgroundPlaybackEngine::setProgramLoop(bool enabled) {
    setSlotLoop(m_program, true, enabled);
}
void BackgroundPlaybackEngine::setProgramVolume(double volume) {
    setSlotVolume(m_program, true, volume);
}
void BackgroundPlaybackEngine::setProgramMuted(bool muted) {
    setSlotMuted(m_program, true, muted);
}

void BackgroundPlaybackEngine::setAutoAdvance(bool enabled) {
    if (m_autoAdvance == enabled) {
        return;
    }
    if (enabled && m_autoAdvancePlaylist.isEmpty()) {
        setErrorMessage(QStringLiteral(
            "Choose a playlist before enabling auto-advance."));
        emit autoAdvanceChanged();
        return;
    }
    m_autoAdvance = enabled;
    if (m_autoAdvance && !m_program.player) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    } else if (m_autoAdvance && m_program.mediaType == QStringLiteral("image")) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    } else if (m_autoAdvance && m_program.player
               && m_program.mediaType == QStringLiteral("video")) {
        m_autoAdvanceTimer.stop();
    } else {
        m_autoAdvanceTimer.stop();
    }
    emit autoAdvanceChanged();
}

void BackgroundPlaybackEngine::setAutoAdvanceSeconds(int seconds) {
    const int bounded = qBound(5, seconds, 86400);
    if (m_autoAdvanceSeconds == bounded) {
        return;
    }
    m_autoAdvanceSeconds = bounded;
    if (m_autoAdvance && !m_program.player) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    } else if (m_autoAdvance && m_program.mediaType == QStringLiteral("image")) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    }
    emit autoAdvanceChanged();
}

void BackgroundPlaybackEngine::setAutoAdvancePlaylist(const QString& playlist) {
    if (m_autoAdvancePlaylist == playlist) {
        return;
    }
    m_autoAdvancePlaylist = playlist;
    if (m_autoAdvance && playlist.isEmpty()) {
        m_autoAdvance = false;
        m_autoAdvanceTimer.stop();
    } else if (m_autoAdvance && !m_program.player) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    }
    emit autoAdvanceChanged();
}

void BackgroundPlaybackEngine::setTransitionDurationMs(int durationMs) {
    const int bounded = qBound(0, durationMs, 10000);
    if (m_transitionDurationMs == bounded) {
        return;
    }
    m_transitionDurationMs = bounded;
    emit transitionDurationChanged();
}

GstFlowReturn BackgroundPlaybackEngine::consumeSample(GstAppSink* sink,
                                                       gpointer userData) {
    return consume(sink, userData, false);
}

GstFlowReturn BackgroundPlaybackEngine::consumePreroll(GstAppSink* sink,
                                                        gpointer userData) {
    return consume(sink, userData, true);
}

GstFlowReturn BackgroundPlaybackEngine::consume(GstAppSink* sink,
                                                 gpointer userData,
                                                 bool preroll) {
    auto* context = static_cast<SampleContext*>(userData);
    if (!context || !context->engine) {
        return GST_FLOW_FLUSHING;
    }
    GstSample* sample = preroll ? gst_app_sink_pull_preroll(sink)
                                : gst_app_sink_pull_sample(sink);
    if (!sample) {
        return GST_FLOW_EOS;
    }
    const QImage image = sampleToImage(sample);
    gst_sample_unref(sample);
    if (!image.isNull()) {
        const QPointer<BackgroundPlaybackEngine> guard = context->engine;
        const bool program = context->program;
        const quint64 generation = context->generation;
        QMetaObject::invokeMethod(
            guard.data(),
            [guard, program, generation, image] {
                if (guard) {
                    guard->updateFrame(program, generation, image);
                }
            },
            Qt::QueuedConnection);
    }
    return GST_FLOW_OK;
}

bool BackgroundPlaybackEngine::load(PlayerSlot& slot, bool program,
                                    const QString& mediaId) {
    if (!m_initialized) {
        setErrorMessage(QStringLiteral("Background playback is not initialized."));
        return false;
    }
    const QVariantMap item = m_library->itemById(mediaId);
    if (item.isEmpty()) {
        setErrorMessage(QStringLiteral("The selected media entry no longer exists."));
        return false;
    }
    const QString path = item.value(QStringLiteral("filePath")).toString();
    if (!QFileInfo::exists(path)) {
        setErrorMessage(QStringLiteral("The media file is missing: %1").arg(path));
        return false;
    }

    if (program) {
        m_autoAdvanceTimer.stop();
    }
    ++slot.loadGeneration;
    const quint64 generation = slot.loadGeneration;
    releasePlayer(slot);
    slot.loadGeneration = generation;
    slot.mediaId = mediaId;
    slot.name = item.value(QStringLiteral("displayName")).toString();
    slot.mediaType = item.value(QStringLiteral("mediaType")).toString();
    slot.durationMs = item.value(QStringLiteral("durationMs"), -1).toDouble();
    slot.positionMs = 0.0;
    slot.frame = defaultPreviewFrame(item);
    slot.state = QStringLiteral("Loaded");
    slot.volume = 0.75;
    slot.muted = !program;
    slot.pendingTransition = program;

    if (slot.mediaType == QStringLiteral("image")) {
        if (!m_acceptImageLoads) {
            slot.state = QStringLiteral("Error");
            setErrorMessage(QStringLiteral("The image loader is shutting down."));
            return false;
        }
        m_imagePool.start(QRunnable::create(
                [guard = QPointer<BackgroundPlaybackEngine>(this), generation,
                 program, path, item] {
                    QImageReader reader(path);
                    QImage image = reader.read();
                    QString failure;
                    if (image.isNull()) {
                        failure = QStringLiteral("The image could not be decoded: %1")
                                      .arg(reader.errorString());
                    } else if (image.hasAlphaChannel()) {
                        image = image.convertToFormat(QImage::Format_ARGB32_Premultiplied);
                    } else {
                        image = image.convertToFormat(QImage::Format_RGB32);
                    }
                    if (!guard) {
                        return;
                    }
                    QMetaObject::invokeMethod(
                        guard.data(),
                        [guard, generation, program, image, failure, item] {
                            if (!guard) {
                                return;
                            }
                            PlayerSlot& target = program
                                ? guard->m_program : guard->m_preview;
                            if (target.loadGeneration != generation) {
                                return;
                            }
                            if (!failure.isEmpty()) {
                                target.state = QStringLiteral("Error");
                                guard->setErrorMessage(failure);
                                if (program) {
                                    emit guard->programChanged();
                                } else {
                                    emit guard->previewChanged();
                                }
                                return;
                            }
                            target.frame = image;
                            target.durationMs = 0.0;
                            target.state = QStringLiteral("Ready");
                            if (program) {
                                guard->m_composition->beginBackgroundTransition(
                                    guard->m_transitionDurationMs);
                                guard->m_composition->setBackgroundFrame(image);
                                guard->m_composition->setBackgroundMedia(
                                    item.value(QStringLiteral("mediaId")).toString(),
                                    QStringLiteral("image"));
                                target.pendingTransition = false;
                                guard->m_library->markRecentlyUsed(
                                    item.value(QStringLiteral("mediaId")).toString());
                                if (guard->m_autoAdvance) {
                                    guard->m_autoAdvanceTimer.start(
                                        guard->m_autoAdvanceSeconds * 1000);
                                }
                                emit guard->programChanged();
                            } else {
                                emit guard->previewFrameChanged();
                                emit guard->previewChanged();
                            }
                            guard->setErrorMessage({});
                        },
                        Qt::QueuedConnection);
                }));
        if (program) {
            emit programChanged();
        } else {
            emit previewFrameChanged();
            emit previewChanged();
        }
        return true;
    }

    if (slot.mediaType == QStringLiteral("video")
        || slot.mediaType == QStringLiteral("audio")) {
        if (!startVideo(slot, program, path)) {
            return false;
        }
    }

    if (program && slot.mediaType == QStringLiteral("video")) {
        m_library->markRecentlyUsed(mediaId);
        emit programChanged();
        playProgram();
    } else {
        emit previewFrameChanged();
        emit previewChanged();
    }
    setErrorMessage({});
    return true;
}

bool BackgroundPlaybackEngine::startVideo(PlayerSlot& slot, bool program,
                                          const QString& filePath) {
    GstElement* player = gst_element_factory_make("playbin", nullptr);
    if (!player) {
        slot.state = QStringLiteral("Error");
        setErrorMessage(QStringLiteral("GStreamer playbin is not installed."));
        return false;
    }
    GstElement* videoSink = gst_element_factory_make("appsink", nullptr);
    if (!videoSink) {
        gst_object_unref(player);
        slot.state = QStringLiteral("Error");
        setErrorMessage(QStringLiteral("GStreamer appsink is not installed."));
        return false;
    }

    GstCaps* caps = gst_caps_from_string("video/x-raw,format=BGRA");
    g_object_set(videoSink, "caps", caps, "sync", TRUE, "max-buffers", 2,
                 "drop", TRUE, nullptr);
    gst_caps_unref(caps);
    if (slot.mediaType == QStringLiteral("audio")) {
        g_object_set(videoSink, "emit-signals", FALSE, nullptr);
    }
    auto* context = new SampleContext{
        QPointer<BackgroundPlaybackEngine>(this), program, slot.loadGeneration};
    GstAppSinkCallbacks callbacks{};
    callbacks.new_preroll = &BackgroundPlaybackEngine::consumePreroll;
    callbacks.new_sample = &BackgroundPlaybackEngine::consumeSample;
    gst_app_sink_set_callbacks(GST_APP_SINK(videoSink), &callbacks, context,
        [](gpointer data) { delete static_cast<SampleContext*>(data); });

    GstElement* audioSink = gst_element_factory_make("autoaudiosink", nullptr);
    if (!audioSink) {
        audioSink = gst_element_factory_make("fakesink", nullptr);
    }
    if (!audioSink) {
        gst_object_unref(videoSink);
        gst_object_unref(player);
        slot.state = QStringLiteral("Error");
        setErrorMessage(QStringLiteral("No GStreamer audio sink is available."));
        return false;
    }

    const QByteArray uri = QUrl::fromLocalFile(filePath).toEncoded();
    g_object_set(player, "uri", uri.constData(),
                 "video-sink", videoSink, "audio-sink", audioSink,
                 "volume", slot.volume, "mute", slot.muted, nullptr);
    gst_object_unref(videoSink);
    gst_object_unref(audioSink);
    slot.player = player;
    slot.state = QStringLiteral("Paused");
    m_updateTimer.start();

    if (gst_element_set_state(player, GST_STATE_PAUSED) == GST_STATE_CHANGE_FAILURE) {
        releasePlayer(slot);
        slot.state = QStringLiteral("Error");
        setErrorMessage(QStringLiteral("The video format could not be opened by GStreamer."));
        return false;
    }
    return true;
}

void BackgroundPlaybackEngine::releasePlayer(PlayerSlot& slot) {
    if (!slot.player) {
        return;
    }
    gst_element_set_state(slot.player, GST_STATE_NULL);
    gst_element_get_state(slot.player, nullptr, nullptr, GST_SECOND);
    gst_object_unref(slot.player);
    slot.player = nullptr;
}

void BackgroundPlaybackEngine::updateFrame(bool program, quint64 generation,
                                           const QImage& frame) {
    if (!m_acceptVideoSamples) {
        return;
    }
    PlayerSlot& slot = program ? m_program : m_preview;
    if (slot.loadGeneration != generation || frame.isNull()) {
        return;
    }
    slot.frame = frame;
    bool programStateChanged = false;
    if (program) {
        if (slot.pendingTransition) {
            m_composition->beginBackgroundTransition(m_transitionDurationMs);
            m_composition->setBackgroundMedia(slot.mediaId, slot.mediaType);
            slot.pendingTransition = false;
            m_library->markRecentlyUsed(slot.mediaId);
            programStateChanged = true;
        }
        m_composition->setBackgroundFrame(frame);
        slot.state = QStringLiteral("Ready");
        if (programStateChanged) {
            emit programChanged();
        }
    } else {
        emit previewFrameChanged();
    }
}

void BackgroundPlaybackEngine::updatePlaybackState() {
    updateSlotFromBus(m_preview, false);
    updateSlotFromBus(m_program, true);

    for (auto pair : {qMakePair(&m_preview, false), qMakePair(&m_program, true)}) {
        PlayerSlot& slot = *pair.first;
        if (!slot.player) {
            continue;
        }
        gint64 position = GST_CLOCK_TIME_NONE;
        gint64 duration = GST_CLOCK_TIME_NONE;
        if (gst_element_query_position(slot.player, GST_FORMAT_TIME, &position)
            && position >= 0) {
            slot.positionMs = static_cast<double>(position) / GST_MSECOND;
        }
        if (gst_element_query_duration(slot.player, GST_FORMAT_TIME, &duration)
            && duration > 0) {
            slot.durationMs = static_cast<double>(duration) / GST_MSECOND;
        }
        if (pair.second) {
            emit programChanged();
        } else {
            emit previewChanged();
        }
    }

    if (!m_preview.player && !m_program.player) {
        m_updateTimer.stop();
    }
}

void BackgroundPlaybackEngine::updateSlotFromBus(PlayerSlot& slot, bool program) {
    if (!slot.player) {
        return;
    }
    GstBus* bus = gst_element_get_bus(slot.player);
    if (!bus) {
        return;
    }
    GstMessage* message = nullptr;
    while ((message = gst_bus_pop_filtered(
                bus, static_cast<GstMessageType>(
                         GST_MESSAGE_ERROR | GST_MESSAGE_EOS))) != nullptr) {
        if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_ERROR) {
            slot.state = QStringLiteral("Error");
            setErrorMessage(gstMessageText(message));
            if (program) {
                emit programChanged();
            } else {
                emit previewChanged();
            }
        } else if (slot.loop) {
            gst_element_seek_simple(slot.player, GST_FORMAT_TIME,
                static_cast<GstSeekFlags>(GST_SEEK_FLAG_FLUSH | GST_SEEK_FLAG_KEY_UNIT), 0);
        } else {
            slot.state = QStringLiteral("Ended");
            if (program) {
                m_autoAdvanceTimer.stop();
            }
            if (program && m_autoAdvance) {
                advanceProgramPlaylist();
            }
            if (program) {
                emit programChanged();
            } else {
                emit previewChanged();
            }
        }
        gst_message_unref(message);
    }
    gst_object_unref(bus);
}

void BackgroundPlaybackEngine::setErrorMessage(const QString& message) {
    if (m_errorMessage == message) {
        return;
    }
    m_errorMessage = message;
    emit errorMessageChanged();
    if (!message.isEmpty()) {
        qCWarning(backgroundPlaybackLog).noquote() << message;
        emit errorOccurred(message);
    }
}

void BackgroundPlaybackEngine::advanceProgramPlaylist() {
    const QVariantList playlist = m_library->playlistItems(m_autoAdvancePlaylist);
    if (playlist.isEmpty()) {
        setErrorMessage(QStringLiteral(
            "The selected auto-advance playlist is empty."));
        return;
    }
    int currentIndex = -1;
    for (int i = 0; i < playlist.size(); ++i) {
        if (playlist.at(i).toMap().value(QStringLiteral("mediaId")).toString()
            == m_program.mediaId) {
            currentIndex = i;
            break;
        }
    }
    const int nextIndex = (currentIndex + 1) % playlist.size();
    const QString nextId = playlist.at(nextIndex).toMap()
                               .value(QStringLiteral("mediaId")).toString();
    if (!loadProgram(nextId) && m_autoAdvance) {
        m_autoAdvanceTimer.start(m_autoAdvanceSeconds * 1000);
    }
}

void BackgroundPlaybackEngine::setSlotLoop(PlayerSlot& slot, bool program,
                                           bool enabled) {
    if (slot.loop == enabled) {
        return;
    }
    slot.loop = enabled;
    if (program) {
        emit programChanged();
    } else {
        emit previewChanged();
    }
}

void BackgroundPlaybackEngine::setSlotVolume(PlayerSlot& slot, bool program,
                                             double volume) {
    const double bounded = qBound(0.0, volume, 1.0);
    if (qFuzzyCompare(slot.volume + 1.0, bounded + 1.0)) {
        return;
    }
    slot.volume = bounded;
    if (slot.player) {
        g_object_set(slot.player, "volume", slot.volume, nullptr);
    }
    if (program) {
        emit programChanged();
    } else {
        emit previewChanged();
    }
}

void BackgroundPlaybackEngine::setSlotMuted(PlayerSlot& slot, bool program,
                                             bool muted) {
    if (slot.muted == muted) {
        return;
    }
    slot.muted = muted;
    if (slot.player) {
        g_object_set(slot.player, "mute", slot.muted, nullptr);
    }
    if (program) {
        emit programChanged();
    } else {
        emit previewChanged();
    }
}

void BackgroundPlaybackEngine::seek(PlayerSlot& slot, bool program,
                                    double positionMs) {
    if (!slot.player || slot.durationMs <= 0) {
        return;
    }
    const double bounded = qBound(0.0, positionMs, slot.durationMs);
    const gint64 position = static_cast<gint64>(bounded * GST_MSECOND);
    if (!gst_element_seek_simple(slot.player, GST_FORMAT_TIME,
            static_cast<GstSeekFlags>(GST_SEEK_FLAG_FLUSH | GST_SEEK_FLAG_KEY_UNIT),
            position)) {
        setErrorMessage(QStringLiteral("The selected video position could not be reached."));
        return;
    }
    slot.positionMs = bounded;
    if (program) {
        emit programChanged();
    } else {
        emit previewChanged();
    }
}
