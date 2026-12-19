#pragma once

#include <QString>

class Logging final {
public:
    static bool install(const QString& logFilePath, QString* errorMessage);
    static void shutdown();

private:
    Logging() = delete;
};
