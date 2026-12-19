#include "MediaTaskExecutor.h"

#include <QLoggingCategory>
#include <QMetaObject>
#include <QPointer>
#include <QThread>
#include <QThreadPool>
#include <QRunnable>

#include <exception>
#include <utility>

Q_LOGGING_CATEGORY(mediaTaskLog, "smstudio.core.tasks")

MediaTaskExecutor::MediaTaskExecutor(QObject* parent)
    : QObject(parent),
      m_pool(new QThreadPool(this)) {
    const int idealThreads = QThread::idealThreadCount();
    m_pool->setMaxThreadCount(qBound(2, idealThreads > 0 ? idealThreads - 1 : 2, 8));
    m_pool->setObjectName(QStringLiteral("smstudio-media-workers"));
}

MediaTaskExecutor::~MediaTaskExecutor() {
    shutdown();
}

bool MediaTaskExecutor::submit(const QString& taskName, std::function<void()> work) {
    if (m_shuttingDown.load() || !work) {
        return false;
    }

    const QPointer<MediaTaskExecutor> guard(this);
    m_pool->start(QRunnable::create([guard, taskName, work = std::move(work)]() mutable {
        try {
            work();
        } catch (const std::exception& error) {
            const QString message = QString::fromUtf8(error.what());
            if (guard) {
                QMetaObject::invokeMethod(
                    guard,
                    [guard, taskName, message] {
                        if (guard) {
                            qCWarning(mediaTaskLog).noquote() << taskName << message;
                            emit guard->taskFailed(taskName, message);
                        }
                    },
                    Qt::QueuedConnection);
            }
        } catch (...) {
            const QString message = QStringLiteral("Unknown background task failure.");
            if (guard) {
                QMetaObject::invokeMethod(
                    guard,
                    [guard, taskName, message] {
                        if (guard) {
                            qCWarning(mediaTaskLog).noquote() << taskName << message;
                            emit guard->taskFailed(taskName, message);
                        }
                    },
                    Qt::QueuedConnection);
            }
        }
    }));
    return true;
}

void MediaTaskExecutor::shutdown() {
    if (m_shuttingDown.exchange(true)) {
        return;
    }
    m_pool->clear();
    if (!m_pool->waitForDone(3000)) {
        qCWarning(mediaTaskLog)
            << "Media workers exceeded the 3-second shutdown wait; remaining work is still draining.";
    }
}
