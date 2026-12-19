#pragma once

#include "core/IModule.h"

#include <QImage>
#include <QSize>

class IGraphicsEngine : public IModule {
public:
    virtual QImage renderOverlay(const QSize& canvasSize) const = 0;
};
