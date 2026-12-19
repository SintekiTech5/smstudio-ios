#pragma once

#include "core/IModule.h"

#include <QVariantList>

class IMediaLibrary : public IModule {
public:
    virtual QVariantList items() const = 0;
    virtual bool rescan(QString* errorMessage) = 0;
};
