#pragma once

#include <QImage>
#include <QObject>
#include <QThreadPool>
#include <QString>
#include <QTimer>
#include <QVariantMap>

#include <gst/app/gstappsink.h>
#include <gst/gst.h>

class MediaLibrary;
class ProgramComposition;

class BackgroundPlaybackEngine final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QImage previewFrame READ previewFrame NOTIFY previewFrameChanged)
    Q_PROPERTY(bool hasPreviewFrame READ hasPreviewFrame NOTIFY previewFrameChanged)
    Q_PROPERTY(QString previewMediaId READ previewMediaId NOTIFY previewChanged)
    Q_PROPERTY(QString previewName READ previewName NOTIFY previewChanged)
    Q_PROPERTY(QString previewMediaType READ previewMediaType NOTIFY previewChanged)
    Q_PROPERTY(QString previewState READ previewState NOTIFY previewChanged)
    Q_PROPERTY(double previewPositionMs READ previewPositionMs NOTIFY previewChanged)
    Q_PROPERTY(double previewDurationMs READ previewDurationMs NOTIFY previewChanged)
    Q_PROPERTY(bool previewCanSeek READ previewCanSeek NOTIFY previewChanged)
    Q_PROPERTY(bool previewLoop READ previewLoop WRITE setPreviewLoop NOTIFY previewChanged)
    Q_PROPERTY(double previewVolume READ previewVolume WRITE setPreviewVolume NOTIFY previewChanged)
    Q_PROPERTY(bool previewMuted READ previewMuted WRITE setPreviewMuted NOTIFY previewChanged)
    Q_PROPERTY(QString programMediaId READ programMediaId NOTIFY programChanged)
    Q_PROPERTY(QString programName READ programName NOTIFY programChanged)
    Q_PROPERTY(QString programMediaType READ programMediaType NOTIFY programChanged)
    Q_PROPERTY(QString programState READ programState NOTIFY programChanged)
    Q_PROPERTY(double programPositionMs READ programPositionMs NOTIFY programChanged)
    Q_PROPERTY(double programDurationMs READ programDurationMs NOTIFY programChanged)
    Q_PROPERTY(bool programCanSeek READ programCanSeek NOTIFY programChanged)
    Q_PROPERTY(bool programLoop READ programLoop WRITE setProgramLoop NOTIFY programChanged)
    Q_PROPERTY(double programVolume READ programVolume WRITE setProgramVolume NOTIFY programChanged)
    Q_PROPERTY(bool programMuted READ programMuted WRITE setProgramMuted NOTIFY programChanged)
    Q_PROPERTY(bool autoAdvance READ autoAdvance WRITE setAutoAdvance NOTIFY autoAdvanceChanged)
    Q_PROPERTY(int autoAdvanceSeconds READ autoAdvanceSeconds WRITE setAutoAdvanceSeconds NOTIFY autoAdvanceChanged)
    Q_PROPERTY(QString autoAdvancePlaylist READ autoAdvancePlaylist WRITE setAutoAdvancePlaylist NOTIFY autoAdvanceChanged)
    Q_PROPERTY(int transitionDurationMs READ transitionDurationMs WRITE setTransitionDurationMs NOTIFY transitionDurationChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)

public:
    explicit BackgroundPlaybackEngine(MediaLibrary* library,
                                      ProgramComposition* composition,
                                      QObject* parent = nullptr);
    ~BackgroundPlaybackEngine() override;

    bool initialize(QString* errorMessage);
    void shutdown() noexcept;

    [[nodiscard]] QImage previewFrame() const;
    [[nodiscard]] bool hasPreviewFrame() const;
    [[nodiscard]] QString previewMediaId() const;
    [[nodiscard]] QString previewName() const;
    [[nodiscard]] QString previewMediaType() const;
    [[nodiscard]] QString previewState() const;
    [[nodiscard]] double previewPositionMs() const;
    [[nodiscard]] double previewDurationMs() const;
    [[nodiscard]] bool previewCanSeek() const;
    [[nodiscard]] bool previewLoop() const;
    [[nodiscard]] double previewVolume() const;
    [[nodiscard]] bool previewMuted() const;
    // Returns the media-library identifier currently loaded in Program.
    [[nodiscard]] QString programMediaId() const;
    [[nodiscard]] QString programName() const;
    [[nodiscard]] QString programMediaType() const;
    [[nodiscard]] QString programState() const;
    [[nodiscard]] double programPositionMs() const;
    [[nodiscard]] double programDurationMs() const;
    [[nodiscard]] bool programCanSeek() const;
    [[nodiscard]] bool programLoop() const;
    [[nodiscard]] double programVolume() const;
    [[nodiscard]] bool programMuted() const;
    [[nodiscard]] bool autoAdvance() const;
    [[nodiscard]] int autoAdvanceSeconds() const;
    [[nodiscard]] QString autoAdvancePlaylist() const;
    [[nodiscard]] int transitionDurationMs() const;
    [[nodiscard]] QString errorMessage() const;

    Q_INVOKABLE bool loadPreview(const QString& mediaId);
    Q_INVOKABLE void clearPreview();
    Q_INVOKABLE bool takePreviewToProgram();
    Q_INVOKABLE bool loadProgram(const QString& mediaId);
    Q_INVOKABLE void clearProgram();
    Q_INVOKABLE void playPreview();
    Q_INVOKABLE void pausePreview();
    Q_INVOKABLE void stopPreview();
    Q_INVOKABLE void seekPreview(double positionMs);
    Q_INVOKABLE void playProgram();
    Q_INVOKABLE void pauseProgram();
    Q_INVOKABLE void stopProgram();
    Q_INVOKABLE void seekProgram(double positionMs);

    void setPreviewLoop(bool enabled);
    void setPreviewVolume(double volume);
    void setPreviewMuted(bool muted);
    void setProgramLoop(bool enabled);
    void setProgramVolume(double volume);
    void setProgramMuted(bool muted);
    void setAutoAdvance(bool enabled);
    void setAutoAdvanceSeconds(int seconds);
    void setAutoAdvancePlaylist(const QString& playlist);
    void setTransitionDurationMs(int durationMs);

signals:
    void previewChanged();
    void previewFrameChanged();
    void programChanged();
    void autoAdvanceChanged();
    void transitionDurationChanged();
    void errorMessageChanged();
    void errorOccurred(const QString& message);

private:
    struct PlayerSlot {
        GstElement* player = nullptr;
        QString mediaId;
        QString name;
        QString mediaType;
        QString state = QStringLiteral("Empty");
        QImage frame;
        double positionMs = 0.0;
        double durationMs = 0.0;
        double volume = 0.0;
        bool muted = true;
        bool loop = false;
        bool pendingTransition = false;
        quint64 loadGeneration = 0;
    };

    static GstFlowReturn consumeSample(GstAppSink* sink, gpointer userData);
    static GstFlowReturn consumePreroll(GstAppSink* sink, gpointer userData);
    static GstFlowReturn consume(GstAppSink* sink, gpointer userData,
                                 bool preroll);
    [[nodiscard]] bool load(PlayerSlot& slot, bool program,
                            const QString& mediaId);
    [[nodiscard]] bool startVideo(PlayerSlot& slot, bool program,
                                  const QString& filePath);
    void releasePlayer(PlayerSlot& slot);
    void updateFrame(bool program, quint64 generation, const QImage& frame);
    void updatePlaybackState();
    void updateSlotFromBus(PlayerSlot& slot, bool program);
    void setErrorMessage(const QString& message);
    void advanceProgramPlaylist();
    void setSlotLoop(PlayerSlot& slot, bool program, bool enabled);
    void setSlotVolume(PlayerSlot& slot, bool program, double volume);
    void setSlotMuted(PlayerSlot& slot, bool program, bool muted);
    void seek(PlayerSlot& slot, bool program, double positionMs);

    MediaLibrary* m_library = nullptr;
    QThreadPool m_imagePool;
    ProgramComposition* m_composition = nullptr;
    PlayerSlot m_preview;
    PlayerSlot m_program;
    QTimer m_updateTimer;
    QTimer m_autoAdvanceTimer;
    QString m_errorMessage;
    QString m_autoAdvancePlaylist;
    int m_autoAdvanceSeconds = 60;
    int m_transitionDurationMs = 500;
    bool m_autoAdvance = false;
    bool m_initialized = false;
    bool m_acceptImageLoads = true;
    bool m_acceptVideoSamples = true;
};
