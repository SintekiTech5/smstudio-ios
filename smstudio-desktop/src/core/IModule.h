#pragma once

#include <QString>

#include <functional>

class IModule {
public:
    virtual ~IModule() = default;

    [[nodiscard]] virtual QString moduleId() const = 0;
    virtual bool initialize(QString* errorMessage) = 0;
    virtual void shutdown() noexcept = 0;
};
