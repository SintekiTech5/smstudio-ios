#pragma once

#include <QByteArray>
#include <QHostAddress>
#include <QList>
#include <QNetworkInterface>
#include <QObject>
#include <QString>
#include <QUdpSocket>
#include <QTimer>

class DnsSdServiceAdvertiser final : public QObject {
    Q_OBJECT

public:
    explicit DnsSdServiceAdvertiser(QObject* parent = nullptr);

    bool start(quint16 port, QString* errorMessage);
    void stop() noexcept;
    [[nodiscard]] bool isActive() const;

    static QByteArray buildResponse(quint16 port,
                                    const QString& hostName,
                                    const QList<QHostAddress>& addresses,
                                    quint16 transactionId = 0,
                                    quint32 ttl = 120);

signals:
    void advertisementError(const QString& message);

private:
    void readPendingDatagrams();
    void sendAnnouncement();
    bool queryMatches(const QByteArray& packet) const;

    QUdpSocket m_socket;
    QTimer m_announcementTimer;
    QList<QNetworkInterface> m_interfaces;
    QList<QHostAddress> m_addresses;
    QString m_hostName;
    quint16 m_port = 0;
};
