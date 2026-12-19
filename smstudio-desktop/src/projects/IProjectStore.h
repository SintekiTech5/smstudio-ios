#pragma once

#include "core/IModule.h"

class IProjectStore : public IModule {
public:
    virtual bool createProject(const QString& name, QString* errorMessage) = 0;
    virtual bool openProject(const QString& path, QString* errorMessage) = 0;
    virtual bool saveProject(QString* errorMessage) = 0;
    virtual void closeProject() noexcept = 0;
};
