#pragma once

#include "core/IModule.h"
#include "media/MediaPacket.h"

class IAudioEngine : public IModule {
public:
    virtual bool start(const PcmAudioPacket& format, QString* errorMessage) = 0;
    virtual bool submit(const PcmAudioPacket& packet) = 0;
    virtual void stopAudio() noexcept = 0;
};
