#pragma once

#include "ISrtReceiver.h"
#include "networking/DnsSdServiceAdvertiser.h"

#include <QImage>
#include <QMutex>
#include <QObject>
#include <QString>

#include <atomic>
#include <chrono>
#include <thread>

#include <gst/gst.h>

typedef struct _GstAppSink GstAppSink;
typedef struct _GstPadProbeInfo GstPadProbeInfo;

class SrtProgramReceiver final : public QObject, public ISrtReceiver {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)
    Q_PROPERTY(QString resolution READ resolution NOTIFY videoInfoChanged)
    Q_PROPERTY(double frameRate READ frameRate NOTIFY videoInfoChanged)
    Q_PROPERTY(double bitrateKbps READ bitrateKbps NOTIFY videoInfoChanged)
    Q_PROPERTY(quint64 droppedFrames READ droppedFrames NOTIFY videoInfoChanged)
    Q_PROPERTY(bool receivingVideo READ receivingVideo NOTIFY receivingVideoChanged)
    Q_PROPERTY(bool receivingAudio READ receivingAudio CONSTANT)

public:
    explicit SrtProgramReceiver(QObject* parent = nullptr);
    ~SrtProgramReceiver() override;

    [[nodiscard]] QString moduleId() const override;
    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;

    bool listen(const SrtListenConfiguration& configuration,
                MessageHandler onMessage,
                ErrorHandler onError) override;
    void stopListening() noexcept override;

    [[nodiscard]] QString status() const;
    [[nodiscard]] QString errorMessage() const;
    [[nodiscard]] QString resolution() const;
    [[nodiscard]] double frameRate() const;
    [[nodiscard]] double bitrateKbps() const;
    [[nodiscard]] quint64 droppedFrames() const;
    [[nodiscard]] bool receivingVideo() const;
    [[nodiscard]] bool receivingAudio() const;

    Q_INVOKABLE bool connectToAndroid(const QString& pairingCode);
    Q_INVOKABLE void disconnectReceiver();

    static QString derivePassphrase(const QString& pairingCode);

signals:
    void statusChanged();
    void errorMessageChanged();
    void videoInfoChanged();
    void receivingVideoChanged();
    void frameReady(const QImage& frame);
    void errorRaised(const QString& message);

private:
    bool validateConfiguration(const SrtListenConfiguration& configuration,
                               QString* errorMessage) const;
    void run(SrtListenConfiguration configuration);
    bool runPipeline(const SrtListenConfiguration& configuration,
                     QString* errorMessage);
    GstFlowReturn handleVideoSample(GstAppSink* sink);
    GstPadProbeReturn handleSourceBuffer(GstPadProbeInfo* info);
    void postStatus(const QString& status, const QString& errorMessage = {});
    void postVideoFrame(QImage frame, int width, int height, double capsFrameRate,
                        quint64 pipelineGeneration);
    void scheduleFrameDelivery();
    void deliverPendingFrame();
    void postBitrate(double bitrateKbps);

    DnsSdServiceAdvertiser m_advertiser;
    std::thread m_worker;
    std::atomic_bool m_stopRequested = false;
    std::atomic_bool m_workerActive = false;
    std::atomic_bool m_connectedAnnounced = false;
    std::atomic_bool m_receivingVideo = false;
    std::atomic<quint64> m_receivedBytes = 0;
    std::atomic<quint64> m_receivedFrames = 0;
    std::atomic<quint64> m_droppedFrames = 0;
    std::atomic<quint64> m_pipelineGeneration = 0;
    std::atomic<qint64> m_lastFrameTimeMs = 0;
    QMutex m_pendingFrameMutex;
    QImage m_pendingFrame;
    int m_pendingFrameWidth = 0;
    int m_pendingFrameHeight = 0;
    double m_pendingFrameRate = 0.0;
    quint64 m_pendingFrameGeneration = 0;
    std::atomic_bool m_frameDeliveryScheduled = false;
    quint64 m_reportedDroppedFrames = 0;
    MessageHandler m_onMessage;
    ErrorHandler m_onError;
    QString m_status = QStringLiteral("Disconnected");
    QString m_errorMessage;
    QString m_resolution = QStringLiteral("No video");
    double m_frameRate = 0.0;
    double m_bitrateKbps = 0.0;
};
