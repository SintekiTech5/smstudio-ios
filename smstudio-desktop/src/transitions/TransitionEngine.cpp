#include "TransitionEngine.h"

#include <QtGlobal>

TransitionEngine::TransitionEngine(QObject* parent)
    : QObject(parent) {
    m_timer.setInterval(16);
    connect(&m_timer, &QTimer::timeout, this, &TransitionEngine::updateProgress);
}

QString TransitionEngine::moduleId() const {
    return QStringLiteral("transitions");
}

bool TransitionEngine::initialize(QString* errorMessage) {
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void TransitionEngine::shutdown() noexcept {
    cancelTransition();
}

QString TransitionEngine::style() const {
    return m_style;
}

int TransitionEngine::durationMs() const {
    return m_durationMs;
}

qreal TransitionEngine::progress() const {
    return m_progress;
}

bool TransitionEngine::active() const {
    return m_active;
}

bool TransitionEngine::beginTransition(const QString& transitionId,
                                       int durationMsValue,
                                       QString* errorMessage) {
    static const QStringList styles{
        QStringLiteral("Cut"),
        QStringLiteral("Fade"),
        QStringLiteral("Fade to black"),
        QStringLiteral("Fade from black"),
        QStringLiteral("Dissolve"),
        QStringLiteral("Slide"),
        QStringLiteral("Wipe")
    };
    if (!styles.contains(transitionId)) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Unsupported transition style: %1")
                                .arg(transitionId);
        }
        return false;
    }

    m_timer.stop();
    m_style = transitionId;
    m_durationMs = qBound(0, durationMsValue, 10000);
    m_progress = transitionId == QStringLiteral("Cut")
                     || m_durationMs == 0 ? 1.0 : 0.0;
    m_active = m_progress < 1.0;
    emit transitionChanged();
    if (m_active) {
        m_elapsed.start();
        m_timer.start();
    } else {
        emit transitionFinished();
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void TransitionEngine::cancelTransition() noexcept {
    if (!m_active) {
        return;
    }
    m_timer.stop();
    m_progress = 1.0;
    m_active = false;
    emit transitionChanged();
    emit transitionFinished();
}

void TransitionEngine::updateProgress() {
    if (!m_active) {
        m_timer.stop();
        return;
    }
    m_progress = qBound<qreal>(
        0.0, static_cast<qreal>(m_elapsed.elapsed()) / m_durationMs, 1.0);
    if (m_progress >= 1.0) {
        m_timer.stop();
        m_active = false;
    }
    emit transitionChanged();
    if (!m_active) {
        emit transitionFinished();
    }
}
