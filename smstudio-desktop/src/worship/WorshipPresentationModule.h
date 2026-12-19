#pragma once

#include <QObject>
#include <QElapsedTimer>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QStringList>

struct sqlite3;
struct sqlite3_stmt;
class GraphicsEngine;
class ProgramComposition;

class WorshipPresentationModule final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList announcements READ announcements NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList announcementTemplates READ announcementTemplates
               NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList songs READ songs NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList playlists READ playlists NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList eventTemplates READ eventTemplates CONSTANT)
    Q_PROPERTY(QString activeEventTemplate READ activeEventTemplate
               NOTIFY activeEventTemplateChanged)
    Q_PROPERTY(QString selectedSongId READ selectedSongId NOTIFY lyricsChanged)
    Q_PROPERTY(QString selectedSongTitle READ selectedSongTitle NOTIFY lyricsChanged)
    Q_PROPERTY(QString lyricSlideText READ lyricSlideText NOTIFY lyricsChanged)
    Q_PROPERTY(QString lyricSlideLabel READ lyricSlideLabel NOTIFY lyricsChanged)
    Q_PROPERTY(int lyricSlideIndex READ lyricSlideIndex NOTIFY lyricsChanged)
    Q_PROPERTY(int lyricSlideCount READ lyricSlideCount NOTIFY lyricsChanged)
    Q_PROPERTY(bool tickerPaused READ tickerPaused NOTIFY tickerChanged)
    Q_PROPERTY(QVariantMap lastTickerDraft READ lastTickerDraft
               NOTIFY tickerDraftChanged)
    Q_PROPERTY(QVariantList tickerPresets READ tickerPresets
               NOTIFY tickerPresetsChanged)
    Q_PROPERTY(bool timerRunning READ timerRunning NOTIFY timerChanged)
    Q_PROPERTY(bool timerPaused READ timerPaused NOTIFY timerChanged)
    Q_PROPERTY(QString timerDisplay READ timerDisplay NOTIFY timerChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)

public:
    WorshipPresentationModule(QString databasePath,
                              ProgramComposition* composition,
                              GraphicsEngine* graphics,
                              QObject* parent = nullptr);
    ~WorshipPresentationModule() override;

    [[nodiscard]] QVariantList announcements() const;
    [[nodiscard]] QVariantList announcementTemplates() const;
    [[nodiscard]] QVariantList songs() const;
    [[nodiscard]] QVariantList playlists() const;
    [[nodiscard]] QVariantList eventTemplates() const;
    [[nodiscard]] QString activeEventTemplate() const;
    [[nodiscard]] QString selectedSongId() const;
    [[nodiscard]] QString selectedSongTitle() const;
    [[nodiscard]] QString lyricSlideText() const;
    [[nodiscard]] QString lyricSlideLabel() const;
    [[nodiscard]] int lyricSlideIndex() const;
    [[nodiscard]] int lyricSlideCount() const;
    [[nodiscard]] bool tickerPaused() const;
    [[nodiscard]] QVariantMap lastTickerDraft() const;
    [[nodiscard]] QVariantList tickerPresets() const;
    [[nodiscard]] bool timerRunning() const;
    [[nodiscard]] bool timerPaused() const;
    [[nodiscard]] QString timerDisplay() const;
    [[nodiscard]] QString statusMessage() const;

    bool initialize(QString* errorMessage);
    void shutdown() noexcept;

    Q_INVOKABLE QString saveAnnouncement(const QString& id,
                                         const QString& title,
                                         const QString& body,
                                         const QVariantMap& style);
    Q_INVOKABLE bool removeAnnouncement(const QString& id);
    Q_INVOKABLE bool setAnnouncementSchedule(const QString& id,
                                              const QString& isoDateTime);
    Q_INVOKABLE bool showAnnouncement(const QString& id);
    Q_INVOKABLE QString saveSong(const QString& id, const QString& title,
                                 const QString& lyrics,
                                 const QVariantMap& style);
    Q_INVOKABLE bool saveSongStyle(const QString& id,
                                   const QVariantMap& style);
    Q_INVOKABLE bool removeSong(const QString& id);
    Q_INVOKABLE bool selectSong(const QString& id);
    Q_INVOKABLE QString importLyrics(const QString& fileUrl);
    Q_INVOKABLE bool exportSong(const QString& id, const QString& fileUrl);
    Q_INVOKABLE bool takeSong();
    Q_INVOKABLE bool moveLyricSlide(int direction);
    Q_INVOKABLE bool createPlaylist(const QString& name, const QString& kind);
    Q_INVOKABLE bool removePlaylist(const QString& id);
    Q_INVOKABLE bool addToPlaylist(const QString& playlistId,
                                   const QString& itemId);
    Q_INVOKABLE QVariantList playlistItems(const QString& playlistId) const;
    Q_INVOKABLE bool saveAnnouncementTemplate(const QString& name,
                                               const QString& title,
                                               const QString& body,
                                               const QVariantMap& style);
    Q_INVOKABLE QVariantMap announcementTemplate(const QString& name) const;
    Q_INVOKABLE bool playPlaylist(const QString& playlistId,
                                  int itemDurationSeconds = 12);
    Q_INVOKABLE void stopPlaylist();
    Q_INVOKABLE bool applyEventTemplate(const QString& name);
    Q_INVOKABLE QVariantMap activeTemplateStyle() const;
    Q_INVOKABLE bool startTicker(const QVariantMap& options);
    Q_INVOKABLE bool saveTickerDraft(const QVariantMap& options);
    Q_INVOKABLE QString saveTickerPreset(const QString& id,
                                         const QString& name,
                                         const QVariantMap& options);
    Q_INVOKABLE bool removeTickerPreset(const QString& id);
    Q_INVOKABLE void pauseTicker(bool paused);
    Q_INVOKABLE void stopTicker();
    Q_INVOKABLE bool startTimer(const QString& mode, int durationSeconds,
                                const QVariantMap& style);
    Q_INVOKABLE void pauseTimer();
    Q_INVOKABLE void resumeTimer();
    Q_INVOKABLE void stopTimer();
    Q_INVOKABLE bool quickAction(const QString& action);
    // Displays a configured full-screen emergency announcement and preserves the prior Program for RESTORE.
    Q_INVOKABLE bool showEmergencyAnnouncement(const QString& title,
                                               const QString& body);
    // Preserves the current Program and blacks it out while an emergency background loads.
    bool beginEmergencyOverride();

signals:
    void libraryChanged();
    void activeEventTemplateChanged();
    void lyricsChanged();
    void tickerChanged();
    void tickerDraftChanged();
    void tickerPresetsChanged();
    void timerChanged();
    void statusMessageChanged();
    void errorOccurred(const QString& message);

private:
    [[nodiscard]] QVariantList queryRows(const char* sql) const;
    [[nodiscard]] QVariantMap announcementById(const QString& id) const;
    [[nodiscard]] QVariantMap songById(const QString& id) const;
    [[nodiscard]] QVariantMap playlistById(const QString& id) const;
    [[nodiscard]] QVariantMap rowMap(sqlite3_stmt* statement) const;
    [[nodiscard]] QVariantList parseSlides(const QString& lyrics) const;
    [[nodiscard]] QVariantMap templateByName(const QString& name) const;
    [[nodiscard]] QString makeTimerText(qint64 seconds) const;
    bool seedDefaultSongs(QString* errorMessage);
    bool execute(const char* sql, QString* errorMessage = nullptr) const;
    void setStatusMessage(const QString& message);
    void setError(const QString& message);
    void displayCurrentSongSlide();
    void advancePlaylist();
    void finishPlaylist();
    void checkScheduledAnnouncements();
    void displayNextScheduledAnnouncement();
    void updateTimerDisplay();
    void showCard(const QString& kind, const QString& title,
                  const QString& body, const QVariantMap& style);
    void capturePreviousProgram();
    void restoreProgramState();

    QString m_databasePath;
    sqlite3* m_database = nullptr;
    ProgramComposition* m_composition = nullptr;
    GraphicsEngine* m_graphics = nullptr;
    QString m_activeEventTemplate = QStringLiteral("Sunday services");
    QString m_selectedSongId;
    QString m_selectedSongTitle;
    QVariantList m_selectedSlides;
    int m_lyricSlideIndex = 0;
    QString m_activeAnnouncementId;
    QString m_activePlaylistId;
    QString m_activePlaylistKind;
    QStringList m_activePlaylistItems;
    int m_playlistItemIndex = 0;
    int m_playlistDurationMs = 12000;
    QStringList m_scheduledQueue;
    QVariantMap m_activeTicker;
    QVariantMap m_lastTickerDraft;
    QVariantMap m_timerStyle;
    QVariantMap m_timerOverlay;
    QVariantMap m_previousCard;
    QVariantMap m_previousTicker;
    QVariantMap m_previousTimer;
    QVariantMap m_previousScripture;
    QString m_previousCompositionMode;
    QString m_timerMode;
    QString m_statusMessage;
    qint64 m_timerDurationSeconds = 0;
    qint64 m_elapsedBeforeStartMs = 0;
    qint64 m_lastDisplayedTimerSecond = -1;
    bool m_timerActive = false;
    bool m_timerIsPaused = false;
    bool m_songOnProgram = false;
    bool m_hasPreviousProgram = false;
    bool m_initialized = false;
    QElapsedTimer m_elapsedTimer;
    QTimer m_playlistTimer;
    QTimer m_scheduleTimer;
    QTimer m_scheduledDisplayTimer;
    QTimer m_clockTimer;
    QTimer m_tickerEntryTimer;
    QTimer m_tickerExitTimer;
};
