#include "QrCodeGenerator.h"

#include <QByteArray>
#include <QBuffer>
#include <QImage>
#include <QPainter>
#include <QVector>

namespace {
quint8 multiplyInGaloisField(quint8 left, quint8 right) {
    quint8 product = 0;
    for (int bit = 0; bit < 8; ++bit) {
        if (right & 1) {
            product ^= left;
        }
        const bool highBit = (left & 0x80) != 0;
        left = static_cast<quint8>(left << 1);
        if (highBit) {
            left ^= 0x1d;
        }
        right = static_cast<quint8>(right >> 1);
    }
    return product;
}

QVector<quint8> errorCorrectionCodewords(const QVector<quint8>& data,
                                         int count) {
    QVector<quint8> generator{1};
    quint8 root = 1;
    for (int i = 0; i < count; ++i) {
        QVector<quint8> next(generator.size() + 1, 0);
        for (qsizetype j = 0; j < generator.size(); ++j) {
            next[j] ^= generator[j];
            next[j + 1] ^= multiplyInGaloisField(generator[j], root);
        }
        generator = std::move(next);
        root = multiplyInGaloisField(root, 2);
    }

    QVector<quint8> remainder(count, 0);
    for (quint8 codeword : data) {
        const quint8 factor = codeword ^ remainder[0];
        for (int i = 0; i < count - 1; ++i) {
            remainder[i] = remainder[i + 1];
        }
        remainder[count - 1] = 0;
        for (int i = 0; i < count; ++i) {
            remainder[i] ^= multiplyInGaloisField(generator[i + 1], factor);
        }
    }
    return remainder;
}

void appendBits(QVector<bool>& bits, quint32 value, int bitCount) {
    for (int bit = bitCount - 1; bit >= 0; --bit) {
        bits.append(((value >> bit) & 1U) != 0);
    }
}

void setFunctionModule(QVector<QVector<int>>& modules,
                       int x,
                       int y,
                       bool dark) {
    const int size = modules.size();
    if (x >= 0 && x < size && y >= 0 && y < size) {
        modules[y][x] = dark ? 1 : 0;
    }
}

void drawFinderPattern(QVector<QVector<int>>& modules, int centerX, int centerY) {
    for (int dy = -4; dy <= 4; ++dy) {
        for (int dx = -4; dx <= 4; ++dx) {
            const int distance = qMax(qAbs(dx), qAbs(dy));
            setFunctionModule(modules, centerX + dx, centerY + dy,
                              distance != 2 && distance != 4);
        }
    }
}

void drawAlignmentPattern(QVector<QVector<int>>& modules, int centerX, int centerY) {
    for (int dy = -2; dy <= 2; ++dy) {
        for (int dx = -2; dx <= 2; ++dx) {
            const int distance = qMax(qAbs(dx), qAbs(dy));
            setFunctionModule(modules, centerX + dx, centerY + dy,
                              distance == 0 || distance == 2);
        }
    }
}

QVector<QVector<int>> createMatrix(const QByteArray& payload,
                                   int version,
                                   int dataCodewordCount,
                                   int errorCodewordCount) {
    QVector<quint8> data;
    QVector<bool> bits;
    appendBits(bits, 0x4, 4);
    appendBits(bits, static_cast<quint32>(payload.size()), 8);
    for (unsigned char byte : payload) {
        appendBits(bits, byte, 8);
    }

    const int dataBitCount = dataCodewordCount * 8;
    const int terminatorLength =
        qMin(4, dataBitCount - static_cast<int>(bits.size()));
    appendBits(bits, 0, terminatorLength);
    while (bits.size() % 8 != 0) {
        bits.append(false);
    }
    for (qsizetype i = 0; i < bits.size(); i += 8) {
        quint8 codeword = 0;
        for (int bit = 0; bit < 8; ++bit) {
            codeword = static_cast<quint8>(
                (codeword << 1) | (bits[i + bit] ? 1 : 0));
        }
        data.append(codeword);
    }

    for (quint8 pad = 0xec; data.size() < dataCodewordCount; pad ^= 0xfd) {
        data.append(pad);
    }

    QVector<quint8> codewords = data;
    const QVector<quint8> errorCodewords =
        errorCorrectionCodewords(data, errorCodewordCount);
    codewords.append(errorCodewords);

    const int size = 17 + version * 4;
    QVector<QVector<int>> modules(size, QVector<int>(size, -1));
    drawFinderPattern(modules, 3, 3);
    drawFinderPattern(modules, size - 4, 3);
    drawFinderPattern(modules, 3, size - 4);

    if (version >= 2) {
        drawAlignmentPattern(modules, size - 7, size - 7);
    }

    for (int position = 8; position < size - 8; ++position) {
        const bool dark = position % 2 == 0;
        setFunctionModule(modules, position, 6, dark);
        setFunctionModule(modules, 6, position, dark);
    }

    constexpr int maskPattern = 0;
    const quint16 formatData = static_cast<quint16>((1 << 3) | maskPattern);
    quint16 formatRemainder = static_cast<quint16>(formatData << 10);
    for (int bit = 14; bit >= 10; --bit) {
        if ((formatRemainder & (1U << bit)) != 0) {
            formatRemainder ^=
                static_cast<quint16>(0x537U << (bit - 10));
        }
    }
    const quint16 formatBits =
        static_cast<quint16>(((formatData << 10) | formatRemainder) ^ 0x5412U);
    for (int bit = 0; bit <= 5; ++bit) {
        setFunctionModule(modules, 8, bit,
                          ((formatBits >> bit) & 1U) != 0);
    }
    setFunctionModule(modules, 8, 7, ((formatBits >> 6) & 1U) != 0);
    setFunctionModule(modules, 8, 8, ((formatBits >> 7) & 1U) != 0);
    setFunctionModule(modules, 7, 8, ((formatBits >> 8) & 1U) != 0);
    for (int bit = 9; bit < 15; ++bit) {
        setFunctionModule(modules, 14 - bit, 8,
                          ((formatBits >> bit) & 1U) != 0);
    }
    for (int bit = 0; bit < 8; ++bit) {
        setFunctionModule(modules, size - 1 - bit, 8,
                          ((formatBits >> bit) & 1U) != 0);
    }
    for (int bit = 8; bit < 15; ++bit) {
        setFunctionModule(modules, 8, size - 15 + bit,
                          ((formatBits >> bit) & 1U) != 0);
    }
    setFunctionModule(modules, 8, size - 8, true);

    qsizetype bitIndex = 0;
    int direction = -1;
    for (int right = size - 1; right >= 1; right -= 2) {
        if (right == 6) {
            right = 5;
        }
        for (int vertical = 0; vertical < size; ++vertical) {
            const int y = direction < 0 ? size - 1 - vertical : vertical;
            for (int offset = 0; offset < 2; ++offset) {
                const int x = right - offset;
                if (modules[y][x] >= 0) {
                    continue;
                }
                bool dark = bitIndex < codewords.size() * 8
                    && ((codewords[bitIndex / 8] >> (7 - bitIndex % 8)) & 1U);
                if ((x + y) % 2 == 0) {
                    dark = !dark;
                }
                modules[y][x] = dark ? 1 : 0;
                ++bitIndex;
            }
        }
        direction = -direction;
    }
    return modules;
}

QString matrixToPngDataUrl(const QVector<QVector<int>>& modules) {
    const int size = modules.size();
    const int quietZone = 4;
    constexpr int moduleScale = 8;
    const int imageSize = (size + quietZone * 2) * moduleScale;
    QImage image(imageSize, imageSize, QImage::Format_RGB32);
    image.fill(Qt::white);
    QPainter painter(&image);
    painter.setPen(Qt::NoPen);
    painter.setBrush(Qt::black);
    for (int y = 0; y < size; ++y) {
        for (int x = 0; x < size; ++x) {
            if (modules[y][x] == 1) {
                painter.drawRect((x + quietZone) * moduleScale,
                                 (y + quietZone) * moduleScale,
                                 moduleScale, moduleScale);
            }
        }
    }
    painter.end();

    QByteArray png;
    QBuffer buffer(&png);
    if (!buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG")) {
        return {};
    }
    return QStringLiteral("data:image/png;base64,")
        + QString::fromLatin1(png.toBase64());
}
}

QString QrCodeGenerator::pngDataUrl(const QByteArray& payload, QString* errorMessage) {
    if (payload.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Enter text or a URL before generating a QR code.");
        }
        return {};
    }
    if (payload.size() > 106) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "QR code content is limited to 106 UTF-8 bytes for reliable scanning.");
        }
        return {};
    }

    constexpr int dataCodewords[] = {0, 19, 34, 55, 80, 108};
    constexpr int errorCodewords[] = {0, 7, 10, 15, 20, 26};
    constexpr int maximumPayloadBytes[] = {0, 17, 32, 53, 78, 106};
    int version = 1;
    while (version < 5 && payload.size() > maximumPayloadBytes[version]) {
        ++version;
    }
    const QString dataUrl = matrixToPngDataUrl(
        createMatrix(payload, version, dataCodewords[version],
                     errorCodewords[version]));
    if (dataUrl.isEmpty() && errorMessage) {
        *errorMessage = QStringLiteral("The QR image could not be encoded as PNG.");
    }
    return dataUrl;
}
