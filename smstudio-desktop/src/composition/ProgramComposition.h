#pragma once

#include <QImage>
#include <QObject>
#include <QString>
#include <QVariantMap>

class ProgramComposition final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString compositionId READ compositionId CONSTANT)
    Q_PROPERTY(QSize sourceSize READ sourceSize NOTIFY frameChanged)
    Q_PROPERTY(QImage frame READ frame NOTIFY frameChanged)
    Q_PROPERTY(bool hasFrame READ hasFrame NOTIFY frameChanged)
    Q_PROPERTY(QImage backgroundFrame READ backgroundFrame NOTIFY backgroundFrameChanged)
    Q_PROPERTY(QImage previousBackgroundFrame READ previousBackgroundFrame NOTIFY backgroundTransitionStarted)
    Q_PROPERTY(bool hasPreviousBackground READ hasPreviousBackground NOTIFY backgroundTransitionStarted)
    Q_PROPERTY(bool hasBackground READ hasBackground NOTIFY backgroundFrameChanged)
    Q_PROPERTY(QString backgroundMediaId READ backgroundMediaId NOTIFY backgroundMediaChanged)
    Q_PROPERTY(QString backgroundMediaType READ backgroundMediaType NOTIFY backgroundMediaChanged)
    Q_PROPERTY(int backgroundTransitionDurationMs READ backgroundTransitionDurationMs NOTIFY backgroundTransitionStarted)
    Q_PROPERTY(quint64 backgroundTransitionGeneration READ backgroundTransitionGeneration NOTIFY backgroundTransitionStarted)
    Q_PROPERTY(bool hasScripture READ hasScripture NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureText READ scriptureText NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureReference READ scriptureReference NOTIFY scriptureChanged)
    Q_PROPERTY(bool scriptureShowReference READ scriptureShowReference NOTIFY scriptureChanged)
    Q_PROPERTY(bool scriptureOverlay READ scriptureOverlay NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureFontFamily READ scriptureFontFamily NOTIFY scriptureChanged)
    Q_PROPERTY(int scriptureFontSize READ scriptureFontSize NOTIFY scriptureChanged)
    Q_PROPERTY(int scriptureFontWeight READ scriptureFontWeight NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureTextColor READ scriptureTextColor NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureReferenceColor READ scriptureReferenceColor NOTIFY scriptureChanged)
    Q_PROPERTY(int scriptureReferenceFontSize READ scriptureReferenceFontSize NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureAlignment READ scriptureAlignment NOTIFY scriptureChanged)
    Q_PROPERTY(double scriptureLineSpacing READ scriptureLineSpacing NOTIFY scriptureChanged)
    Q_PROPERTY(QString scripturePanelColor READ scripturePanelColor NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureShadowColor READ scriptureShadowColor NOTIFY scriptureChanged)
    Q_PROPERTY(double scriptureShadowBlur READ scriptureShadowBlur NOTIFY scriptureChanged)
    Q_PROPERTY(int scriptureAnimationDurationMs READ scriptureAnimationDurationMs NOTIFY scriptureChanged)
    Q_PROPERTY(QString scriptureAnimation READ scriptureAnimation NOTIFY scriptureChanged)
    Q_PROPERTY(QVariantMap scriptureState READ scriptureState NOTIFY scriptureChanged)
    Q_PROPERTY(QVariantMap presentationCard READ presentationCard NOTIFY overlaysChanged)
    Q_PROPERTY(QVariantMap tickerOverlay READ tickerOverlay NOTIFY overlaysChanged)
    Q_PROPERTY(QVariantMap timerOverlay READ timerOverlay NOTIFY overlaysChanged)
    Q_PROPERTY(bool blackedOut READ blackedOut NOTIFY overlaysChanged)

public:
    explicit ProgramComposition(QObject* parent = nullptr);

    [[nodiscard]] QString compositionId() const;
    [[nodiscard]] QSize sourceSize() const;
    [[nodiscard]] bool hasFrame() const;
    [[nodiscard]] QImage frame() const;
    [[nodiscard]] QImage backgroundFrame() const;
    [[nodiscard]] QImage previousBackgroundFrame() const;
    [[nodiscard]] bool hasPreviousBackground() const;
    [[nodiscard]] bool hasBackground() const;
    [[nodiscard]] QString backgroundMediaId() const;
    [[nodiscard]] QString backgroundMediaType() const;
    [[nodiscard]] int backgroundTransitionDurationMs() const;
    [[nodiscard]] quint64 backgroundTransitionGeneration() const;
    [[nodiscard]] bool hasScripture() const;
    [[nodiscard]] QString scriptureText() const;
    [[nodiscard]] QString scriptureReference() const;
    [[nodiscard]] bool scriptureShowReference() const;
    [[nodiscard]] bool scriptureOverlay() const;
    [[nodiscard]] QString scriptureFontFamily() const;
    [[nodiscard]] int scriptureFontSize() const;
    [[nodiscard]] int scriptureFontWeight() const;
    [[nodiscard]] QString scriptureTextColor() const;
    [[nodiscard]] QString scriptureReferenceColor() const;
    [[nodiscard]] int scriptureReferenceFontSize() const;
    [[nodiscard]] QString scriptureAlignment() const;
    [[nodiscard]] double scriptureLineSpacing() const;
    [[nodiscard]] QString scripturePanelColor() const;
    [[nodiscard]] QString scriptureShadowColor() const;
    [[nodiscard]] double scriptureShadowBlur() const;
    [[nodiscard]] int scriptureAnimationDurationMs() const;
    [[nodiscard]] QString scriptureAnimation() const;
    [[nodiscard]] QVariantMap scriptureState() const;
    [[nodiscard]] QVariantMap presentationCard() const;
    [[nodiscard]] QVariantMap tickerOverlay() const;
    [[nodiscard]] QVariantMap timerOverlay() const;
    [[nodiscard]] bool blackedOut() const;

public slots:
    void setVideoFrame(const QImage& frame);
    void beginBackgroundTransition(int durationMs);
    void setBackgroundFrame(const QImage& frame);
    void setBackgroundMedia(const QString& mediaId, const QString& mediaType);
    void clearBackground();
    void setScripture(const QVariantMap& scripture);
    void clearScripture();
    void setPresentationCard(const QVariantMap& card);
    void clearPresentationCard();
    void setTickerOverlay(const QVariantMap& ticker);
    void clearTickerOverlay();
    void setTimerOverlay(const QVariantMap& timer);
    void clearTimerOverlay();
    void setBlackedOut(bool blackedOut);

signals:
    void frameChanged();
    void frameReady(const QImage& frame);
    void backgroundFrameChanged();
    void backgroundMediaChanged();
    void backgroundTransitionStarted();
    void scriptureChanged();
    void overlaysChanged();

private:
    QImage m_frame;
    QImage m_backgroundFrame;
    QImage m_previousBackgroundFrame;
    QString m_backgroundMediaId;
    QString m_backgroundMediaType;
    int m_backgroundTransitionDurationMs = 350;
    quint64 m_backgroundTransitionGeneration = 0;
    QVariantMap m_scripture;
    QVariantMap m_presentationCard;
    QVariantMap m_tickerOverlay;
    QVariantMap m_timerOverlay;
    bool m_blackedOut = false;
};
