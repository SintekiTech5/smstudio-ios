#pragma once

#include "core/IModule.h"
#include "media/MediaPacket.h"

#include <QImage>

class IMediaDecoder : public IModule {
public:
    using FrameHandler = std::function<void(const QImage&, qint64)>;
    using ErrorHandler = std::function<void(const QString&)>;

    virtual bool start(FrameHandler onFrame, ErrorHandler onError) = 0;
    virtual bool submit(const EncodedVideoPacket& packet) = 0;
    virtual void stopDecoding() noexcept = 0;
};
