#pragma once

#include "core/IModule.h"

class ITransitionEngine : public IModule {
public:
    virtual bool beginTransition(const QString& transitionId,
                                int durationMs,
                                QString* errorMessage) = 0;
    virtual void cancelTransition() noexcept = 0;
};
