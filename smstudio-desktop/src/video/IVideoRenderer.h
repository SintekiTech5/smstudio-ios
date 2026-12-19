#pragma once

#include "core/IModule.h"

#include <QImage>

class IVideoRenderer : public IModule {
public:
    virtual void setFrame(const QImage& frame) = 0;
    virtual void clearFrame() = 0;
};
