#include "ProgramComposition.h"

#include "AlertTickerTypography.h"

#include <QColor>
#include <QtGlobal>

ProgramComposition::ProgramComposition(QObject* parent)
    : QObject(parent) {}

QString ProgramComposition::compositionId() const {
    return QStringLiteral("main-program");
}

QSize ProgramComposition::sourceSize() const {
    return m_frame.size();
}

bool ProgramComposition::hasFrame() const {
    return !m_frame.isNull();
}

QImage ProgramComposition::frame() const {
    return m_frame;
}

QImage ProgramComposition::backgroundFrame() const {
    return m_backgroundFrame;
}

QImage ProgramComposition::previousBackgroundFrame() const {
    return m_previousBackgroundFrame;
}

bool ProgramComposition::hasPreviousBackground() const {
    return !m_previousBackgroundFrame.isNull();
}

bool ProgramComposition::hasBackground() const {
    return !m_backgroundFrame.isNull();
}

QString ProgramComposition::backgroundMediaId() const {
    return m_backgroundMediaId;
}

QString ProgramComposition::backgroundMediaType() const {
    return m_backgroundMediaType;
}

int ProgramComposition::backgroundTransitionDurationMs() const {
    return m_backgroundTransitionDurationMs;
}

quint64 ProgramComposition::backgroundTransitionGeneration() const {
    return m_backgroundTransitionGeneration;
}

bool ProgramComposition::hasScripture() const {
    return !scriptureText().isEmpty();
}

QString ProgramComposition::scriptureText() const {
    return m_scripture.value(QStringLiteral("text")).toString();
}

QString ProgramComposition::scriptureReference() const {
    return m_scripture.value(QStringLiteral("reference")).toString();
}

bool ProgramComposition::scriptureShowReference() const {
    return m_scripture.value(QStringLiteral("showReference"), true).toBool();
}

bool ProgramComposition::scriptureOverlay() const {
    return m_scripture.value(QStringLiteral("overlay"), false).toBool();
}

QString ProgramComposition::scriptureFontFamily() const {
    return m_scripture.value(QStringLiteral("fontFamily"), QStringLiteral("Georgia"))
        .toString();
}

int ProgramComposition::scriptureFontSize() const {
    return m_scripture.value(QStringLiteral("fontSize"), 30).toInt();
}

int ProgramComposition::scriptureFontWeight() const {
    return m_scripture.value(QStringLiteral("fontWeight"), 50).toInt();
}

QString ProgramComposition::scriptureTextColor() const {
    return m_scripture.value(QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF"))
        .toString();
}

QString ProgramComposition::scriptureReferenceColor() const {
    return m_scripture.value(QStringLiteral("referenceColor"), QStringLiteral("#FF55D6BE"))
        .toString();
}

int ProgramComposition::scriptureReferenceFontSize() const {
    return m_scripture.value(QStringLiteral("referenceFontSize"), 24).toInt();
}

QString ProgramComposition::scriptureAlignment() const {
    return m_scripture.value(QStringLiteral("alignment"), QStringLiteral("Center"))
        .toString();
}

double ProgramComposition::scriptureLineSpacing() const {
    return m_scripture.value(QStringLiteral("lineSpacing"), 1.2).toDouble();
}

QString ProgramComposition::scripturePanelColor() const {
    return m_scripture.value(QStringLiteral("panelColor"), QStringLiteral("#B3000000"))
        .toString();
}

QString ProgramComposition::scriptureShadowColor() const {
    return m_scripture.value(QStringLiteral("shadowColor"), QStringLiteral("#99000000"))
        .toString();
}

double ProgramComposition::scriptureShadowBlur() const {
    return m_scripture.value(QStringLiteral("shadowBlur"), 12.0).toDouble();
}

int ProgramComposition::scriptureAnimationDurationMs() const {
    return m_scripture.value(QStringLiteral("animationDurationMs"), 350).toInt();
}

QString ProgramComposition::scriptureAnimation() const {
    return m_scripture.value(QStringLiteral("animation"), QStringLiteral("Fade"))
        .toString();
}

QVariantMap ProgramComposition::scriptureState() const {
    return m_scripture;
}

QVariantMap ProgramComposition::presentationCard() const {
    return m_presentationCard;
}

QVariantMap ProgramComposition::tickerOverlay() const {
    return m_tickerOverlay;
}

QVariantMap ProgramComposition::timerOverlay() const {
    return m_timerOverlay;
}

bool ProgramComposition::blackedOut() const {
    return m_blackedOut;
}

void ProgramComposition::setVideoFrame(const QImage& frame) {
    if (frame.isNull()) {
        return;
    }

    m_frame = frame;
    emit frameChanged();
    emit frameReady(m_frame);
}

void ProgramComposition::beginBackgroundTransition(int durationMs) {
    m_previousBackgroundFrame = m_backgroundFrame;
    m_backgroundTransitionDurationMs = qBound(0, durationMs, 10000);
    ++m_backgroundTransitionGeneration;
    emit backgroundTransitionStarted();
}

void ProgramComposition::setBackgroundFrame(const QImage& frame) {
    if (m_backgroundFrame.cacheKey() == frame.cacheKey()) {
        return;
    }
    m_backgroundFrame = frame;
    emit backgroundFrameChanged();
}

void ProgramComposition::setBackgroundMedia(const QString& mediaId,
                                             const QString& mediaType) {
    if (m_backgroundMediaId == mediaId && m_backgroundMediaType == mediaType) {
        return;
    }
    m_backgroundMediaId = mediaId;
    m_backgroundMediaType = mediaType;
    emit backgroundMediaChanged();
}

void ProgramComposition::clearBackground() {
    beginBackgroundTransition(m_backgroundTransitionDurationMs);
    setBackgroundMedia({}, {});
    setBackgroundFrame({});
}

void ProgramComposition::setScripture(const QVariantMap& scripture) {
    const QString text = scripture.value(QStringLiteral("text")).toString().trimmed();
    if (text.isEmpty() || text.size() > 5000) {
        return;
    }
    QVariantMap normalized = scripture;
    normalized.insert(QStringLiteral("text"), text);
    normalized.insert(QStringLiteral("fontFamily"),
                      scripture.value(QStringLiteral("fontFamily"),
                                      QStringLiteral("Georgia")).toString().left(100));
    normalized.insert(QStringLiteral("fontSize"),
                      qBound(12, scripture.value(QStringLiteral("fontSize"), 30).toInt(), 144));
    normalized.insert(QStringLiteral("fontWeight"),
                      qBound(0, scripture.value(QStringLiteral("fontWeight"), 50).toInt(), 99));
    normalized.insert(QStringLiteral("referenceFontSize"),
                      qBound(10, scripture.value(QStringLiteral("referenceFontSize"), 24).toInt(), 72));
    normalized.insert(QStringLiteral("lineSpacing"),
                      qBound(0.8, scripture.value(QStringLiteral("lineSpacing"), 1.2).toDouble(), 2.0));
    normalized.insert(QStringLiteral("shadowBlur"),
                      qBound(0.0, scripture.value(QStringLiteral("shadowBlur"), 12.0).toDouble(), 60.0));
    normalized.insert(QStringLiteral("animationDurationMs"),
                      qBound(0, scripture.value(QStringLiteral("animationDurationMs"), 350).toInt(), 5000));
    const auto normalizeColor = [&normalized, &scripture](const QString& key,
                                                          const QString& fallback) {
        const QColor color(scripture.value(key, fallback).toString());
        normalized.insert(key, color.isValid() ? color.name(QColor::HexArgb) : fallback);
    };
    normalizeColor(QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF"));
    normalizeColor(QStringLiteral("referenceColor"), QStringLiteral("#FF55D6BE"));
    normalizeColor(QStringLiteral("panelColor"), QStringLiteral("#B3000000"));
    normalizeColor(QStringLiteral("shadowColor"), QStringLiteral("#99000000"));
    const QString alignment =
        scripture.value(QStringLiteral("alignment"), QStringLiteral("Center")).toString();
    normalized.insert(QStringLiteral("alignment"),
                      alignment == QStringLiteral("Left")
                          || alignment == QStringLiteral("Right")
                          ? alignment : QStringLiteral("Center"));
    const QString animation =
        scripture.value(QStringLiteral("animation"), QStringLiteral("Fade")).toString();
    normalized.insert(QStringLiteral("animation"),
                      animation == QStringLiteral("None")
                          ? animation : QStringLiteral("Fade"));
    m_scripture = std::move(normalized);
    emit scriptureChanged();
}

void ProgramComposition::clearScripture() {
    if (m_scripture.isEmpty()) {
        return;
    }
    m_scripture.clear();
    emit scriptureChanged();
}

void ProgramComposition::setPresentationCard(const QVariantMap& card) {
    QVariantMap normalized = card;
    const QString body = card.value(QStringLiteral("body")).toString().trimmed();
    if (body.isEmpty() || body.size() > 12000) {
        return;
    }
    normalized.insert(QStringLiteral("body"), body);
    normalized.insert(QStringLiteral("title"),
                      card.value(QStringLiteral("title")).toString().left(256));
    normalized.insert(QStringLiteral("fontFamily"),
                      card.value(QStringLiteral("fontFamily"),
                                 QStringLiteral("Arial")).toString().left(100));
    normalized.insert(QStringLiteral("fontSize"),
                      qBound(16, card.value(QStringLiteral("fontSize"), 48).toInt(), 144));
    const auto normalizeColor = [&normalized, &card](const QString& key,
                                                     const QString& fallback) {
        const QColor color(card.value(key, fallback).toString());
        normalized.insert(key, color.isValid()
            ? color.name(QColor::HexArgb) : fallback);
    };
    normalizeColor(QStringLiteral("backgroundColor"), QStringLiteral("#CC101820"));
    normalizeColor(QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF"));
    const QString alignment =
        card.value(QStringLiteral("alignment"), QStringLiteral("Center")).toString();
    normalized.insert(QStringLiteral("alignment"),
                      alignment == QStringLiteral("Left")
                              || alignment == QStringLiteral("Right")
                          ? alignment : QStringLiteral("Center"));
    normalized.insert(QStringLiteral("fullScreen"),
                      card.value(QStringLiteral("fullScreen"), false).toBool());
    const QString kind = card.value(QStringLiteral("kind")).toString();
    normalized.insert(QStringLiteral("kind"),
                       kind == QStringLiteral("lyrics")
                           ? kind : QStringLiteral("announcement"));
    m_presentationCard = std::move(normalized);
    emit overlaysChanged();
}

void ProgramComposition::clearPresentationCard() {
    if (m_presentationCard.isEmpty()) {
        return;
    }
    m_presentationCard.clear();
    emit overlaysChanged();
}

void ProgramComposition::setTickerOverlay(const QVariantMap& ticker) {
    if (!ticker.value(QStringLiteral("visible")).toBool()) {
        clearTickerOverlay();
        return;
    }
    QVariantMap normalized = AlertTickerTypography::normalize(ticker);
    const QString text = ticker.value(QStringLiteral("text")).toString().trimmed();
    if (text.isEmpty() || text.size() > 500) {
        return;
    }
    normalized.insert(QStringLiteral("text"), text);
    normalized.insert(QStringLiteral("speed"),
                      qBound(20, ticker.value(QStringLiteral("speed"), 100).toInt(), 1200));
    normalized.insert(QStringLiteral("fontSize"),
                      qBound(14, ticker.value(QStringLiteral("fontSize"), 50).toInt(), 96));
    const double x = qBound(0.0, ticker.value(
        QStringLiteral("x"), 0.0).toDouble(), 0.9);
    normalized.insert(QStringLiteral("y"),
                      qBound(0.0, ticker.value(QStringLiteral("y"), 0.88).toDouble(), 0.915));
    normalized.insert(QStringLiteral("x"), x);
    normalized.insert(QStringLiteral("width"), qBound(
        0.1, ticker.value(QStringLiteral("width"), 1.0).toDouble(), 1.0 - x));
    m_tickerOverlay = std::move(normalized);
    emit overlaysChanged();
}

void ProgramComposition::clearTickerOverlay() {
    if (m_tickerOverlay.isEmpty()) {
        return;
    }
    m_tickerOverlay.clear();
    emit overlaysChanged();
}

void ProgramComposition::setTimerOverlay(const QVariantMap& timer) {
    const QString text = timer.value(QStringLiteral("text")).toString();
    if (text.isEmpty()) {
        clearTimerOverlay();
        return;
    }
    QVariantMap normalized = timer;
    normalized.insert(QStringLiteral("fontFamily"),
                      timer.value(QStringLiteral("fontFamily"),
                                  QStringLiteral("Arial")).toString().left(100));
    normalized.insert(QStringLiteral("fontSize"),
                      qBound(20, timer.value(QStringLiteral("fontSize"), 72).toInt(), 144));
    normalized.insert(QStringLiteral("x"),
                      qBound(0.0, timer.value(QStringLiteral("x"), 0.35).toDouble(), 0.7));
    normalized.insert(QStringLiteral("y"),
                      qBound(0.0, timer.value(QStringLiteral("y"), 0.38).toDouble(), 0.8));
    m_timerOverlay = std::move(normalized);
    emit overlaysChanged();
}

void ProgramComposition::clearTimerOverlay() {
    if (m_timerOverlay.isEmpty()) {
        return;
    }
    m_timerOverlay.clear();
    emit overlaysChanged();
}

void ProgramComposition::setBlackedOut(bool blackedOutValue) {
    if (m_blackedOut == blackedOutValue) {
        return;
    }
    m_blackedOut = blackedOutValue;
    emit overlaysChanged();
}
