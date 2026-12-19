#pragma once

#include <QByteArray>
#include <QString>

class QrCodeGenerator final {
public:
    [[nodiscard]] static QString pngDataUrl(const QByteArray& payload,
                                            QString* errorMessage = nullptr);
};
