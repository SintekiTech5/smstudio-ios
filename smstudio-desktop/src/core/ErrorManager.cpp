#include "ErrorManager.h"

#include <QLoggingCategory>

Q_LOGGING_CATEGORY(errorManagerLog, "smstudio.core.errors")

ErrorManager::ErrorManager(QObject* parent)
    : QObject(parent) {}

QString ErrorManager::lastMessage() const {
    return m_lastMessage;
}

void ErrorManager::report(const QString& code, const QString& message) {
    if (message.isEmpty()) {
        return;
    }

    m_lastMessage = message;
    qCWarning(errorManagerLog).noquote() << code << message;
    emit lastMessageChanged();
    emit errorRaised(code, message);
}
