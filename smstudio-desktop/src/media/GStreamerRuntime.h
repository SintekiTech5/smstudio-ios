#pragma once

#include <QString>

class GStreamerRuntime final {
public:
    bool initialize(QString* errorMessage);
    void shutdown() noexcept;
    [[nodiscard]] bool isInitialized() const;

private:
    bool m_initialized = false;
};
