#include "DnsSdServiceAdvertiser.h"

#include <QHostInfo>
#include <QLoggingCategory>
#include <QNetworkAddressEntry>
#include <QRegularExpression>

#include <utility>

namespace {
Q_LOGGING_CATEGORY(dnsSdLog, "smstudio.networking.dnssd")

const QHostAddress MdnsGroup(QStringLiteral("224.0.0.251"));
const quint16 MdnsPort = 5353;
const QString ServiceType = QStringLiteral("_smstudio-desktop._tcp.local.");
const QString ServiceInstance =
    QStringLiteral("SMSTUDIO-DESKTOP._smstudio-desktop._tcp.local.");

void appendU16(QByteArray& data, quint16 value) {
    data.append(static_cast<char>((value >> 8) & 0xff));
    data.append(static_cast<char>(value & 0xff));
}

void appendU32(QByteArray& data, quint32 value) {
    data.append(static_cast<char>((value >> 24) & 0xff));
    data.append(static_cast<char>((value >> 16) & 0xff));
    data.append(static_cast<char>((value >> 8) & 0xff));
    data.append(static_cast<char>(value & 0xff));
}

void appendName(QByteArray& data, const QString& name) {
    const QStringList labels = name.split(QLatin1Char('.'), Qt::SkipEmptyParts);
    for (const QString& label : labels) {
        const QByteArray bytes = label.toUtf8();
        if (bytes.isEmpty() || bytes.size() > 63) {
            return;
        }
        data.append(static_cast<char>(bytes.size()));
        data.append(bytes);
    }
    data.append('\0');
}

void appendRecord(QByteArray& data,
                  const QString& owner,
                  quint16 type,
                  const QByteArray& value,
                  quint32 ttl = 120) {
    appendName(data, owner);
    appendU16(data, type);
    appendU16(data, 1);
    appendU32(data, ttl);
    appendU16(data, static_cast<quint16>(value.size()));
    data.append(value);
}

bool readDnsName(const QByteArray& packet, int& offset, QString* name) {
    QStringList labels;
    int cursor = offset;
    int resumeOffset = -1;
    int jumps = 0;

    while (cursor >= 0 && cursor < packet.size()) {
        const auto length = static_cast<quint8>(packet.at(cursor));
        if (length == 0) {
            if (resumeOffset < 0) {
                offset = cursor + 1;
            } else {
                offset = resumeOffset;
            }
            *name = labels.join(QLatin1Char('.')) + QLatin1Char('.');
            return true;
        }

        if ((length & 0xc0) == 0xc0) {
            if (cursor + 1 >= packet.size() || ++jumps > 16) {
                return false;
            }
            const auto low = static_cast<quint8>(packet.at(cursor + 1));
            const int pointer = ((length & 0x3f) << 8) | low;
            if (pointer >= packet.size()) {
                return false;
            }
            if (resumeOffset < 0) {
                resumeOffset = cursor + 2;
            }
            cursor = pointer;
            continue;
        }

        if ((length & 0xc0) != 0 || length > 63 || cursor + 1 + length > packet.size()) {
            return false;
        }
        labels.append(QString::fromUtf8(packet.constData() + cursor + 1, length));
        cursor += length + 1;
    }
    return false;
}

QString canonicalName(QString name) {
    if (!name.endsWith(QLatin1Char('.'))) {
        name.append(QLatin1Char('.'));
    }
    return name.toLower();
}
}

DnsSdServiceAdvertiser::DnsSdServiceAdvertiser(QObject* parent)
    : QObject(parent),
      m_socket(this),
      m_announcementTimer(this) {
    m_announcementTimer.setInterval(60000);
    connect(&m_socket, &QUdpSocket::readyRead,
            this, &DnsSdServiceAdvertiser::readPendingDatagrams);
    connect(&m_announcementTimer, &QTimer::timeout,
            this, &DnsSdServiceAdvertiser::sendAnnouncement);
}

bool DnsSdServiceAdvertiser::start(quint16 port, QString* errorMessage) {
    stop();
    if (port == 0) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The DNS-SD service port must be non-zero.");
        }
        return false;
    }

    m_interfaces.clear();
    m_addresses.clear();
    for (const QNetworkInterface& interface : QNetworkInterface::allInterfaces()) {
        const auto flags = interface.flags();
        if (!(flags & QNetworkInterface::IsUp)
            || !(flags & QNetworkInterface::IsRunning)
            || (flags & QNetworkInterface::IsLoopBack)) {
            continue;
        }

        bool hasAddress = false;
        for (const QNetworkAddressEntry& entry : interface.addressEntries()) {
            const QHostAddress address = entry.ip();
            if (address.protocol() != QAbstractSocket::IPv4Protocol
                || address.isLoopback()
                || address.toString().startsWith(QStringLiteral("169.254."))) {
                continue;
            }
            if (!m_addresses.contains(address)) {
                m_addresses.append(address);
            }
            hasAddress = true;
        }
        if (hasAddress) {
            m_interfaces.append(interface);
        }
    }

    if (m_addresses.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "No active IPv4 network interface is available for Android discovery.");
        }
        return false;
    }

    m_hostName = QHostInfo::localHostName().toLower();
    m_hostName.replace(QRegularExpression(QStringLiteral("[^a-z0-9-]")),
                       QStringLiteral("-"));
    while (m_hostName.startsWith(QLatin1Char('-'))) {
        m_hostName.remove(0, 1);
    }
    while (m_hostName.endsWith(QLatin1Char('-'))) {
        m_hostName.chop(1);
    }
    if (m_hostName.isEmpty()) {
        m_hostName = QStringLiteral("smstudio-desktop");
    }
    m_hostName += QStringLiteral(".local.");
    m_port = port;

    if (!m_socket.bind(QHostAddress::AnyIPv4, MdnsPort,
                       QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint)) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not bind the DNS-SD socket: %1")
                                .arg(m_socket.errorString());
        }
        return false;
    }

    m_socket.setSocketOption(QAbstractSocket::MulticastTtlOption, 255);
    int joinedInterfaces = 0;
    for (const QNetworkInterface& interface : std::as_const(m_interfaces)) {
        if (m_socket.joinMulticastGroup(MdnsGroup, interface)) {
            ++joinedInterfaces;
        } else {
            qCWarning(dnsSdLog) << "Could not join mDNS multicast on"
                                << interface.humanReadableName()
                                << m_socket.errorString();
        }
    }
    if (joinedInterfaces == 0) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "Could not join the mDNS multicast group on any active network interface.");
        }
        stop();
        return false;
    }

    sendAnnouncement();
    m_announcementTimer.start();
    qCInfo(dnsSdLog) << "Advertising" << ServiceInstance << "on port" << m_port;
    return true;
}

void DnsSdServiceAdvertiser::stop() noexcept {
    m_announcementTimer.stop();
    if (m_socket.state() == QAbstractSocket::BoundState) {
        const QByteArray goodbye = buildResponse(0, m_hostName, m_addresses, 0, 0);
        for (const QNetworkInterface& interface : std::as_const(m_interfaces)) {
            m_socket.setMulticastInterface(interface);
            m_socket.writeDatagram(goodbye, MdnsGroup, MdnsPort);
            m_socket.leaveMulticastGroup(MdnsGroup, interface);
        }
        m_socket.close();
    }
    m_interfaces.clear();
    m_addresses.clear();
    m_port = 0;
}

bool DnsSdServiceAdvertiser::isActive() const {
    return m_socket.state() == QAbstractSocket::BoundState && m_port != 0;
}

QByteArray DnsSdServiceAdvertiser::buildResponse(
    quint16 port, const QString& hostName, const QList<QHostAddress>& addresses,
    quint16 transactionId, quint32 ttl) {
    QByteArray packet;
    appendU16(packet, transactionId);
    appendU16(packet, 0x8400);
    appendU16(packet, 0);
    appendU16(packet, 1);
    appendU16(packet, 0);
    appendU16(packet, static_cast<quint16>(addresses.size() + 2));

    QByteArray pointerValue;
    appendName(pointerValue, ServiceInstance);
    appendRecord(packet, ServiceType, 12, pointerValue, ttl);

    QByteArray serviceValue;
    appendU16(serviceValue, 0);
    appendU16(serviceValue, 0);
    appendU16(serviceValue, port);
    appendName(serviceValue, hostName);
    appendRecord(packet, ServiceInstance, 33, serviceValue, ttl);

    QByteArray textValue(1, '\0');
    appendRecord(packet, ServiceInstance, 16, textValue, ttl);

    for (const QHostAddress& address : addresses) {
        if (address.protocol() != QAbstractSocket::IPv4Protocol) {
            continue;
        }
        const quint32 ipv4 = address.toIPv4Address();
        QByteArray addressValue;
        appendU32(addressValue, ipv4);
        appendRecord(packet, hostName, 1, addressValue, ttl);
    }
    return packet;
}

void DnsSdServiceAdvertiser::readPendingDatagrams() {
    while (m_socket.hasPendingDatagrams()) {
        QByteArray packet;
        packet.resize(static_cast<qsizetype>(m_socket.pendingDatagramSize()));
        QHostAddress sender;
        quint16 senderPort = 0;
        if (m_socket.readDatagram(packet.data(), packet.size(), &sender, &senderPort) < 12) {
            continue;
        }
        if (!queryMatches(packet)) {
            continue;
        }
        const quint16 transactionId =
            (static_cast<quint16>(static_cast<quint8>(packet.at(0))) << 8)
            | static_cast<quint8>(packet.at(1));
        const QByteArray response =
            buildResponse(m_port, m_hostName, m_addresses, transactionId);
        m_socket.writeDatagram(response, sender, senderPort);
    }
}

void DnsSdServiceAdvertiser::sendAnnouncement() {
    if (!isActive()) {
        return;
    }
    const QByteArray packet = buildResponse(m_port, m_hostName, m_addresses);
    for (const QNetworkInterface& interface : std::as_const(m_interfaces)) {
        m_socket.setMulticastInterface(interface);
        if (m_socket.writeDatagram(packet, MdnsGroup, MdnsPort) < 0) {
            emit advertisementError(
                QStringLiteral("Could not announce the Android discovery service: %1")
                    .arg(m_socket.errorString()));
        }
    }
}

bool DnsSdServiceAdvertiser::queryMatches(const QByteArray& packet) const {
    const quint8 flags = static_cast<quint8>(packet.at(2));
    if ((flags & 0x80) != 0) {
        return false;
    }

    const quint16 questionCount =
        (static_cast<quint16>(static_cast<quint8>(packet.at(4))) << 8)
        | static_cast<quint8>(packet.at(5));
    int offset = 12;
    const QString serviceType = canonicalName(ServiceType);
    const QString instance = canonicalName(ServiceInstance);
    const QString host = canonicalName(m_hostName);
    const QString serviceEnumeration =
        QStringLiteral("_services._dns-sd._udp.local.");

    for (quint16 index = 0; index < questionCount; ++index) {
        QString name;
        if (!readDnsName(packet, offset, &name) || offset + 4 > packet.size()) {
            return false;
        }
        const QString canonical = canonicalName(name);
        offset += 4;
        if (canonical == serviceType || canonical == instance
            || canonical == host || canonical == serviceEnumeration) {
            return true;
        }
    }
    return false;
}
