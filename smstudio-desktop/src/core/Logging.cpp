#include "Logging.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QMutex>
#include <QMutexLocker>
#include <QTextStream>

#include <cstdio>
#include <cstdlib>
#include <memory>

namespace {
QMutex logMutex;
std::unique_ptr<QFile> logFile;

QString severityName(QtMsgType type) {
    switch (type) {
    case QtDebugMsg:
        return QStringLiteral("debug");
    case QtInfoMsg:
        return QStringLiteral("info");
    case QtWarningMsg:
        return QStringLiteral("warning");
    case QtCriticalMsg:
        return QStringLiteral("critical");
    case QtFatalMsg:
        return QStringLiteral("fatal");
    }
    return QStringLiteral("unknown");
}

void messageHandler(QtMsgType type, const QMessageLogContext& context, const QString& message) {
    const QJsonObject entry{
        {QStringLiteral("timestamp"),
         QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs)},
        {QStringLiteral("severity"), severityName(type)},
        {QStringLiteral("category"),
         QString::fromUtf8(context.category ? context.category : "default")},
        {QStringLiteral("message"), message}
    };
    const QByteArray line = QJsonDocument(entry).toJson(QJsonDocument::Compact) + '\n';

    QMutexLocker lock(&logMutex);
    if (logFile && logFile->isOpen()) {
        logFile->write(line);
        logFile->flush();
    } else {
        std::fwrite(line.constData(), 1, static_cast<size_t>(line.size()), stderr);
    }
    if (type == QtFatalMsg) {
        std::abort();
    }
}
}

bool Logging::install(const QString& logFilePath, QString* errorMessage) {
    const QFileInfo fileInfo(logFilePath);
    if (!QDir().mkpath(fileInfo.absolutePath())) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not create the application log directory.");
        }
        return false;
    }

    auto file = std::make_unique<QFile>(logFilePath);
    if (!file->open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not open the application log file: %1")
                                .arg(file->errorString());
        }
        return false;
    }

    {
        QMutexLocker lock(&logMutex);
        logFile = std::move(file);
    }
    qInstallMessageHandler(messageHandler);
    QMessageLogger(__FILE__, __LINE__, Q_FUNC_INFO, "smstudio.core.logging")
        .info() << "Structured logging initialized at" << logFilePath;
    return true;
}

void Logging::shutdown() {
    QMessageLogger(__FILE__, __LINE__, Q_FUNC_INFO, "smstudio.core.logging")
        .info() << "Application logging is shutting down.";
    qInstallMessageHandler(nullptr);
    QMutexLocker lock(&logMutex);
    if (logFile) {
        logFile->flush();
        logFile->close();
        logFile.reset();
    }
}
