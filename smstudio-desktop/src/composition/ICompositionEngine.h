#pragma once

#include "core/IModule.h"

#include <QImage>
#include <QList>

class ICompositionEngine : public IModule {
public:
    virtual QImage compose(const QList<QImage>& videoLayers,
                           const QList<QImage>& graphicsLayers) const = 0;
};
