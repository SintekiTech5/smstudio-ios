#pragma once

#include "core/IModule.h"

#include <QVariantList>

class IDisplayManager : public IModule {
public:
    virtual QVariantList enumerateDisplays() const = 0;
};
