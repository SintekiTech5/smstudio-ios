#pragma once

#include "core/IModule.h"

#include <QVariantList>

class IBibleModule : public IModule {
public:
    virtual QVariantList search(const QString& query,
                                QString* errorMessage) const = 0;
};
