#include "WindowsDisplayManager.h"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QLoggingCategory>
#include <QScreen>
#include <QSet>
#include <QVariantMap>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

#include <algorithm>
#include <cstring>

Q_LOGGING_CATEGORY(displayManagerLog, "smstudio.displays")

namespace {
QVariantMap displayMode(int width, int height, int refreshRate) {
    return {
        {QStringLiteral("width"), width},
        {QStringLiteral("height"), height},
        {QStringLiteral("refreshRate"), refreshRate},
        {QStringLiteral("label"),
         QStringLiteral("%1 × %2 @ %3 Hz").arg(width).arg(height).arg(refreshRate)}
    };
}

#ifdef Q_OS_WIN
QString normalizedDeviceName(QString name) {
    if (!name.startsWith(QStringLiteral("\\\\.\\"))) {
        name.prepend(QStringLiteral("\\\\.\\"));
    }
    return name;
}

QVariantList displayModes(const QString& deviceName) {
    QVariantList modes;
    QSet<QString> seenModes;
    const std::wstring device = normalizedDeviceName(deviceName).toStdWString();
    for (DWORD index = 0;; ++index) {
        DEVMODEW mode{};
        mode.dmSize = sizeof(mode);
        if (!EnumDisplaySettingsExW(device.c_str(), index, &mode, 0)) {
            break;
        }
        if (mode.dmPelsWidth == 0 || mode.dmPelsHeight == 0) {
            continue;
        }

        const int width = static_cast<int>(mode.dmPelsWidth);
        const int height = static_cast<int>(mode.dmPelsHeight);
        const int refreshRate = static_cast<int>(mode.dmDisplayFrequency);
        const QString key = QStringLiteral("%1x%2@%3")
                                .arg(width).arg(height).arg(refreshRate);
        if (!seenModes.contains(key)) {
            seenModes.insert(key);
            modes.append(displayMode(width, height, refreshRate));
        }
    }

    std::sort(modes.begin(), modes.end(), [](const QVariant& left, const QVariant& right) {
        const QVariantMap a = left.toMap();
        const QVariantMap b = right.toMap();
        if (a.value(QStringLiteral("width")).toInt()
            != b.value(QStringLiteral("width")).toInt()) {
            return a.value(QStringLiteral("width")).toInt()
                < b.value(QStringLiteral("width")).toInt();
        }
        if (a.value(QStringLiteral("height")).toInt()
            != b.value(QStringLiteral("height")).toInt()) {
            return a.value(QStringLiteral("height")).toInt()
                < b.value(QStringLiteral("height")).toInt();
        }
        return a.value(QStringLiteral("refreshRate")).toInt()
            < b.value(QStringLiteral("refreshRate")).toInt();
    });
    return modes;
}
#endif
}

WindowsDisplayManager::WindowsDisplayManager(QObject* parent)
    : QObject(parent) {}

QString WindowsDisplayManager::moduleId() const {
    return QStringLiteral("displays");
}

bool WindowsDisplayManager::initialize(QString* errorMessage) {
    Q_UNUSED(errorMessage);
    auto* application = qobject_cast<QGuiApplication*>(QCoreApplication::instance());
    if (application) {
        m_screenAddedConnection = connect(
            application, &QGuiApplication::screenAdded, this,
            [this](QScreen*) { refreshDisplays(); });
        m_screenRemovedConnection = connect(
            application, &QGuiApplication::screenRemoved, this,
            [this](QScreen*) { refreshDisplays(); });
    }
    refreshDisplays();
    qCInfo(displayManagerLog) << "Display manager initialized with"
                              << m_displays.size() << "display(s).";
    return true;
}

void WindowsDisplayManager::shutdown() noexcept {
    restoreDisplayModes();
    for (const QMetaObject::Connection& connection : std::as_const(m_screenConnections)) {
        disconnect(connection);
    }
    m_screenConnections.clear();
    disconnect(m_screenAddedConnection);
    disconnect(m_screenRemovedConnection);
}

QVariantList WindowsDisplayManager::enumerateDisplays() const {
    QVariantList result;
    const QScreen* primaryScreen = QGuiApplication::primaryScreen();
    for (QScreen* screen : QGuiApplication::screens()) {
        const QString id = screen->name();
        const QRect geometry = screen->geometry();
        QVariantList modes;
        int currentWidth = geometry.width();
        int currentHeight = geometry.height();
        int currentRefreshRate = qRound(screen->refreshRate());
        QString friendlyName = screen->model().trimmed();
        const QString manufacturer = screen->manufacturer().trimmed();
        if (!manufacturer.isEmpty() && !friendlyName.isEmpty()) {
            friendlyName.prepend(manufacturer + QLatin1Char(' '));
        }

#ifdef Q_OS_WIN
        const std::wstring device = normalizedDeviceName(id).toStdWString();
        DISPLAY_DEVICEW monitor{};
        monitor.cb = sizeof(monitor);
        if (EnumDisplayDevicesW(device.c_str(), 0, &monitor, 0)
            && monitor.DeviceString[0] != L'\0') {
            friendlyName = QString::fromWCharArray(monitor.DeviceString).trimmed();
        }

        DEVMODEW currentMode{};
        currentMode.dmSize = sizeof(currentMode);
        if (EnumDisplaySettingsExW(device.c_str(), ENUM_CURRENT_SETTINGS,
                                   &currentMode, 0)) {
            currentWidth = static_cast<int>(currentMode.dmPelsWidth);
            currentHeight = static_cast<int>(currentMode.dmPelsHeight);
            currentRefreshRate = static_cast<int>(currentMode.dmDisplayFrequency);
        }
        modes = displayModes(id);
#else
        modes.append(displayMode(currentWidth, currentHeight, currentRefreshRate));
#endif

        if (modes.isEmpty()) {
            modes.append(displayMode(currentWidth, currentHeight, currentRefreshRate));
        }
        if (friendlyName.isEmpty()) {
            friendlyName = id;
        }

        result.append(QVariantMap{
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), friendlyName},
            {QStringLiteral("geometryWidth"), geometry.width()},
            {QStringLiteral("geometryHeight"), geometry.height()},
            {QStringLiteral("x"), geometry.x()},
            {QStringLiteral("y"), geometry.y()},
            {QStringLiteral("primary"), screen == primaryScreen},
            {QStringLiteral("currentWidth"), currentWidth},
            {QStringLiteral("currentHeight"), currentHeight},
            {QStringLiteral("currentRefreshRate"), currentRefreshRate},
            {QStringLiteral("availableModes"), modes}
        });
    }
    return result;
}

QVariantList WindowsDisplayManager::displays() const {
    return m_displays;
}

int WindowsDisplayManager::displayCount() const {
    return m_displays.size();
}

QString WindowsDisplayManager::errorMessage() const {
    return m_errorMessage;
}

QScreen* WindowsDisplayManager::screenForId(const QString& displayId) const {
    for (QScreen* screen : QGuiApplication::screens()) {
        if (screen->name() == displayId) {
            return screen;
        }
    }
    return nullptr;
}

void WindowsDisplayManager::refreshDisplays() {
    for (const QMetaObject::Connection& connection : std::as_const(m_screenConnections)) {
        disconnect(connection);
    }
    m_screenConnections.clear();
    for (QScreen* screen : QGuiApplication::screens()) {
        m_screenConnections.append(connect(
            screen, &QScreen::geometryChanged, this,
            [this](const QRect&) { refreshDisplays(); }));
        m_screenConnections.append(connect(
            screen, &QScreen::availableGeometryChanged, this,
            [this](const QRect&) { refreshDisplays(); }));
        m_screenConnections.append(connect(
            screen, &QScreen::refreshRateChanged, this,
            [this](qreal) { refreshDisplays(); }));
    }
    m_displays = enumerateDisplays();
    emit displaysChanged();
}

bool WindowsDisplayManager::setDisplayMode(const QString& displayId,
                                           int width,
                                           int height,
                                           int refreshRate) {
#ifdef Q_OS_WIN
    const std::wstring device = normalizedDeviceName(displayId).toStdWString();
    bool supported = false;
    for (const QVariant& displayValue : enumerateDisplays()) {
        const QVariantMap display = displayValue.toMap();
        if (display.value(QStringLiteral("id")).toString() != displayId) {
            continue;
        }
        for (const QVariant& modeValue :
             display.value(QStringLiteral("availableModes")).toList()) {
            const QVariantMap mode = modeValue.toMap();
            if (mode.value(QStringLiteral("width")).toInt() == width
                && mode.value(QStringLiteral("height")).toInt() == height
                && mode.value(QStringLiteral("refreshRate")).toInt() == refreshRate) {
                supported = true;
                break;
            }
        }
        break;
    }
    if (!supported) {
        setErrorMessage(QStringLiteral(
            "The selected resolution and refresh rate are not available on this display."));
        return false;
    }

    DEVMODEW requested{};
    requested.dmSize = sizeof(requested);
    requested.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY;
    requested.dmPelsWidth = static_cast<DWORD>(width);
    requested.dmPelsHeight = static_cast<DWORD>(height);
    requested.dmDisplayFrequency = static_cast<DWORD>(refreshRate);
    const LONG testResult =
        ChangeDisplaySettingsExW(device.c_str(), &requested, nullptr,
                                 CDS_TEST | CDS_FULLSCREEN, nullptr);
    if (testResult != DISP_CHANGE_SUCCESSFUL) {
        setErrorMessage(QStringLiteral(
            "Windows rejected the requested display mode (code %1).").arg(testResult));
        return false;
    }

    DEVMODEW original{};
    original.dmSize = sizeof(original);
    const bool needsRestore = !m_originalDisplayModes.contains(displayId);
    if (needsRestore
        && !EnumDisplaySettingsExW(device.c_str(), ENUM_CURRENT_SETTINGS, &original, 0)) {
        setErrorMessage(QStringLiteral("Could not read the current display mode to restore later."));
        return false;
    }

    const LONG applyResult =
        ChangeDisplaySettingsExW(device.c_str(), &requested, nullptr,
                                 CDS_FULLSCREEN, nullptr);
    if (applyResult != DISP_CHANGE_SUCCESSFUL) {
        setErrorMessage(QStringLiteral(
            "Windows could not apply the requested display mode (code %1).").arg(applyResult));
        return false;
    }
    if (needsRestore) {
        m_originalDisplayModes.insert(
            displayId,
            QByteArray(reinterpret_cast<const char*>(&original), sizeof(original)));
    }
    setErrorMessage({});
    refreshDisplays();
    return true;
#else
    Q_UNUSED(displayId);
    Q_UNUSED(width);
    Q_UNUSED(height);
    Q_UNUSED(refreshRate);
    setErrorMessage(QStringLiteral("Display mode changes are only supported on Windows."));
    return false;
#endif
}

void WindowsDisplayManager::restoreDisplayMode(const QString& displayId) {
#ifdef Q_OS_WIN
    const auto it = m_originalDisplayModes.constFind(displayId);
    if (it == m_originalDisplayModes.cend()) {
        return;
    }
    if (it->size() != static_cast<qsizetype>(sizeof(DEVMODEW))) {
        setErrorMessage(QStringLiteral("The saved display mode could not be restored."));
        return;
    }

    DEVMODEW original{};
    std::memcpy(&original, it->constData(), sizeof(original));
    const std::wstring device = normalizedDeviceName(displayId).toStdWString();
    const LONG result =
        ChangeDisplaySettingsExW(device.c_str(), &original, nullptr,
                                 CDS_FULLSCREEN, nullptr);
    if (result != DISP_CHANGE_SUCCESSFUL) {
        setErrorMessage(QStringLiteral(
            "Could not restore the display's previous mode (code %1).").arg(result));
        return;
    }
    m_originalDisplayModes.remove(displayId);
    setErrorMessage({});
    refreshDisplays();
#else
    Q_UNUSED(displayId);
#endif
}

void WindowsDisplayManager::restoreDisplayModes() {
    const QStringList displayIds = m_originalDisplayModes.keys();
    for (const QString& displayId : displayIds) {
        restoreDisplayMode(displayId);
    }
}

void WindowsDisplayManager::setErrorMessage(const QString& message) {
    if (m_errorMessage == message) {
        return;
    }
    m_errorMessage = message;
    emit errorMessageChanged();
    if (!message.isEmpty()) {
        qCWarning(displayManagerLog) << message;
        emit displayError(message);
    }
}
