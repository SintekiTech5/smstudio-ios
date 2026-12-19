#pragma once

#include "core/IModule.h"

#include <QList>
#include <QString>

struct DiscoveredEndpoint {
    QString serviceName;
    QString host;
    quint16 port = 0;
};

class INetworkDiscovery : public IModule {
public:
    using EndpointHandler = std::function<void(const DiscoveredEndpoint&)>;
    using ErrorHandler = std::function<void(const QString&)>;

    virtual bool browse(const QString& serviceType,
                        EndpointHandler onEndpoint,
                        ErrorHandler onError) = 0;
    virtual void stopBrowsing() noexcept = 0;
};
