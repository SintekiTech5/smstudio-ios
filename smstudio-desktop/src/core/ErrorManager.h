#pragma once

#include <QObject>
#include <QString>

class ErrorManager final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString lastMessage READ lastMessage NOTIFY lastMessageChanged)

public:
    explicit ErrorManager(QObject* parent = nullptr);

    [[nodiscard]] QString lastMessage() const;
    Q_INVOKABLE void report(const QString& code, const QString& message);

signals:
    void lastMessageChanged();
    void errorRaised(const QString& code, const QString& message);

private:
    QString m_lastMessage;
};
