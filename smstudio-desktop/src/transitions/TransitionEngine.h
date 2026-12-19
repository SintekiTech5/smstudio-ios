#pragma once

#include "ITransitionEngine.h"

#include <QElapsedTimer>
#include <QObject>
#include <QTimer>

class TransitionEngine final : public QObject, public ITransitionEngine {
    Q_OBJECT
    Q_PROPERTY(QString style READ style NOTIFY transitionChanged)
    Q_PROPERTY(int durationMs READ durationMs NOTIFY transitionChanged)
    Q_PROPERTY(qreal progress READ progress NOTIFY transitionChanged)
    Q_PROPERTY(bool active READ active NOTIFY transitionChanged)

public:
    explicit TransitionEngine(QObject* parent = nullptr);

    [[nodiscard]] QString moduleId() const override;
    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;
    [[nodiscard]] QString style() const;
    [[nodiscard]] int durationMs() const;
    [[nodiscard]] qreal progress() const;
    [[nodiscard]] bool active() const;

    Q_INVOKABLE bool beginTransition(const QString& transitionId,
                                     int durationMs,
                                     QString* errorMessage) override;
    Q_INVOKABLE void cancelTransition() noexcept override;

signals:
    void transitionChanged();
    void transitionFinished();

private:
    void updateProgress();

    QTimer m_timer;
    QElapsedTimer m_elapsed;
    QString m_style = QStringLiteral("Cut");
    int m_durationMs = 0;
    qreal m_progress = 1.0;
    bool m_active = false;
};
