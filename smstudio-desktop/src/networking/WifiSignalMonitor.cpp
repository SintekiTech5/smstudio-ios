#include "WifiSignalMonitor.h"

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <wlanapi.h>
#endif

WifiSignalMonitor::WifiSignalMonitor(QObject* parent)
    : QObject(parent) {
    m_refreshTimer.setInterval(3000);
    connect(&m_refreshTimer, &QTimer::timeout,
            this, &WifiSignalMonitor::refresh);
    refresh();
    m_refreshTimer.start();
}

bool WifiSignalMonitor::connected() const {
    return m_connected;
}

int WifiSignalMonitor::strengthPercent() const {
    return m_strengthPercent;
}

void WifiSignalMonitor::refresh() {
#ifdef Q_OS_WIN
    HANDLE client = nullptr;
    DWORD negotiatedVersion = 0;
    if (WlanOpenHandle(2, nullptr, &negotiatedVersion, &client) != ERROR_SUCCESS) {
        setSignal(false, -1);
        return;
    }

    PWLAN_INTERFACE_INFO_LIST interfaces = nullptr;
    const DWORD enumResult = WlanEnumInterfaces(client, nullptr, &interfaces);
    if (enumResult != ERROR_SUCCESS || !interfaces) {
        WlanCloseHandle(client, nullptr);
        setSignal(false, -1);
        return;
    }

    bool found = false;
    int strength = -1;
    for (DWORD i = 0; i < interfaces->dwNumberOfItems; ++i) {
        const WLAN_INTERFACE_INFO& interfaceInfo = interfaces->InterfaceInfo[i];
        if (interfaceInfo.isState != wlan_interface_state_connected) {
            continue;
        }

        DWORD dataSize = 0;
        PWLAN_CONNECTION_ATTRIBUTES connection = nullptr;
        const DWORD queryResult = WlanQueryInterface(
            client, &interfaceInfo.InterfaceGuid,
            wlan_intf_opcode_current_connection, nullptr, &dataSize,
            reinterpret_cast<PVOID*>(&connection), nullptr);
        if (queryResult == ERROR_SUCCESS && connection) {
            found = true;
            strength = static_cast<int>(
                connection->wlanAssociationAttributes.wlanSignalQuality);
            WlanFreeMemory(connection);
            break;
        }
    }

    WlanFreeMemory(interfaces);
    WlanCloseHandle(client, nullptr);
    setSignal(found, strength);
#else
    setSignal(false, -1);
#endif
}

void WifiSignalMonitor::setSignal(bool connected, int strengthPercent) {
    const int normalizedStrength = connected
            && strengthPercent >= 0 && strengthPercent <= 100
        ? strengthPercent : -1;
    if (m_connected == connected
        && m_strengthPercent == normalizedStrength) {
        return;
    }
    m_connected = connected;
    m_strengthPercent = normalizedStrength;
    emit signalChanged();
}
