#pragma once

#include <QObject>
#include <QTimer>

/// Reports Windows WLAN signal quality as a percentage; strength is unavailable when disconnected.
class WifiSignalMonitor final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY signalChanged)
    Q_PROPERTY(int strengthPercent READ strengthPercent NOTIFY signalChanged)

public:
    explicit WifiSignalMonitor(QObject* parent = nullptr);

    [[nodiscard]] bool connected() const;
    [[nodiscard]] int strengthPercent() const;

signals:
    void signalChanged();

private:
    void refresh();
    void setSignal(bool connected, int strengthPercent);

    QTimer m_refreshTimer;
    bool m_connected = false;
    int m_strengthPercent = -1;
};
