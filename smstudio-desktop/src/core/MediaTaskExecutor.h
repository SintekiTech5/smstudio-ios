#pragma once

#include <QObject>
#include <QString>

#include <atomic>
#include <functional>

class QThreadPool;

class MediaTaskExecutor final : public QObject {
    Q_OBJECT

public:
    explicit MediaTaskExecutor(QObject* parent = nullptr);
    ~MediaTaskExecutor() override;

    bool submit(const QString& taskName, std::function<void()> work);
    void shutdown();

signals:
    void taskFailed(const QString& taskName, const QString& message);

private:
    QThreadPool* m_pool;
    std::atomic_bool m_shuttingDown = false;
};
