#pragma once

#include "core/IModule.h"

class IPresentationEngine : public IModule {
public:
    virtual bool startPresentation(QString* errorMessage) = 0;
    virtual void stopPresentation() noexcept = 0;
};
