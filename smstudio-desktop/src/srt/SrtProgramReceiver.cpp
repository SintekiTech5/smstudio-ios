#include "SrtProgramReceiver.h"

#include <gst/app/gstappsink.h>
#include <gst/video/video.h>

#include <QCryptographicHash>
#include <QHostAddress>
#include <QLoggingCategory>
#include <QMetaObject>
#include <QMutexLocker>
#include <QRegularExpression>
#include <QUrl>
#include <QUrlQuery>

#include <algorithm>
#include <chrono>
#include <cstring>

namespace {
Q_LOGGING_CATEGORY(srtReceiverLog, "smstudio.srt.receiver")

constexpr auto PipelineDescription =
    "srtsrc name=srtSource ! "
    "queue max-size-buffers=0 max-size-bytes=4194304 max-size-time=2000000000 ! "
    "video/x-h264,stream-format=byte-stream ! "
    "h264parse config-interval=-1 ! decodebin ! videoconvert ! "
    "video/x-raw,format=BGRA ! "
    "queue max-size-buffers=2 max-size-bytes=0 max-size-time=0 leaky=downstream ! "
    "appsink name=videoSink emit-signals=false sync=false "
    "max-buffers=1 drop=true enable-last-sample=false";

constexpr quint16 AndroidSrtPort = 9001;
constexpr qint64 MaximumDecodedFrameBytes = 64 * 1024 * 1024;

qint64 monotonicMilliseconds() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::steady_clock::now().time_since_epoch())
        .count();
}

QString gstErrorMessage(GstMessage* message) {
    GError* error = nullptr;
    gchar* debug = nullptr;
    gst_message_parse_error(message, &error, &debug);
    QString result = error
        ? QString::fromUtf8(error->message)
        : QStringLiteral("GStreamer reported an unspecified receiving error.");
    if (debug && *debug) {
        result += QStringLiteral(" (%1)").arg(QString::fromUtf8(debug));
    }
    if (error) {
        g_error_free(error);
    }
    g_free(debug);
    return result;
}

bool hasProperty(GObject* object, const char* propertyName) {
    return g_object_class_find_property(G_OBJECT_GET_CLASS(object), propertyName) != nullptr;
}
}

SrtProgramReceiver::SrtProgramReceiver(QObject* parent)
    : QObject(parent),
      m_advertiser(this) {
    connect(&m_advertiser, &DnsSdServiceAdvertiser::advertisementError,
            this, [this](const QString& message) {
                qCWarning(srtReceiverLog) << message;
            });
}

SrtProgramReceiver::~SrtProgramReceiver() {
    shutdown();
}

QString SrtProgramReceiver::moduleId() const {
    return QStringLiteral("srt-program-receiver");
}

bool SrtProgramReceiver::initialize(QString* errorMessage) {
    const char* requiredFactories[] = {
        "srtsrc", "h264parse", "decodebin", "videoconvert", "appsink"
    };
    for (const char* factoryName : requiredFactories) {
        GstElementFactory* factory = gst_element_factory_find(factoryName);
        if (!factory) {
            if (errorMessage) {
                *errorMessage = QStringLiteral(
                    "The required GStreamer element '%1' is missing.")
                                    .arg(QString::fromLatin1(factoryName));
            }
            return false;
        }
        gst_object_unref(factory);
    }

    const char* decoderFactories[] = {
        "avdec_h264", "openh264dec", "d3d11h264dec"
    };
    bool hasH264Decoder = false;
    for (const char* factoryName : decoderFactories) {
        GstElementFactory* factory = gst_element_factory_find(factoryName);
        if (factory) {
            gst_object_unref(factory);
            hasH264Decoder = true;
            break;
        }
    }
    if (!hasH264Decoder) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "No GStreamer H.264 decoder is installed. Install gst-libav, "
                "openh264, or a hardware H.264 decoder plugin.");
        }
        return false;
    }

    return true;
}

void SrtProgramReceiver::shutdown() noexcept {
    stopListening();
    if (m_worker.joinable()) {
        m_worker.join();
    }
}

bool SrtProgramReceiver::listen(const SrtListenConfiguration& configuration,
                                MessageHandler onMessage,
                                ErrorHandler onError) {
    QString validationError;
    if (!validateConfiguration(configuration, &validationError)) {
        postStatus(QStringLiteral("Error"), validationError);
        return false;
    }
    if (m_workerActive.load()) {
        postStatus(QStringLiteral("Error"),
                   QStringLiteral("The SRT receiver is already listening."));
        return false;
    }
    if (m_worker.joinable()) {
        m_worker.join();
    }

    m_onMessage = std::move(onMessage);
    m_onError = std::move(onError);
    m_stopRequested.store(false);
    m_connectedAnnounced.store(false);
    m_receivingVideo.store(false);
    m_receivedBytes.store(0);
    m_receivedFrames.store(0);
    m_lastFrameTimeMs.store(0);
    m_workerActive.store(true);
    postStatus(QStringLiteral("Connecting"));
    m_worker = std::thread(&SrtProgramReceiver::run, this, configuration);
    return true;
}

void SrtProgramReceiver::stopListening() noexcept {
    m_stopRequested.store(true);
    m_advertiser.stop();
    if (!m_workerActive.load()) {
        postStatus(QStringLiteral("Disconnected"));
    }
}

QString SrtProgramReceiver::status() const {
    return m_status;
}

QString SrtProgramReceiver::errorMessage() const {
    return m_errorMessage;
}

QString SrtProgramReceiver::resolution() const {
    return m_resolution;
}

double SrtProgramReceiver::frameRate() const {
    return m_frameRate;
}

double SrtProgramReceiver::bitrateKbps() const {
    return m_bitrateKbps;
}

quint64 SrtProgramReceiver::droppedFrames() const {
    return m_droppedFrames.load();
}

bool SrtProgramReceiver::receivingVideo() const {
    return m_receivingVideo.load();
}

bool SrtProgramReceiver::receivingAudio() const {
    return false;
}

bool SrtProgramReceiver::connectToAndroid(const QString& pairingCode) {
    SrtListenConfiguration configuration;
    configuration.port = AndroidSrtPort;
    configuration.passphrase = derivePassphrase(pairingCode);

    QString validationError;
    if (!validateConfiguration(configuration, &validationError)) {
        postStatus(QStringLiteral("Error"), validationError);
        return false;
    }

    QString discoveryError;
    if (!m_advertiser.start(configuration.port, &discoveryError)) {
        postStatus(QStringLiteral("Error"), discoveryError);
        return false;
    }
    if (!listen(configuration, {}, {})) {
        m_advertiser.stop();
        return false;
    }
    return true;
}

void SrtProgramReceiver::disconnectReceiver() {
    stopListening();
}

QString SrtProgramReceiver::derivePassphrase(const QString& pairingCode) {
    static const QRegularExpression codePattern(QStringLiteral("^[0-9]{6}$"));
    if (!codePattern.match(pairingCode).hasMatch()) {
        return {};
    }
    const QByteArray input =
        QByteArrayLiteral("SMSTUDIO-SRT-v1:") + pairingCode.toLatin1();
    return QString::fromLatin1(
        QCryptographicHash::hash(input, QCryptographicHash::Sha256).toHex());
}

bool SrtProgramReceiver::validateConfiguration(
    const SrtListenConfiguration& configuration, QString* errorMessage) const {
    QHostAddress bindAddress;
    if (!bindAddress.setAddress(configuration.bindAddress)
        || bindAddress.protocol() != QAbstractSocket::IPv4Protocol) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Enter a valid local IP address to bind.");
        }
        return false;
    }
    if (configuration.port == 0) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The listener port must be between 1 and 65535.");
        }
        return false;
    }
    if (configuration.keyLengthBytes != 16) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "Android desktop output requires a 16-byte AES-128 SRT key.");
        }
        return false;
    }
    static const QRegularExpression passphrasePattern(QStringLiteral("^[0-9a-f]{64}$"));
    if (!passphrasePattern.match(configuration.passphrase).hasMatch()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "Enter the six-digit Android pairing code; its SRT passphrase "
                "is derived automatically.");
        }
        return false;
    }
    if (configuration.latencyMs < 20 || configuration.latencyMs > 60000) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("SRT latency must be between 20 and 60000 ms.");
        }
        return false;
    }
    if (configuration.connectionTimeoutMs < 1000
        || configuration.connectionTimeoutMs > 120000) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "Connection timeout must be between 1000 and 120000 ms.");
        }
        return false;
    }
    if (configuration.streamId.size() > 512) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("SRT stream ID cannot exceed 512 characters.");
        }
        return false;
    }
    return true;
}

void SrtProgramReceiver::run(SrtListenConfiguration configuration) {
    int reconnectDelayMs = 500;
    while (!m_stopRequested.load()) {
        QString errorMessage;
        const bool endedByStop = runPipeline(configuration, &errorMessage);
        if (m_stopRequested.load() || endedByStop) {
            break;
        }

        if (errorMessage.isEmpty()) {
            errorMessage = QStringLiteral("The SRT stream ended.");
        }
        if (m_onError) {
            m_onError(errorMessage);
        }

        if (!configuration.autoReconnect) {
            postStatus(QStringLiteral("Error"), errorMessage);
            break;
        }

        postStatus(QStringLiteral("Reconnecting"), errorMessage);
        const auto reconnectUntil =
            std::chrono::steady_clock::now() + std::chrono::milliseconds(reconnectDelayMs);
        while (!m_stopRequested.load()
               && std::chrono::steady_clock::now() < reconnectUntil) {
            std::this_thread::sleep_for(std::chrono::milliseconds(50));
        }
        reconnectDelayMs = std::min(reconnectDelayMs * 2, 5000);
    }

    m_workerActive.store(false);
    if (m_stopRequested.load()) {
        postStatus(QStringLiteral("Disconnected"));
    }
}

bool SrtProgramReceiver::runPipeline(const SrtListenConfiguration& configuration,
                                     QString* errorMessage) {
    m_pipelineGeneration.fetch_add(1);
    m_receivedBytes.store(0);
    m_receivedFrames.store(0);
    m_lastFrameTimeMs.store(0);
    m_connectedAnnounced.store(false);

    GError* parseError = nullptr;
    GstElement* pipeline = gst_parse_launch(PipelineDescription, &parseError);
    if (!pipeline || parseError) {
        if (errorMessage) {
            *errorMessage = parseError
                ? QString::fromUtf8(parseError->message)
                : QStringLiteral("Could not create the GStreamer receiving pipeline.");
        }
        if (parseError) {
            g_error_free(parseError);
        }
        if (pipeline) {
            gst_object_unref(pipeline);
        }
        return false;
    }

    GstElement* source = gst_bin_get_by_name(GST_BIN(pipeline), "srtSource");
    GstElement* videoSink = gst_bin_get_by_name(GST_BIN(pipeline), "videoSink");
    if (!source || !videoSink) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "The GStreamer pipeline did not create its SRT source and video sink.");
        }
        if (source) {
            gst_object_unref(source);
        }
        if (videoSink) {
            gst_object_unref(videoSink);
        }
        gst_object_unref(pipeline);
        return false;
    }

    QUrl uri;
    uri.setScheme(QStringLiteral("srt"));
    uri.setHost(configuration.bindAddress);
    uri.setPort(configuration.port);
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("mode"), QStringLiteral("listener"));
    query.addQueryItem(QStringLiteral("passphrase"), configuration.passphrase);
    query.addQueryItem(QStringLiteral("pbkeylen"),
                       QString::number(configuration.keyLengthBytes));
    query.addQueryItem(QStringLiteral("latency"),
                       QString::number(configuration.latencyMs));
    if (!configuration.streamId.isEmpty()) {
        query.addQueryItem(QStringLiteral("streamid"), configuration.streamId);
    }
    uri.setQuery(query);
    const QByteArray uriText = uri.toEncoded(QUrl::FullyEncoded);
    if (!hasProperty(G_OBJECT(source), "uri")) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The GStreamer SRT source has no URI property.");
        }
        gst_object_unref(videoSink);
        gst_object_unref(source);
        gst_object_unref(pipeline);
        return false;
    }
    g_object_set(source, "uri", uriText.constData(), nullptr);
    if (hasProperty(G_OBJECT(source), "wait-for-connection")) {
        g_object_set(source, "wait-for-connection", TRUE, nullptr);
    }
    if (hasProperty(G_OBJECT(source), "auto-reconnect")) {
        g_object_set(source, "auto-reconnect", FALSE, nullptr);
    }

    GstAppSinkCallbacks callbacks{};
    callbacks.new_sample = [](GstAppSink* sink, gpointer userData) {
        return static_cast<SrtProgramReceiver*>(userData)->handleVideoSample(sink);
    };
    gst_app_sink_set_callbacks(GST_APP_SINK(videoSink), &callbacks, this, nullptr);

    GstPad* sourcePad = gst_element_get_static_pad(source, "src");
    if (!sourcePad) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not inspect the SRT source output.");
        }
        gst_object_unref(videoSink);
        gst_object_unref(source);
        gst_object_unref(pipeline);
        return false;
    }
    gst_pad_add_probe(
        sourcePad, GST_PAD_PROBE_TYPE_BUFFER,
        [](GstPad*, GstPadProbeInfo* info, gpointer userData) {
            return static_cast<SrtProgramReceiver*>(userData)->handleSourceBuffer(info);
        },
        this, nullptr);

    GstBus* bus = gst_element_get_bus(pipeline);
    const auto startedAt = std::chrono::steady_clock::now();
    auto lastStatsAt = startedAt;
    quint64 previousBytes = 0;
    quint64 previousFrames = 0;
    bool hasReceivedData = false;
    qint64 firstDataTimeMs = 0;
    bool connectionWaitTimedOut = false;
    bool failed = false;

    const GstStateChangeReturn stateResult =
        gst_element_set_state(pipeline, GST_STATE_PLAYING);
    if (stateResult == GST_STATE_CHANGE_FAILURE) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not start the GStreamer SRT pipeline.");
        }
        failed = true;
    }

    while (!m_stopRequested.load() && !failed) {
        GstMessage* message = gst_bus_timed_pop_filtered(
            bus, 100 * GST_MSECOND,
            static_cast<GstMessageType>(GST_MESSAGE_ERROR
                                        | GST_MESSAGE_EOS
                                        | GST_MESSAGE_STATE_CHANGED));
        if (message) {
            if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_ERROR) {
                if (errorMessage) {
                    *errorMessage = gstErrorMessage(message);
                }
                failed = true;
            } else if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_EOS) {
                if (errorMessage) {
                    *errorMessage = QStringLiteral("The SRT video stream ended.");
                }
                failed = true;
            } else if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_STATE_CHANGED
                       && GST_MESSAGE_SRC(message) == GST_OBJECT(pipeline)) {
                GstState oldState = GST_STATE_NULL;
                GstState newState = GST_STATE_NULL;
                GstState pendingState = GST_STATE_VOID_PENDING;
                gst_message_parse_state_changed(message, &oldState, &newState, &pendingState);
                Q_UNUSED(oldState);
                Q_UNUSED(pendingState);
                if (newState == GST_STATE_PLAYING) {
                    postStatus(QStringLiteral("Connected"));
                }
            }
            gst_message_unref(message);
        }

        const quint64 receivedBytes = m_receivedBytes.load();
        if (receivedBytes > 0 && !hasReceivedData) {
            hasReceivedData = true;
            firstDataTimeMs = monotonicMilliseconds();
            if (!m_connectedAnnounced.exchange(true)) {
                postStatus(QStringLiteral("Connected"));
            }
        }

        const auto now = std::chrono::steady_clock::now();
        const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
            now - startedAt);
        if (!hasReceivedData && !connectionWaitTimedOut
            && elapsed.count() >= configuration.connectionTimeoutMs) {
            postStatus(QStringLiteral("Waiting for Android SRT Caller"));
            connectionWaitTimedOut = true;
        }

        const qint64 lastFrameTime = m_lastFrameTimeMs.load();
        if (hasReceivedData && m_receivedFrames.load() == 0
            && monotonicMilliseconds() - firstDataTimeMs
                >= configuration.connectionTimeoutMs) {
            if (errorMessage) {
                *errorMessage = QStringLiteral(
                    "SRT data arrived, but no decodable H.264 video frames were produced.");
            }
            failed = true;
        } else if (hasReceivedData && lastFrameTime > 0
            && monotonicMilliseconds() - lastFrameTime
                >= configuration.connectionTimeoutMs) {
            if (errorMessage) {
                *errorMessage = QStringLiteral(
                    "The SRT connection stopped delivering decodable H.264 video.");
            }
            failed = true;
        }

        const auto statsElapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
            now - lastStatsAt);
        if (statsElapsed.count() >= 1000) {
            const quint64 frames = m_receivedFrames.load();
            const double seconds = statsElapsed.count() / 1000.0;
            postBitrate((receivedBytes - previousBytes) * 8.0 / seconds / 1000.0);
            const double measuredFrameRate = (frames - previousFrames) / seconds;
            QMetaObject::invokeMethod(
                this,
                [this, measuredFrameRate] {
                    if (qAbs(m_frameRate - measuredFrameRate) > 0.1) {
                        m_frameRate = measuredFrameRate;
                        emit videoInfoChanged();
                    }
                },
                Qt::QueuedConnection);
            previousBytes = receivedBytes;
            previousFrames = frames;
            lastStatsAt = now;
        }
    }

    gst_element_set_state(pipeline, GST_STATE_NULL);
    m_pipelineGeneration.fetch_add(1);
    gst_object_unref(bus);
    gst_object_unref(sourcePad);
    gst_object_unref(videoSink);
    gst_object_unref(source);
    gst_object_unref(pipeline);
    return !failed && m_stopRequested.load();
}

GstFlowReturn SrtProgramReceiver::handleVideoSample(GstAppSink* sink) {
    const quint64 pipelineGeneration = m_pipelineGeneration.load();
    GstSample* sample = gst_app_sink_pull_sample(sink);
    if (!sample) {
        return GST_FLOW_EOS;
    }

    GstCaps* caps = gst_sample_get_caps(sample);
    GstBuffer* buffer = gst_sample_get_buffer(sample);
    GstVideoInfo info;
    if (!caps || !buffer || !gst_video_info_from_caps(&info, caps)
        || GST_VIDEO_INFO_FORMAT(&info) != GST_VIDEO_FORMAT_BGRA) {
        gst_sample_unref(sample);
        return GST_FLOW_NOT_NEGOTIATED;
    }

    GstVideoFrame videoFrame;
    if (!gst_video_frame_map(&videoFrame, &info, buffer, GST_MAP_READ)) {
        gst_sample_unref(sample);
        return GST_FLOW_ERROR;
    }

    const int width = GST_VIDEO_INFO_WIDTH(&info);
    const int height = GST_VIDEO_INFO_HEIGHT(&info);
    const int sourceStride = GST_VIDEO_FRAME_PLANE_STRIDE(&videoFrame, 0);
    if (width <= 0 || height <= 0 || width > 16384 || height > 16384) {
        gst_video_frame_unmap(&videoFrame);
        gst_sample_unref(sample);
        return GST_FLOW_NOT_NEGOTIATED;
    }

    const qint64 rowBytes = static_cast<qint64>(width) * 4;
    const qint64 frameBytes = rowBytes * height;
    const qint64 sourceBytes = static_cast<qint64>(sourceStride) * height;
    if (sourceStride <= 0 || sourceStride < rowBytes || frameBytes <= 0
        || frameBytes > MaximumDecodedFrameBytes
        || sourceBytes > MaximumDecodedFrameBytes) {
        gst_video_frame_unmap(&videoFrame);
        gst_sample_unref(sample);
        return GST_FLOW_NOT_NEGOTIATED;
    }

    QImage image(width, height, QImage::Format_ARGB32);
    if (image.isNull()) {
        gst_video_frame_unmap(&videoFrame);
        gst_sample_unref(sample);
        return GST_FLOW_ERROR;
    }
    const auto* sourceData =
        static_cast<const uchar*>(GST_VIDEO_FRAME_PLANE_DATA(&videoFrame, 0));
    if (!sourceData) {
        gst_video_frame_unmap(&videoFrame);
        gst_sample_unref(sample);
        return GST_FLOW_ERROR;
    }
    for (int row = 0; row < height; ++row) {
        std::memcpy(image.scanLine(row),
                    sourceData + static_cast<qsizetype>(row) * sourceStride,
                    static_cast<size_t>(rowBytes));
    }
    gst_video_frame_unmap(&videoFrame);

    m_receivedFrames.fetch_add(1);
    m_lastFrameTimeMs.store(monotonicMilliseconds());
    const double capsFrameRate = GST_VIDEO_INFO_FPS_D(&info) > 0
        ? static_cast<double>(GST_VIDEO_INFO_FPS_N(&info))
            / GST_VIDEO_INFO_FPS_D(&info)
        : 0.0;
    postVideoFrame(std::move(image), width, height, capsFrameRate,
                   pipelineGeneration);
    gst_sample_unref(sample);
    return GST_FLOW_OK;
}

GstPadProbeReturn SrtProgramReceiver::handleSourceBuffer(GstPadProbeInfo* info) {
    GstBuffer* buffer = GST_PAD_PROBE_INFO_BUFFER(info);
    if (!buffer) {
        return GST_PAD_PROBE_OK;
    }
    GstMapInfo map;
    if (!gst_buffer_map(buffer, &map, GST_MAP_READ)) {
        return GST_PAD_PROBE_OK;
    }

    m_receivedBytes.fetch_add(map.size);
    if (map.size > 0) {
        if (!m_connectedAnnounced.exchange(true)) {
            postStatus(QStringLiteral("Connected"));
        }
        if (m_onMessage) {
            m_onMessage(QByteArray(reinterpret_cast<const char*>(map.data),
                                   static_cast<qsizetype>(map.size)));
        }
    }
    gst_buffer_unmap(buffer, &map);
    return GST_PAD_PROBE_OK;
}

void SrtProgramReceiver::postStatus(const QString& status,
                                    const QString& errorMessage) {
    QMetaObject::invokeMethod(
        this,
        [this, status, errorMessage] {
            if (m_status != status) {
                m_status = status;
                emit statusChanged();
            }
            if (m_errorMessage != errorMessage) {
                m_errorMessage = errorMessage;
                emit errorMessageChanged();
                if (!errorMessage.isEmpty()) {
                    emit errorRaised(errorMessage);
                }
            }
            if (status != QStringLiteral("Receiving video")) {
                if (m_receivingVideo.exchange(false)) {
                    emit receivingVideoChanged();
                }
                if (m_resolution != QStringLiteral("No video")
                    || m_frameRate != 0.0 || m_bitrateKbps != 0.0) {
                    m_resolution = QStringLiteral("No video");
                    m_frameRate = 0.0;
                    m_bitrateKbps = 0.0;
                    emit videoInfoChanged();
                }
            }
        },
        Qt::QueuedConnection);
}

void SrtProgramReceiver::postVideoFrame(QImage frame, int width, int height,
                                        double capsFrameRate,
                                        quint64 pipelineGeneration) {
    {
        QMutexLocker lock(&m_pendingFrameMutex);
        if (!m_pendingFrame.isNull()) {
            m_droppedFrames.fetch_add(1);
        }
        m_pendingFrame = std::move(frame);
        m_pendingFrameWidth = width;
        m_pendingFrameHeight = height;
        m_pendingFrameRate = capsFrameRate;
        m_pendingFrameGeneration = pipelineGeneration;
    }
    scheduleFrameDelivery();
}

void SrtProgramReceiver::scheduleFrameDelivery() {
    if (m_frameDeliveryScheduled.exchange(true)) {
        return;
    }
    if (!QMetaObject::invokeMethod(
            this, [this] { deliverPendingFrame(); }, Qt::QueuedConnection)) {
        m_frameDeliveryScheduled.store(false);
        qCWarning(srtReceiverLog) << "Could not queue a decoded video frame for presentation.";
    }
}

void SrtProgramReceiver::deliverPendingFrame() {
    QImage frame;
    int width = 0;
    int height = 0;
    double capsFrameRate = 0.0;
    quint64 pipelineGeneration = 0;
    {
        QMutexLocker lock(&m_pendingFrameMutex);
        frame = std::move(m_pendingFrame);
        m_pendingFrame = {};
        width = m_pendingFrameWidth;
        height = m_pendingFrameHeight;
        capsFrameRate = m_pendingFrameRate;
        pipelineGeneration = m_pendingFrameGeneration;
    }

    if (!frame.isNull() && pipelineGeneration == m_pipelineGeneration.load()) {
        const QString resolution = QStringLiteral("%1 × %2").arg(width).arg(height);
        bool videoInfoChangedValue = false;
        if (m_resolution != resolution) {
            m_resolution = resolution;
            videoInfoChangedValue = true;
        }
        if (m_frameRate == 0.0 && capsFrameRate > 0.0) {
            m_frameRate = capsFrameRate;
            videoInfoChangedValue = true;
        }
        if (!m_receivingVideo.exchange(true)) {
            emit receivingVideoChanged();
        }
        if (m_status != QStringLiteral("Receiving video")) {
            m_status = QStringLiteral("Receiving video");
            emit statusChanged();
        }
        if (m_reportedDroppedFrames != m_droppedFrames.load()) {
            m_reportedDroppedFrames = m_droppedFrames.load();
            videoInfoChangedValue = true;
        }
        if (videoInfoChangedValue) {
            emit videoInfoChanged();
        }
        emit frameReady(frame);
    }

    m_frameDeliveryScheduled.store(false);
    bool hasPendingFrame = false;
    {
        QMutexLocker lock(&m_pendingFrameMutex);
        hasPendingFrame = !m_pendingFrame.isNull();
    }
    if (hasPendingFrame) {
        scheduleFrameDelivery();
    }
}

void SrtProgramReceiver::postBitrate(double bitrateKbps) {
    QMetaObject::invokeMethod(
        this,
        [this, bitrateKbps] {
            if (qAbs(m_bitrateKbps - bitrateKbps) > 1.0) {
                m_bitrateKbps = bitrateKbps;
                emit videoInfoChanged();
            }
        },
        Qt::QueuedConnection);
}
