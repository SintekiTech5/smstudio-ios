#pragma once

#include "core/IModule.h"

#include <QVariant>

class ISettingsStore : public IModule {
public:
    virtual QVariant value(const QString& key, const QVariant& fallback = {}) const = 0;
    virtual bool setValue(const QString& key, const QVariant& value) = 0;
};
