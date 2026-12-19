#pragma once

#include <QDir>
#include <QStandardPaths>
#include <QString>

namespace AppConfig {
inline constexpr auto OrganizationName = "SMSTUDIO";
inline constexpr auto OrganizationDomain = "smstudio.local";
inline constexpr auto ApplicationName = "SMSTUDIO DESKTOP";
inline constexpr auto Version = SMSTUDIO_VERSION;

inline QString dataDirectory() {
    return QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
}

inline QString settingsDatabasePath() {
    return QDir(dataDirectory()).filePath(QStringLiteral("settings.sqlite"));
}

inline QString logFilePath() {
    return QDir(dataDirectory()).filePath(QStringLiteral("logs/desktop.log"));
}
}
