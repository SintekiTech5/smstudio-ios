#pragma once

#include "core/IModule.h"
#include "networking/INetworkDiscovery.h"

#include <QByteArray>
#include <QString>

struct SrtListenConfiguration {
    QString bindAddress = QStringLiteral("0.0.0.0");
    quint16 port = 0;
    QString streamId;
    QString passphrase;
    int keyLengthBytes = 16;
    int latencyMs = 120;
    int connectionTimeoutMs = 10000;
    bool autoReconnect = true;
};

class ISrtReceiver : public IModule {
public:
    using MessageHandler = std::function<void(const QByteArray&)>;
    using ErrorHandler = std::function<void(const QString&)>;

    virtual bool listen(const SrtListenConfiguration& configuration,
                        MessageHandler onMessage,
                        ErrorHandler onError) = 0;
    virtual void stopListening() noexcept = 0;
};
