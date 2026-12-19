#include "GraphicsEngine.h"

#include "QrCodeGenerator.h"
#include "settings/SettingsManager.h"

#include <QColor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFont>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QPixmapCache>
#include <QSet>
#include <QTextDocument>
#include <QTextOption>
#include <QUrl>
#include <QUuid>

#include <algorithm>
#include <cmath>
#include <utility>

namespace {
constexpr double Pi = 3.14159265358979323846;

const QStringList CompositionModes{
    QStringLiteral("Camera only"),
    QStringLiteral("Camera with graphics"),
    QStringLiteral("Full-screen background"),
    QStringLiteral("Picture-in-picture"),
    QStringLiteral("Split-screen"),
    QStringLiteral("Full-screen announcement"),
    QStringLiteral("Scripture presentation")
};

const QStringList LayerTypes{
    QStringLiteral("text"),
    QStringLiteral("image"),
    QStringLiteral("background"),
    QStringLiteral("lowerThird"),
    QStringLiteral("announcement"),
    QStringLiteral("bibleVerse"),
    QStringLiteral("ticker"),
    QStringLiteral("alert"),
    QStringLiteral("countdown"),
    QStringLiteral("qrCode"),
    QStringLiteral("shape")
};

const QStringList TemplateBehaviors{
    QStringLiteral("static"), QStringLiteral("ticker"),
    QStringLiteral("date-time"), QStringLiteral("countdown"),
    QStringLiteral("credits"), QStringLiteral("sponsor-rotation"),
    QStringLiteral("slide-rotation"), QStringLiteral("instant-replay"),
    QStringLiteral("audio-visualizer"), QStringLiteral("animated-background")
};

const QStringList LayerAnimations{
    QStringLiteral("None"), QStringLiteral("Fade"), QStringLiteral("Slide"),
    QStringLiteral("Zoom"), QStringLiteral("Dissolve"), QStringLiteral("Bounce"),
    QStringLiteral("Pulse"), QStringLiteral("Rotate")
};

const QStringList ShapeTypes{
    QStringLiteral("circle"), QStringLiteral("square"),
    QStringLiteral("triangle"), QStringLiteral("rectangle"),
    QStringLiteral("horizontal-line"), QStringLiteral("vertical-line"),
    QStringLiteral("vertical-lines"), QStringLiteral("trapezium"),
    QStringLiteral("parallelogram"),
    QStringLiteral("diamond"), QStringLiteral("pentagon"),
    QStringLiteral("hexagon"), QStringLiteral("star"),
    QStringLiteral("arrow")
};

const QStringList EditableProperties{
    QStringLiteral("layerName"), QStringLiteral("content"),
    QStringLiteral("subtitle"), QStringLiteral("x"),
    QStringLiteral("y"), QStringLiteral("width"),
    QStringLiteral("height"), QStringLiteral("rotation"),
    QStringLiteral("cornerRadius"),
    QStringLiteral("shapeType"), QStringLiteral("groupId"),
    QStringLiteral("opacity"), QStringLiteral("fontFamily"),
    QStringLiteral("fontSize"), QStringLiteral("fontWeight"),
    QStringLiteral("fontItalic"), QStringLiteral("underline"),
    QStringLiteral("lineSpacing"),
    QStringLiteral("textColor"), QStringLiteral("backgroundColor"),
    QStringLiteral("borderColor"), QStringLiteral("borderWidth"),
    QStringLiteral("outlineEnabled"),
    QStringLiteral("shadowColor"), QStringLiteral("shadowBlur"),
    QStringLiteral("shadowX"), QStringLiteral("shadowY"),
    QStringLiteral("aspectLocked"),
    QStringLiteral("activeAfterMs"), QStringLiteral("activeDurationMs"),
    QStringLiteral("animationRepeat"), QStringLiteral("animationStartAtMs"),
    QStringLiteral("alignment"), QStringLiteral("entranceAnimation"),
    QStringLiteral("entranceSlideDirection"), QStringLiteral("exitAnimation"),
    QStringLiteral("animationDurationMs"),
    QStringLiteral("tickerSpeed"), QStringLiteral("countdownSeconds"),
    QStringLiteral("templateBehavior"), QStringLiteral("behaviorValue")
};

QString newLayerId() {
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

QVariantMap serializeLayer(const QVariantMap& layer) {
    return layer;
}

bool normalizeBackgroundGradient(const QVariantMap& value, QVariantMap* normalized) {
    if (value.isEmpty() || !value.value(QStringLiteral("enabled"), true).toBool()) {
        *normalized = {};
        return true;
    }

    const QString startColor = value.value(QStringLiteral("startColor")).toString();
    const QString endColor = value.value(QStringLiteral("endColor")).toString();
    const QString orientation = value.value(QStringLiteral("orientation")).toString();
    if (!QColor(startColor).isValid() || !QColor(endColor).isValid()
        || (orientation != QStringLiteral("Horizontal")
            && orientation != QStringLiteral("Vertical"))) {
        return false;
    }
    *normalized = {
        {QStringLiteral("enabled"), true},
        {QStringLiteral("startColor"), startColor},
        {QStringLiteral("endColor"), endColor},
        {QStringLiteral("orientation"), orientation}
    };
    return true;
}

QImage readImageSource(const QString& sourceUrl, QString* errorMessage) {
    if (sourceUrl.startsWith(QStringLiteral("data:"))) {
        const qsizetype separator = sourceUrl.indexOf(QLatin1Char(','));
        if (separator < 0
            || !sourceUrl.left(separator).endsWith(QStringLiteral(";base64"))) {
            if (errorMessage)
                *errorMessage = QStringLiteral("The image data URL is invalid.");
            return {};
        }
        const QByteArray bytes = QByteArray::fromBase64(
            sourceUrl.mid(separator + 1).toLatin1());
        QImage image = QImage::fromData(bytes);
        if (image.isNull() && errorMessage)
            *errorMessage = QStringLiteral("The image data could not be decoded.");
        return image;
    }

    const QUrl url(sourceUrl);
    const QString path = url.isLocalFile() ? url.toLocalFile() : sourceUrl;
    QImageReader reader(path);
    const QSize imageSize = reader.size();
    if (imageSize.isValid()
        && (imageSize.width() > 8192 || imageSize.height() > 8192)) {
        if (errorMessage) {
            *errorMessage = QStringLiteral(
                "Graphic images must be no larger than 8192 × 8192.");
        }
        return {};
    }
    QImage image = reader.read();
    if (image.isNull() && errorMessage)
        *errorMessage = reader.errorString();
    return image;
}

QRect imageContentRect(const QImage& sourceImage, bool trimWhitespace,
                       bool* hasTransparency) {
    if (hasTransparency)
        *hasTransparency = false;
    if (sourceImage.isNull())
        return {};

    const QImage image = sourceImage.convertToFormat(QImage::Format_ARGB32);
    const int imageWidth = image.width();
    const int imageHeight = image.height();
    if (sourceImage.hasAlphaChannel()) {
        int left = imageWidth;
        int top = imageHeight;
        int right = -1;
        int bottom = -1;
        bool containsTransparency = false;
        for (int y = 0; y < imageHeight; ++y) {
            const auto* row = reinterpret_cast<const QRgb*>(image.constScanLine(y));
            for (int x = 0; x < imageWidth; ++x) {
                const int alpha = qAlpha(row[x]);
                containsTransparency = containsTransparency || alpha < 255;
                if (alpha == 0)
                    continue;
                left = std::min(left, x);
                top = std::min(top, y);
                right = std::max(right, x);
                bottom = std::max(bottom, y);
            }
        }
        if (hasTransparency)
            *hasTransparency = containsTransparency;
        if (containsTransparency) {
            if (right < left || bottom < top)
                return {};
            return QRect(QPoint(left, top), QPoint(right, bottom));
        }
    }

    if (!trimWhitespace)
        return QRect(0, 0, imageWidth, imageHeight);

    const int patchSize = std::max(1, std::min(8, std::min(imageWidth, imageHeight) / 100));
    const auto meanCorner = [&image, patchSize](int startX, int startY) {
        qint64 red = 0;
        qint64 green = 0;
        qint64 blue = 0;
        int count = 0;
        for (int y = startY; y < startY + patchSize; ++y) {
            const auto* row = reinterpret_cast<const QRgb*>(image.constScanLine(y));
            for (int x = startX; x < startX + patchSize; ++x) {
                red += qRed(row[x]);
                green += qGreen(row[x]);
                blue += qBlue(row[x]);
                ++count;
            }
        }
        return QColor(static_cast<int>(red / count),
                      static_cast<int>(green / count),
                      static_cast<int>(blue / count));
    };

    const QColor corners[] = {
        meanCorner(0, 0),
        meanCorner(imageWidth - patchSize, 0),
        meanCorner(0, imageHeight - patchSize),
        meanCorner(imageWidth - patchSize, imageHeight - patchSize)
    };
    const QColor background(
        (corners[0].red() + corners[1].red() + corners[2].red() + corners[3].red()) / 4,
        (corners[0].green() + corners[1].green()
         + corners[2].green() + corners[3].green()) / 4,
        (corners[0].blue() + corners[1].blue()
         + corners[2].blue() + corners[3].blue()) / 4);
    for (const QColor& corner : corners) {
        if (std::abs(corner.red() - background.red()) > 24
            || std::abs(corner.green() - background.green()) > 24
            || std::abs(corner.blue() - background.blue()) > 24) {
            return QRect(0, 0, imageWidth, imageHeight);
        }
    }

    int left = imageWidth;
    int top = imageHeight;
    int right = -1;
    int bottom = -1;
    constexpr int backgroundTolerance = 32;
    for (int y = 0; y < imageHeight; ++y) {
        const auto* row = reinterpret_cast<const QRgb*>(image.constScanLine(y));
        for (int x = 0; x < imageWidth; ++x) {
            const QRgb pixel = row[x];
            if (std::abs(qRed(pixel) - background.red()) <= backgroundTolerance
                && std::abs(qGreen(pixel) - background.green()) <= backgroundTolerance
                && std::abs(qBlue(pixel) - background.blue()) <= backgroundTolerance) {
                continue;
            }
            left = std::min(left, x);
            top = std::min(top, y);
            right = std::max(right, x);
            bottom = std::max(bottom, y);
        }
    }
    if (right < left || bottom < top)
        return QRect(0, 0, imageWidth, imageHeight);
    return QRect(QPoint(left, top), QPoint(right, bottom));
}

QPainterPath makeShapePath(const QString& shapeType, const QRectF& rect,
                           double cornerRadius) {
    QPainterPath path;
    if (shapeType == QStringLiteral("circle")) {
        const double side = std::min(rect.width(), rect.height());
        path.addEllipse(QRectF(rect.center().x() - side / 2.0,
                               rect.center().y() - side / 2.0, side, side));
        return path;
    }
    if (shapeType == QStringLiteral("square")) {
        const double side = std::min(rect.width(), rect.height());
        const QRectF square(rect.center().x() - side / 2.0,
                            rect.center().y() - side / 2.0, side, side);
        const double radius = std::min(
            std::max(0.0, cornerRadius) * side, side / 2.0);
        if (radius > 0.0)
            path.addRoundedRect(square, radius, radius);
        else
            path.addRect(square);
        return path;
    }
    if (shapeType == QStringLiteral("rectangle")) {
        const double radius = std::min(
            std::max(0.0, cornerRadius) * std::min(rect.width(), rect.height()),
            std::min(rect.width(), rect.height()) / 2.0);
        if (radius > 0.0)
            path.addRoundedRect(rect, radius, radius);
        else
            path.addRect(rect);
        return path;
    }
    if (shapeType == QStringLiteral("horizontal-line")) {
        path.moveTo(rect.left(), rect.center().y());
        path.lineTo(rect.right(), rect.center().y());
        return path;
    }
    if (shapeType == QStringLiteral("vertical-line")) {
        path.moveTo(rect.center().x(), rect.top());
        path.lineTo(rect.center().x(), rect.bottom());
        return path;
    }
    if (shapeType == QStringLiteral("vertical-lines")) {
        for (int i = 1; i <= 3; ++i) {
            const double x = rect.left() + rect.width() * i / 4.0;
            path.moveTo(x, rect.top());
            path.lineTo(x, rect.bottom());
        }
        return path;
    }
    if (shapeType == QStringLiteral("triangle")) {
        path.moveTo(rect.center().x(), rect.top());
        path.lineTo(rect.right(), rect.bottom());
        path.lineTo(rect.left(), rect.bottom());
    } else if (shapeType == QStringLiteral("trapezium")) {
        path.moveTo(rect.left() + rect.width() * 0.2, rect.top());
        path.lineTo(rect.right() - rect.width() * 0.2, rect.top());
        path.lineTo(rect.right(), rect.bottom());
        path.lineTo(rect.left(), rect.bottom());
    } else if (shapeType == QStringLiteral("parallelogram")) {
        path.moveTo(rect.left() + rect.width() * 0.2, rect.top());
        path.lineTo(rect.right(), rect.top());
        path.lineTo(rect.right() - rect.width() * 0.2, rect.bottom());
        path.lineTo(rect.left(), rect.bottom());
    } else if (shapeType == QStringLiteral("diamond")) {
        path.moveTo(rect.center().x(), rect.top());
        path.lineTo(rect.right(), rect.center().y());
        path.lineTo(rect.center().x(), rect.bottom());
        path.lineTo(rect.left(), rect.center().y());
    } else if (shapeType == QStringLiteral("arrow")) {
        path.moveTo(rect.left(), rect.center().y() - rect.height() * 0.18);
        path.lineTo(rect.right() - rect.width() * 0.28, rect.center().y() - rect.height() * 0.18);
        path.lineTo(rect.right() - rect.width() * 0.28, rect.top());
        path.lineTo(rect.right(), rect.center().y());
        path.lineTo(rect.right() - rect.width() * 0.28, rect.bottom());
        path.lineTo(rect.right() - rect.width() * 0.28, rect.center().y() + rect.height() * 0.18);
        path.lineTo(rect.left(), rect.center().y() + rect.height() * 0.18);
    } else if (shapeType == QStringLiteral("star")) {
        for (int i = 0; i < 10; ++i) {
            const double angle = -Pi / 2.0 + i * Pi / 5.0;
            const double radius = (i % 2 == 0 ? 0.5 : 0.44)
                * std::min(rect.width(), rect.height());
            const QPointF point(rect.center().x() + std::cos(angle) * radius,
                                rect.center().y() + std::sin(angle) * radius);
            if (i == 0)
                path.moveTo(point);
            else
                path.lineTo(point);
        }
    } else {
        const int sides = shapeType == QStringLiteral("pentagon") ? 5 : 6;
        const double radius = std::min(rect.width(), rect.height()) / 2.0;
        for (int i = 0; i < sides; ++i) {
            const double angle = -Pi / 2.0 + i * 2.0 * Pi / sides;
            const QPointF point(rect.center().x() + std::cos(angle) * radius,
                                rect.center().y() + std::sin(angle) * radius);
            if (i == 0)
                path.moveTo(point);
            else
                path.lineTo(point);
        }
    }
    path.closeSubpath();
    return path;
}

QString countdownText(qint64 remainingSeconds) {
    const qint64 hours = remainingSeconds / 3600;
    const qint64 minutes = (remainingSeconds % 3600) / 60;
    const qint64 seconds = remainingSeconds % 60;
    return QStringLiteral("%1:%2:%3")
        .arg(hours, 2, 10, QLatin1Char('0'))
        .arg(minutes, 2, 10, QLatin1Char('0'))
        .arg(seconds, 2, 10, QLatin1Char('0'));
}
}

GraphicsEngine::GraphicsEngine(SettingsManager* settings, QObject* parent)
    : QAbstractListModel(parent),
      m_settings(settings) {
    m_persistenceTimer.setSingleShot(true);
    m_persistenceTimer.setInterval(250);
    connect(&m_persistenceTimer, &QTimer::timeout, this, &GraphicsEngine::persist);
    m_countdownTimer.setInterval(1000);
    connect(&m_countdownTimer, &QTimer::timeout,
            this, &GraphicsEngine::updateCountdowns);
}

QString GraphicsEngine::moduleId() const {
    return QStringLiteral("graphics");
}

int GraphicsEngine::rowCount(const QModelIndex& parent) const {
    return parent.isValid() ? 0 : m_layers.size();
}

QVariant GraphicsEngine::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_layers.size()) {
        return {};
    }
    const QByteArray roleName = roleNames().value(role);
    return roleName.isEmpty() ? QVariant{} : m_layers.at(index.row()).value(
        QString::fromLatin1(roleName));
}

QHash<int, QByteArray> GraphicsEngine::roleNames() const {
    static const QHash<int, QByteArray> roles{
        {LayerIdRole, "layerId"},
        {LayerNameRole, "layerName"},
        {LayerTypeRole, "layerType"},
        {ContentRole, "content"},
        {SubtitleRole, "subtitle"},
        {ImageSourceRole, "imageSource"},
        {ShapeTypeRole, "shapeType"},
        {ImageWidthRole, "imageWidth"},
        {ImageHeightRole, "imageHeight"},
        {CropXRole, "cropX"},
        {CropYRole, "cropY"},
        {CropWidthRole, "cropWidth"},
        {CropHeightRole, "cropHeight"},
        {AspectLockedRole, "aspectLocked"},
        {GroupIdRole, "groupId"},
        {ActiveAfterRole, "activeAfterMs"},
        {ActiveDurationRole, "activeDurationMs"},
        {AnimationRepeatRole, "animationRepeat"},
        {AnimationStartAtRole, "animationStartAtMs"},
        {XRole, "x"},
        {YRole, "y"},
        {WidthRole, "width"},
        {HeightRole, "height"},
        {RotationRole, "rotation"},
        {OpacityRole, "opacity"},
        {VisibleRole, "visible"},
        {LockedRole, "locked"},
        {FontFamilyRole, "fontFamily"},
        {FontSizeRole, "fontSize"},
        {FontWeightRole, "fontWeight"},
        {FontItalicRole, "fontItalic"},
        {UnderlineRole, "underline"},
        {LineSpacingRole, "lineSpacing"},
        {TextColorRole, "textColor"},
        {BackgroundColorRole, "backgroundColor"},
        {BorderColorRole, "borderColor"},
        {BorderWidthRole, "borderWidth"},
        {OutlineEnabledRole, "outlineEnabled"},
        {ShadowColorRole, "shadowColor"},
        {ShadowBlurRole, "shadowBlur"},
        {ShadowXRole, "shadowX"},
        {ShadowYRole, "shadowY"},
        {AlignmentRole, "alignment"},
        {EntranceAnimationRole, "entranceAnimation"},
        {EntranceSlideDirectionRole, "entranceSlideDirection"},
        {ExitAnimationRole, "exitAnimation"},
        {AnimationDurationRole, "animationDurationMs"},
        {TickerSpeedRole, "tickerSpeed"},
        {CountdownSecondsRole, "countdownSeconds"},
        {CountdownEndsAtRole, "countdownEndsAt"},
        {TemplateBehaviorRole, "templateBehavior"},
        {BehaviorValueRole, "behaviorValue"}
    };
    return roles;
}

QString GraphicsEngine::compositionMode() const {
    return m_compositionMode;
}

QString GraphicsEngine::backgroundColor() const {
    return m_backgroundColor;
}

QVariantMap GraphicsEngine::backgroundGradient() const {
    return m_backgroundGradient;
}

int GraphicsEngine::layerCount() const {
    return m_layers.size();
}

bool GraphicsEngine::canUndo() const {
    return !m_undoStack.isEmpty();
}

bool GraphicsEngine::canRedo() const {
    return !m_redoStack.isEmpty();
}

QStringList GraphicsEngine::templateNames() const {
    QStringList names{
        QStringLiteral("Speaker strap"),
        QStringLiteral("Event title"),
        QStringLiteral("Announcement"),
        QStringLiteral("Bible verse"),
        QStringLiteral("Alert ticker"),
        QStringLiteral("Countdown"),
        QStringLiteral("QR code"),
        QStringLiteral("Full-screen background")
    };
    for (const QVariant& value : m_savedTemplates) {
        const QString name = value.toMap().value(QStringLiteral("name")).toString();
        if (!name.isEmpty() && !names.contains(name)) {
            names.append(name);
        }
    }
    return names;
}

QString GraphicsEngine::errorMessage() const {
    return m_errorMessage;
}

quint64 GraphicsEngine::cacheGeneration() const {
    return m_cacheGeneration;
}

bool GraphicsEngine::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (!m_settings) {
        const QString message = QStringLiteral("Graphics engine has no settings store.");
        if (errorMessage) {
            *errorMessage = message;
        }
        setErrorMessage(message);
        return false;
    }

    const QString mode = m_settings->value(
        QStringLiteral("graphics/compositionMode"),
        m_compositionMode).toString();
    if (CompositionModes.contains(mode)) {
        m_compositionMode = mode;
    }
    const QString color = m_settings->value(
        QStringLiteral("graphics/backgroundColor"),
        m_backgroundColor).toString();
    if (QColor(color).isValid()) {
        m_backgroundColor = color;
    }
    const QString gradientJson = m_settings->value(
        QStringLiteral("graphics/backgroundGradient"), QString()).toString();
    if (!gradientJson.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(
            gradientJson.toUtf8(), &parseError);
        QVariantMap gradient;
        if (parseError.error != QJsonParseError::NoError || !document.isObject()
            || !normalizeBackgroundGradient(document.object().toVariantMap(), &gradient)) {
            const QString message = QStringLiteral(
                "Saved graphics background gradient could not be parsed.");
            if (errorMessage) {
                *errorMessage = message;
            }
            setErrorMessage(message);
            return false;
        }
        m_backgroundGradient = gradient;
    }

    const QString layersJson = m_settings->value(
        QStringLiteral("graphics/layers"), QString()).toString();
    if (!layersJson.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(
            layersJson.toUtf8(), &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
            const QString message = QStringLiteral(
                "Saved graphics layers could not be parsed: %1").arg(parseError.errorString());
            if (errorMessage) {
                *errorMessage = message;
            }
            setErrorMessage(message);
            return false;
        }
        QSet<QString> layerIds;
        for (const QJsonValue& value : document.array()) {
            if (!value.isObject()) {
                const QString message =
                    QStringLiteral("A saved graphics layer is not a JSON object.");
                if (errorMessage) {
                    *errorMessage = message;
                }
                setErrorMessage(message);
                return false;
            }
            const QVariantMap layer =
                normalizeLayer(value.toObject().toVariantMap());
            const QString layerId = layer.value(QStringLiteral("layerId")).toString();
            if (layer.isEmpty() || layerId.isEmpty() || layerIds.contains(layerId)) {
                const QString message =
                    QStringLiteral("Saved graphics layers contain an invalid or duplicate layer.");
                if (errorMessage) {
                    *errorMessage = message;
                }
                setErrorMessage(message);
                return false;
            }
            layerIds.insert(layerId);
            m_layers.append(layer);
        }
    }

    const QString templatesJson = m_settings->value(
        QStringLiteral("graphics/templates"), QString()).toString();
    if (!templatesJson.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(
            templatesJson.toUtf8(), &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
            const QString message = QStringLiteral(
                "Saved graphic templates could not be parsed: %1")
                                        .arg(parseError.errorString());
            if (errorMessage) {
                *errorMessage = message;
            }
            setErrorMessage(message);
            return false;
        }
        m_savedTemplates = document.array().toVariantList();
        for (const QVariant& savedValue : m_savedTemplates) {
            const QVariantMap saved = savedValue.toMap();
            if (saved.value(QStringLiteral("name")).toString().trimmed().isEmpty()
                || normalizeLayer(saved.value(QStringLiteral("layer")).toMap()).isEmpty()) {
                const QString message =
                    QStringLiteral("Saved graphic templates contain an invalid entry.");
                if (errorMessage) {
                    *errorMessage = message;
                }
                setErrorMessage(message);
                return false;
            }
        }
    }

    m_initialized = true;
    if (!m_layers.isEmpty()) {
        m_countdownTimer.start();
    }
    emit layerCountChanged();
    emit compositionModeChanged();
    emit templatesChanged();
    return true;
}

void GraphicsEngine::shutdown() noexcept {
    m_persistenceTimer.stop();
    m_countdownTimer.stop();
    if (m_initialized) {
        persist();
    }
    m_initialized = false;
}

QVariantMap GraphicsEngine::layerAt(int index) const {
    return index >= 0 && index < m_layers.size() ? m_layers.at(index) : QVariantMap{};
}

QVariantMap GraphicsEngine::layerById(const QString& layerId) const {
    const int index = indexOfLayer(layerId);
    return index >= 0 ? m_layers.at(index) : QVariantMap{};
}

QVariantMap GraphicsEngine::sceneSnapshot() const {
    QVariantList layers;
    layers.reserve(m_layers.size());
    for (const QVariantMap& layer : m_layers) {
        layers.append(layer);
    }
    return {
        {QStringLiteral("layers"), layers},
        {QStringLiteral("compositionMode"), m_compositionMode},
        {QStringLiteral("backgroundColor"), m_backgroundColor},
        {QStringLiteral("backgroundGradient"), m_backgroundGradient}
    };
}

bool GraphicsEngine::restoreSceneSnapshot(const QVariantMap& snapshotValue) {
    const QString mode = snapshotValue.value(
        QStringLiteral("compositionMode")).toString();
    const QString colorValue = snapshotValue.value(
        QStringLiteral("backgroundColor")).toString();
    QVariantMap backgroundGradient;
    if (!normalizeBackgroundGradient(
            snapshotValue.value(QStringLiteral("backgroundGradient")).toMap(),
            &backgroundGradient)) {
        setErrorMessage(QStringLiteral("The selected scene has an invalid background gradient."));
        return false;
    }
    const QVariantList layers = snapshotValue.value(
        QStringLiteral("layers")).toList();
    if (!CompositionModes.contains(mode) || !QColor(colorValue).isValid()) {
        setErrorMessage(QStringLiteral("The selected scene has invalid graphics settings."));
        return false;
    }

    QVector<QVariantMap> normalizedLayers;
    QSet<QString> layerIds;
    normalizedLayers.reserve(layers.size());
    for (const QVariant& value : layers) {
        if (!value.canConvert<QVariantMap>()) {
            setErrorMessage(QStringLiteral("The selected scene contains an invalid graphics layer."));
            return false;
        }
        const QVariantMap layer = normalizeLayer(value.toMap());
        const QString layerId = layer.value(QStringLiteral("layerId")).toString();
        if (layer.isEmpty() || layerId.isEmpty() || layerIds.contains(layerId)) {
            setErrorMessage(QStringLiteral("The selected scene contains an invalid or duplicate graphics layer."));
            return false;
        }
        layerIds.insert(layerId);
        normalizedLayers.append(layer);
    }

    saveSnapshot();
    restoreSnapshot({normalizedLayers, mode, colorValue, backgroundGradient});
    setErrorMessage({});
    return true;
}

QVariantList GraphicsEngine::savedTemplates() const {
    return m_savedTemplates;
}

bool GraphicsEngine::restoreSavedTemplates(const QVariantList& templates) {
    QVariantList normalized;
    QSet<QString> names;
    for (const QVariant& value : templates) {
        const QVariantMap entry = value.toMap();
        const QString name = entry.value(QStringLiteral("name")).toString().trimmed();
        const QVariantMap layer = normalizeLayer(
            entry.value(QStringLiteral("layer")).toMap());
        if (name.isEmpty() || name.size() > 80 || layer.isEmpty()
            || names.contains(name)) {
            setErrorMessage(QStringLiteral("The project contains an invalid graphic template."));
            return false;
        }
        names.insert(name);
        normalized.append(QVariantMap{
            {QStringLiteral("name"), name},
            {QStringLiteral("layer"), layer}
        });
    }
    m_savedTemplates = normalized;
    schedulePersistence();
    emit templatesChanged();
    setErrorMessage({});
    return true;
}

QVariantMap GraphicsEngine::addLayer(const QString& layerType) {
    if (!LayerTypes.contains(layerType)) {
        const QString message = QStringLiteral("Unsupported graphics layer type: %1")
                                    .arg(layerType);
        setErrorMessage(message);
        return {};
    }
    QVariantMap layer = makeLayer(layerType);
    if (layerType == QStringLiteral("qrCode")) {
        layer.insert(QStringLiteral("content"), QStringLiteral("https://smstudio.local"));
        layer.insert(QStringLiteral("imageSource"),
                     QrCodeGenerator::pngDataUrl(
                         layer.value(QStringLiteral("content")).toString().toUtf8()));
    }

    saveSnapshot();
    const int insertionIndex = m_layers.size();
    beginInsertRows({}, insertionIndex, insertionIndex);
    m_layers.append(layer);
    endInsertRows();
    emit layerCountChanged();
    schedulePersistence();
    m_countdownTimer.start();
    setErrorMessage({});
    return layer;
}

QVariantMap GraphicsEngine::addImageLayer(const QString& sourceUrl) {
    const QUrl url(sourceUrl);
    const QString localPath = url.isLocalFile() ? url.toLocalFile() : sourceUrl;
    if (localPath.isEmpty() || !QFileInfo::exists(localPath)) {
        setErrorMessage(QStringLiteral("The selected graphic file could not be found."));
        return {};
    }

    QImageReader reader(localPath);
    if (!reader.canRead()) {
        setErrorMessage(QStringLiteral("The selected file is not a supported image: %1")
                            .arg(reader.errorString()));
        return {};
    }
    const QSize imageSize = reader.size();
    if (imageSize.isValid() && (imageSize.width() > 8192 || imageSize.height() > 8192)) {
        setErrorMessage(QStringLiteral("Graphic images must be no larger than 8192 × 8192."));
        return {};
    }
    const QImage sourceImage = reader.read();
    if (sourceImage.isNull()) {
        setErrorMessage(QStringLiteral("The selected image could not be decoded: %1")
                            .arg(reader.errorString()));
        return {};
    }

    const QFileInfo databaseInfo(m_settings->databasePath());
    const QString assetDirectoryPath = QDir(databaseInfo.absolutePath())
                                           .filePath(QStringLiteral("graphics/assets"));
    if (!QDir().mkpath(assetDirectoryPath)) {
        setErrorMessage(QStringLiteral("The graphics asset directory could not be created."));
        return {};
    }
    const QString extension = QFileInfo(localPath).suffix().toLower();
    const QString assetPath = QDir(assetDirectoryPath).filePath(
        newLayerId() + QLatin1Char('.') + extension);
    if (!QFile::copy(localPath, assetPath)) {
        setErrorMessage(QStringLiteral("The selected graphic could not be copied into the library."));
        return {};
    }

    QVariantMap layer = makeLayer(QStringLiteral("image"));
    layer.insert(QStringLiteral("layerName"), QFileInfo(localPath).completeBaseName());
    layer.insert(QStringLiteral("imageSource"),
                 QUrl::fromLocalFile(assetPath).toString());
    QRect contentRect = imageContentRect(sourceImage, false, nullptr);
    if (contentRect.isEmpty())
        contentRect = sourceImage.rect();
    const double contentAspect = static_cast<double>(contentRect.width())
        / contentRect.height();
    double layerWidth = 0.35;
    double layerHeight = 0.35;
    if (contentAspect >= 1.0)
        layerHeight = layerWidth / contentAspect;
    else
        layerWidth = layerHeight * contentAspect;
    layer.insert(QStringLiteral("width"), layerWidth);
    layer.insert(QStringLiteral("height"), layerHeight);
    layer.insert(QStringLiteral("imageWidth"), sourceImage.width());
    layer.insert(QStringLiteral("imageHeight"), sourceImage.height());
    layer.insert(QStringLiteral("cropX"),
                 static_cast<double>(contentRect.x()) / sourceImage.width());
    layer.insert(QStringLiteral("cropY"),
                 static_cast<double>(contentRect.y()) / sourceImage.height());
    layer.insert(QStringLiteral("cropWidth"),
                 static_cast<double>(contentRect.width()) / sourceImage.width());
    layer.insert(QStringLiteral("cropHeight"),
                 static_cast<double>(contentRect.height()) / sourceImage.height());
    saveSnapshot();
    const int insertionIndex = m_layers.size();
    beginInsertRows({}, insertionIndex, insertionIndex);
    m_layers.append(layer);
    endInsertRows();
    emit layerCountChanged();
    schedulePersistence();
    setErrorMessage({});
    return layer;
}

QVariantMap GraphicsEngine::imageContentBounds(const QString& sourceUrl,
                                               bool trimWhitespace) const {
    QString error;
    const QImage image = readImageSource(sourceUrl, &error);
    if (image.isNull()) {
        return {
            {QStringLiteral("valid"), false},
            {QStringLiteral("error"), error.isEmpty()
                 ? QStringLiteral("The image could not be decoded.") : error}
        };
    }

    bool hasTransparency = false;
    const QRect bounds = imageContentRect(image, trimWhitespace, &hasTransparency);
    if (bounds.isEmpty()) {
        return {
            {QStringLiteral("valid"), false},
            {QStringLiteral("error"), QStringLiteral("The image has no visible pixels.")},
            {QStringLiteral("hasTransparency"), hasTransparency},
            {QStringLiteral("imageWidth"), image.width()},
            {QStringLiteral("imageHeight"), image.height()}
        };
    }

    return {
        {QStringLiteral("valid"), true},
        {QStringLiteral("hasTransparency"), hasTransparency},
        {QStringLiteral("imageWidth"), image.width()},
        {QStringLiteral("imageHeight"), image.height()},
        {QStringLiteral("cropX"), static_cast<double>(bounds.x()) / image.width()},
        {QStringLiteral("cropY"), static_cast<double>(bounds.y()) / image.height()},
        {QStringLiteral("cropWidth"), static_cast<double>(bounds.width()) / image.width()},
        {QStringLiteral("cropHeight"), static_cast<double>(bounds.height()) / image.height()}
    };
}

bool GraphicsEngine::setImageCrop(const QString& layerId, double x, double y,
                                  double width, double height) {
    const int index = indexOfLayer(layerId);
    if (index < 0) {
        setErrorMessage(QStringLiteral("The selected graphics layer no longer exists."));
        return false;
    }
    QVariantMap layer = m_layers.at(index);
    if (layer.value(QStringLiteral("layerType")).toString() != QStringLiteral("image")) {
        setErrorMessage(QStringLiteral("Cropping is available for image layers only."));
        return false;
    }
    if (layer.value(QStringLiteral("locked")).toBool()) {
        setErrorMessage(QStringLiteral("Unlock this graphics layer before editing it."));
        return false;
    }
    if (!std::isfinite(x) || !std::isfinite(y)
        || !std::isfinite(width) || !std::isfinite(height)
        || x < 0.0 || y < 0.0 || width <= 0.0 || height <= 0.0
        || x + width > 1.0 || y + height > 1.0) {
        setErrorMessage(QStringLiteral("Image crop bounds must remain inside the source image."));
        return false;
    }

    const QVariantMap crop{
        {QStringLiteral("cropX"), x},
        {QStringLiteral("cropY"), y},
        {QStringLiteral("cropWidth"), width},
        {QStringLiteral("cropHeight"), height}
    };
    bool unchanged = true;
    for (auto it = crop.cbegin(); it != crop.cend(); ++it) {
        unchanged = unchanged && layer.value(it.key()).toDouble() == it.value().toDouble();
    }
    if (unchanged)
        return true;

    saveSnapshot();
    for (auto it = crop.cbegin(); it != crop.cend(); ++it)
        layer.insert(it.key(), it.value());
    m_layers[index] = layer;
    const QModelIndex modelIndex = createIndex(index, 0);
    emit dataChanged(modelIndex, modelIndex);
    emit layerPropertiesChanged(layerId);
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::setLayerProperty(const QString& layerId,
                                     const QString& property,
                                     const QVariant& value) {
    const int index = indexOfLayer(layerId);
    if (index < 0) {
        setErrorMessage(QStringLiteral("The selected graphics layer no longer exists."));
        return false;
    }
    if (!EditableProperties.contains(property)) {
        setErrorMessage(QStringLiteral("This graphics layer property cannot be edited."));
        return false;
    }

    QVariantMap layer = m_layers.at(index);
    if (layer.value(QStringLiteral("locked")).toBool()) {
        setErrorMessage(QStringLiteral("Unlock this graphics layer before editing it."));
        return false;
    }
    if (property == QStringLiteral("cornerRadius")
        && layer.value(QStringLiteral("layerType")).toString()
            != QStringLiteral("shape")) {
        setErrorMessage(QStringLiteral("Corner radius is available for shape layers only."));
        return false;
    }

    QVariant normalizedValue = value;
    if (property == QStringLiteral("layerName")
        || property == QStringLiteral("content")
        || property == QStringLiteral("subtitle")
        || property == QStringLiteral("fontFamily")
        || property == QStringLiteral("shapeType")
        || property == QStringLiteral("groupId")) {
        const QString text = value.toString().trimmed();
        if (property == QStringLiteral("fontFamily") && text.isEmpty()) {
            setErrorMessage(QStringLiteral("Font family cannot be empty."));
            return false;
        }
        if (property == QStringLiteral("shapeType")
            && (layer.value(QStringLiteral("layerType")).toString()
                    != QStringLiteral("shape")
                || !ShapeTypes.contains(text))) {
            setErrorMessage(QStringLiteral("Choose a supported shape type."));
            return false;
        }
        if (property == QStringLiteral("groupId") && text.size() > 64) {
            setErrorMessage(QStringLiteral("Group identifiers cannot exceed 64 characters."));
            return false;
        }
        if (text.size() > 2048) {
            setErrorMessage(QStringLiteral("Graphic text exceeds the 2048 character limit."));
            return false;
        }
        normalizedValue = text;
    } else if (property == QStringLiteral("textColor")
               || property == QStringLiteral("backgroundColor")
               || property == QStringLiteral("borderColor")
               || property == QStringLiteral("shadowColor")) {
        const QString color = value.toString();
        if (!QColor(color).isValid()) {
            setErrorMessage(QStringLiteral("Enter a valid colour value such as #FFFFFFFF."));
            return false;
        }
        normalizedValue = color;
    } else if (property == QStringLiteral("alignment")) {
        const QString alignment = value.toString();
        if (alignment != QStringLiteral("Left")
            && alignment != QStringLiteral("Center")
            && alignment != QStringLiteral("Right")
            && alignment != QStringLiteral("Justify")) {
            setErrorMessage(
                QStringLiteral("Text alignment must be Left, Center, Right, or Justify."));
            return false;
        }
        normalizedValue = alignment;
    } else if (property == QStringLiteral("fontItalic")
               || property == QStringLiteral("underline")
               || property == QStringLiteral("aspectLocked")
               || property == QStringLiteral("animationRepeat")
               || property == QStringLiteral("outlineEnabled")) {
        if (property == QStringLiteral("aspectLocked")
            && layer.value(QStringLiteral("layerType")).toString()
                != QStringLiteral("image")
            && layer.value(QStringLiteral("layerType")).toString()
                != QStringLiteral("shape")) {
            setErrorMessage(QStringLiteral("Aspect locking is available for image and shape layers."));
            return false;
        }
        if (property == QStringLiteral("outlineEnabled")
            && layer.value(QStringLiteral("layerType")).toString()
                != QStringLiteral("shape")) {
            setErrorMessage(QStringLiteral("Outline visibility is available for shape layers."));
            return false;
        }
        normalizedValue = value.toBool();
    } else if (property == QStringLiteral("entranceAnimation")
               || property == QStringLiteral("exitAnimation")) {
        const QString animation = value.toString();
        if (!LayerAnimations.contains(animation)) {
            setErrorMessage(QStringLiteral("Choose a supported layer animation."));
            return false;
        }
        normalizedValue = animation;
    } else if (property == QStringLiteral("entranceSlideDirection")) {
        const QString direction = value.toString();
        if (direction != QStringLiteral("Left")
            && direction != QStringLiteral("Right")
            && direction != QStringLiteral("Top")
            && direction != QStringLiteral("Bottom")) {
            setErrorMessage(QStringLiteral("Choose a supported slide-in direction."));
            return false;
        }
        normalizedValue = direction;
    } else if (property == QStringLiteral("templateBehavior")) {
        const QString behavior = value.toString();
        if (!TemplateBehaviors.contains(behavior)) {
            setErrorMessage(QStringLiteral("Choose a supported template behavior."));
            return false;
        }
        normalizedValue = behavior;
    } else if (property == QStringLiteral("behaviorValue")) {
        const QString behaviorValue = value.toString();
        if (behaviorValue.size() > 4096) {
            setErrorMessage(QStringLiteral("Template behavior settings are too long."));
            return false;
        }
        normalizedValue = behaviorValue;
    } else {
        bool converted = false;
        const double number = value.toDouble(&converted);
        if (!converted || !std::isfinite(number)) {
            setErrorMessage(QStringLiteral("Enter a valid numeric graphics property."));
            return false;
        }
        double minimum = 0.0;
        double maximum = 1.0;
        if (property == QStringLiteral("x") || property == QStringLiteral("y")) {
            minimum = -1.0;
            maximum = 2.0;
        } else if (property == QStringLiteral("width")
                   || property == QStringLiteral("height")) {
            minimum = 0.01;
            maximum = 2.0;
        } else if (property == QStringLiteral("rotation")) {
            minimum = -360.0;
            maximum = 360.0;
        } else if (property == QStringLiteral("cornerRadius")) {
            maximum = 0.5;
        } else if (property == QStringLiteral("fontSize")) {
            minimum = 1.0;
            maximum = 300.0;
        } else if (property == QStringLiteral("fontWeight")) {
            minimum = 0.0;
            maximum = 99.0;
        } else if (property == QStringLiteral("borderWidth")) {
            minimum = 0.0;
            maximum = 50.0;
        } else if (property == QStringLiteral("shadowBlur")) {
            minimum = 0.0;
            maximum = 1.0;
        } else if (property == QStringLiteral("lineSpacing")) {
            minimum = 0.8;
            maximum = 2.0;
        } else if (property == QStringLiteral("shadowX")
                   || property == QStringLiteral("shadowY")) {
            minimum = -100.0;
            maximum = 100.0;
        } else if (property == QStringLiteral("animationDurationMs")) {
            minimum = 0.0;
            maximum = 10000.0;
        } else if (property == QStringLiteral("tickerSpeed")) {
            minimum = 10.0;
            maximum = 1000.0;
        } else if (property == QStringLiteral("countdownSeconds")) {
            minimum = 1.0;
            maximum = 604800.0;
        } else if (property == QStringLiteral("activeAfterMs")) {
            maximum = 3600000.0;
        } else if (property == QStringLiteral("activeDurationMs")) {
            maximum = 3600000.0;
        } else if (property == QStringLiteral("animationStartAtMs")) {
            maximum = 9000000000000.0;
        }
        if (number < minimum || number > maximum) {
            setErrorMessage(QStringLiteral("%1 must be between %2 and %3.")
                                .arg(property).arg(minimum).arg(maximum));
            return false;
        }
        normalizedValue = property == QStringLiteral("fontWeight")
                || property == QStringLiteral("animationDurationMs")
                || property == QStringLiteral("countdownSeconds")
                || property == QStringLiteral("activeAfterMs")
                || property == QStringLiteral("activeDurationMs")
            ? QVariant(static_cast<int>(number))
            : property == QStringLiteral("animationStartAtMs")
                ? QVariant::fromValue(static_cast<qint64>(number))
                : QVariant(number);
    }

    const bool shapeBorderWidthChanged = property == QStringLiteral("borderWidth")
        && layer.value(QStringLiteral("layerType")).toString()
            == QStringLiteral("shape");
    const bool outlineEnabledByWidth = normalizedValue.toDouble() > 0.0;
    if (layer.value(property) == normalizedValue
        && (!shapeBorderWidthChanged
            || layer.value(QStringLiteral("outlineEnabled")).toBool()
                == outlineEnabledByWidth)) {
        return true;
    }
    if (layer.value(QStringLiteral("layerType")).toString() == QStringLiteral("qrCode")
        && property == QStringLiteral("content")) {
        QString qrError;
        const QString qrSource = QrCodeGenerator::pngDataUrl(
            normalizedValue.toString().toUtf8(), &qrError);
        if (qrSource.isEmpty()) {
            setErrorMessage(qrError);
            return false;
        }
        layer.insert(QStringLiteral("imageSource"), qrSource);
    }
    if (property == QStringLiteral("countdownSeconds")) {
        layer.insert(QStringLiteral("countdownEndsAt"),
                     QDateTime::currentSecsSinceEpoch() + normalizedValue.toLongLong());
        layer.insert(QStringLiteral("content"),
                     countdownText(normalizedValue.toLongLong()));
    }

    saveSnapshot();
    layer.insert(property, normalizedValue);
    if (shapeBorderWidthChanged) {
        layer.insert(QStringLiteral("outlineEnabled"), outlineEnabledByWidth);
    }
    m_layers[index] = layer;
    const QModelIndex modelIndex = createIndex(index, 0);
    emit dataChanged(modelIndex, modelIndex);
    emit layerPropertiesChanged(layerId);
    if (property == QStringLiteral("content")
        || property == QStringLiteral("countdownSeconds")) {
        m_countdownTimer.start();
    }
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::setLayerVisibility(const QString& layerId, bool visible) {
    const int index = indexOfLayer(layerId);
    if (index < 0) {
        setErrorMessage(QStringLiteral("The selected graphics layer no longer exists."));
        return false;
    }
    if (m_layers.at(index).value(QStringLiteral("visible")).toBool() == visible) {
        return true;
    }
    saveSnapshot();
    m_layers[index].insert(QStringLiteral("visible"), visible);
    const QModelIndex modelIndex = createIndex(index, 0);
    emit dataChanged(modelIndex, modelIndex, {VisibleRole});
    emit layerPropertiesChanged(layerId);
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::setLayerLocked(const QString& layerId, bool locked) {
    const int index = indexOfLayer(layerId);
    if (index < 0) {
        setErrorMessage(QStringLiteral("The selected graphics layer no longer exists."));
        return false;
    }
    if (m_layers.at(index).value(QStringLiteral("locked")).toBool() == locked) {
        return true;
    }
    saveSnapshot();
    m_layers[index].insert(QStringLiteral("locked"), locked);
    const QModelIndex modelIndex = createIndex(index, 0);
    emit dataChanged(modelIndex, modelIndex, {LockedRole});
    emit layerPropertiesChanged(layerId);
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::removeLayer(const QString& layerId) {
    const int index = indexOfLayer(layerId);
    if (index < 0) {
        setErrorMessage(QStringLiteral("The selected graphics layer no longer exists."));
        return false;
    }
    if (m_layers.at(index).value(QStringLiteral("locked")).toBool()) {
        setErrorMessage(QStringLiteral("Unlock this graphics layer before deleting it."));
        return false;
    }
    saveSnapshot();
    beginRemoveRows({}, index, index);
    m_layers.removeAt(index);
    endRemoveRows();
    emit layerCountChanged();
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::moveLayer(int fromIndex, int toIndex) {
    if (fromIndex < 0 || fromIndex >= m_layers.size()
        || toIndex < 0 || toIndex >= m_layers.size()) {
        setErrorMessage(QStringLiteral("The requested layer order is invalid."));
        return false;
    }
    if (fromIndex == toIndex) {
        return true;
    }
    if (m_layers.at(fromIndex).value(QStringLiteral("locked")).toBool()) {
        setErrorMessage(QStringLiteral("Unlock this graphics layer before moving it."));
        return false;
    }
    const int destination = toIndex > fromIndex ? toIndex + 1 : toIndex;
    saveSnapshot();
    if (!beginMoveRows({}, fromIndex, fromIndex, {}, destination)) {
        setErrorMessage(QStringLiteral("The graphics layer could not be reordered."));
        return false;
    }
    m_layers.move(fromIndex, toIndex);
    endMoveRows();
    emit layerPropertiesChanged(m_layers.at(toIndex)
                                     .value(QStringLiteral("layerId")).toString());
    schedulePersistence();
    setErrorMessage({});
    return true;
}

QVariantMap GraphicsEngine::applyTemplate(const QString& name) {
    QVariantMap layer = builtInTemplate(name);
    if (layer.isEmpty()) {
        for (const QVariant& item : m_savedTemplates) {
            const QVariantMap saved = item.toMap();
            if (saved.value(QStringLiteral("name")).toString() == name) {
                layer = saved.value(QStringLiteral("layer")).toMap();
                break;
            }
        }
    }
    if (layer.isEmpty()) {
        setErrorMessage(QStringLiteral("The selected graphic template does not exist."));
        return {};
    }

    layer.insert(QStringLiteral("layerId"), newLayerId());
    layer.insert(QStringLiteral("visible"), true);
    layer.insert(QStringLiteral("locked"), false);
    if (layer.value(QStringLiteral("layerType")).toString()
        == QStringLiteral("countdown")) {
        const int seconds = layer.value(QStringLiteral("countdownSeconds"), 60).toInt();
        layer.insert(QStringLiteral("countdownEndsAt"),
                     QDateTime::currentSecsSinceEpoch() + seconds);
        layer.insert(QStringLiteral("content"), countdownText(seconds));
    } else if (layer.value(QStringLiteral("layerType")).toString()
               == QStringLiteral("qrCode")) {
        QString qrError;
        const QString qrSource = QrCodeGenerator::pngDataUrl(
            layer.value(QStringLiteral("content")).toString().toUtf8(), &qrError);
        if (qrSource.isEmpty()) {
            setErrorMessage(qrError);
            return {};
        }
        layer.insert(QStringLiteral("imageSource"), qrSource);
    }
    layer = normalizeLayer(layer);
    saveSnapshot();
    const int insertionIndex = m_layers.size();
    beginInsertRows({}, insertionIndex, insertionIndex);
    m_layers.append(layer);
    endInsertRows();
    emit layerCountChanged();
    schedulePersistence();
    m_countdownTimer.start();
    setErrorMessage({});
    return layer;
}

bool GraphicsEngine::saveTemplate(const QString& name, const QString& layerId) {
    const QString cleanName = name.trimmed();
    const int layerIndex = indexOfLayer(layerId);
    if (cleanName.isEmpty() || cleanName.size() > 80 || layerIndex < 0) {
        setErrorMessage(QStringLiteral("Provide a template name and select an existing layer."));
        return false;
    }
    QVariantMap templateValue{
        {QStringLiteral("name"), cleanName},
        {QStringLiteral("layer"), m_layers.at(layerIndex)}
    };
    for (int i = 0; i < m_savedTemplates.size(); ++i) {
        if (m_savedTemplates.at(i).toMap().value(QStringLiteral("name")).toString()
            == cleanName) {
            m_savedTemplates[i] = templateValue;
            schedulePersistence();
            emit templatesChanged();
            setErrorMessage({});
            return true;
        }
    }
    m_savedTemplates.append(templateValue);
    schedulePersistence();
    emit templatesChanged();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::undo() {
    if (m_undoStack.isEmpty()) {
        return false;
    }
    m_redoStack.append(snapshot());
    const Snapshot previous = m_undoStack.takeLast();
    restoreSnapshot(previous);
    emit historyChanged();
    return true;
}

bool GraphicsEngine::redo() {
    if (m_redoStack.isEmpty()) {
        return false;
    }
    m_undoStack.append(snapshot());
    const Snapshot next = m_redoStack.takeLast();
    restoreSnapshot(next);
    emit historyChanged();
    return true;
}

bool GraphicsEngine::setCompositionMode(const QString& mode) {
    if (!CompositionModes.contains(mode)) {
        setErrorMessage(QStringLiteral("Unsupported composition mode: %1").arg(mode));
        return false;
    }
    if (m_compositionMode == mode) {
        return true;
    }
    saveSnapshot();
    m_compositionMode = mode;
    emit compositionModeChanged();
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::setBackgroundColor(const QString& color) {
    if (!QColor(color).isValid()) {
        setErrorMessage(QStringLiteral("Enter a valid composition background colour."));
        return false;
    }
    if (m_backgroundColor == color && m_backgroundGradient.isEmpty()) {
        return true;
    }
    saveSnapshot();
    m_backgroundColor = color;
    m_backgroundGradient.clear();
    emit compositionModeChanged();
    schedulePersistence();
    setErrorMessage({});
    return true;
}

bool GraphicsEngine::setBackgroundGradient(const QString& startColor,
                                           const QString& endColor,
                                           const QString& orientation) {
    QVariantMap gradient;
    if (!normalizeBackgroundGradient({
            {QStringLiteral("enabled"), true},
            {QStringLiteral("startColor"), startColor},
            {QStringLiteral("endColor"), endColor},
            {QStringLiteral("orientation"), orientation}
        }, &gradient)) {
        setErrorMessage(QStringLiteral("Choose valid gradient colours and an orientation."));
        return false;
    }
    if (m_backgroundGradient == gradient) {
        return true;
    }
    saveSnapshot();
    m_backgroundGradient = gradient;
    m_backgroundColor = startColor;
    emit compositionModeChanged();
    schedulePersistence();
    setErrorMessage({});
    return true;
}

void GraphicsEngine::clearRenderCache() {
    m_imageCache.clear();
    QPixmapCache::clear();
    ++m_cacheGeneration;
    emit cacheCleared();
}

QImage GraphicsEngine::renderOverlay(const QSize& canvasSize) const {
    if (!canvasSize.isValid()) {
        return {};
    }
    QImage output(canvasSize, QImage::Format_ARGB32_Premultiplied);
    output.fill(Qt::transparent);
    if (m_compositionMode == QStringLiteral("Camera only")) {
        return output;
    }

    QPainter painter(&output);
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.setRenderHint(QPainter::TextAntialiasing, true);
    for (const QVariantMap& layer : m_layers) {
        if (!layer.value(QStringLiteral("visible")).toBool()) {
            continue;
        }
        const QString type = layer.value(QStringLiteral("layerType")).toString();
        const QRectF target(layer.value(QStringLiteral("x")).toDouble() * canvasSize.width(),
                            layer.value(QStringLiteral("y")).toDouble() * canvasSize.height(),
                            layer.value(QStringLiteral("width")).toDouble() * canvasSize.width(),
                            layer.value(QStringLiteral("height")).toDouble() * canvasSize.height());
        painter.save();
        painter.setOpacity(layer.value(QStringLiteral("opacity")).toDouble());
        painter.translate(target.center());
        painter.rotate(layer.value(QStringLiteral("rotation")).toDouble());
        const QRectF localRect(-target.width() / 2.0, -target.height() / 2.0,
                               target.width(), target.height());
        const QColor background(layer.value(QStringLiteral("backgroundColor")).toString());
        const bool roundedBibleBackground = type == QStringLiteral("bibleVerse");
        if (type == QStringLiteral("shape")) {
            const QColor shapeBorder(layer.value(QStringLiteral("borderColor")).toString());
            const double shapeBorderWidth = layer.value(
                QStringLiteral("outlineEnabled")).toBool()
                ? layer.value(QStringLiteral("borderWidth")).toDouble() : 0.0;
            const double inset = shapeBorderWidth > 0.0 ? shapeBorderWidth / 2.0 : 0.0;
            const QPainterPath path = makeShapePath(
                layer.value(QStringLiteral("shapeType")).toString(),
                localRect.adjusted(inset, inset, -inset, -inset),
                layer.value(QStringLiteral("cornerRadius")).toDouble());
            painter.setBrush(background.isValid()
                                  ? QBrush(background) : QBrush(Qt::NoBrush));
            painter.setPen(shapeBorder.isValid() && shapeBorderWidth > 0
                               ? QPen(shapeBorder, shapeBorderWidth, Qt::SolidLine,
                                      Qt::RoundCap, Qt::RoundJoin)
                               : QPen(Qt::NoPen));
            painter.drawPath(path);
        } else {
            if (background.isValid() && background.alpha() > 0) {
                if (roundedBibleBackground) {
                    painter.setBrush(background);
                    painter.setPen(Qt::NoPen);
                    painter.drawRoundedRect(localRect, 14, 14);
                    painter.setBrush(Qt::NoBrush);
                } else {
                    painter.fillRect(localRect, background);
                }
            }
            const QColor border(layer.value(QStringLiteral("borderColor")).toString());
            const double borderWidth = layer.value(QStringLiteral("borderWidth")).toDouble();
            if (border.isValid() && border.alpha() > 0 && borderWidth > 0) {
                painter.setPen(QPen(border, borderWidth));
                if (roundedBibleBackground) {
                    painter.drawRoundedRect(localRect, 14, 14);
                } else {
                    painter.drawRect(localRect);
                }
            }
        }

        const QString imageSource = layer.value(QStringLiteral("imageSource")).toString();
        if ((type == QStringLiteral("image")
             || type == QStringLiteral("background")
             || type == QStringLiteral("qrCode"))
            && !imageSource.isEmpty()) {
            QImage image = m_imageCache.value(imageSource);
            if (image.isNull()) {
                const QString pngDataPrefix = QStringLiteral("data:image/png;base64,");
                if (imageSource.startsWith(pngDataPrefix)) {
                    image = QImage::fromData(QByteArray::fromBase64(
                        imageSource.mid(pngDataPrefix.size()).toLatin1()), "PNG");
                } else if (!imageSource.startsWith(QStringLiteral("data:"))) {
                    const QUrl url(imageSource);
                    QImageReader reader(url.isLocalFile() ? url.toLocalFile()
                                                          : imageSource);
                    image = reader.read();
                }
                if (!image.isNull()) {
                    m_imageCache.insert(imageSource, image);
                }
            }
            if (!image.isNull()) {
                QRectF sourceRect(QPointF(0, 0), QSizeF(image.size()));
                if (type == QStringLiteral("image")) {
                    const double cropX = layer.value(QStringLiteral("cropX")).toDouble();
                    const double cropY = layer.value(QStringLiteral("cropY")).toDouble();
                    const double cropWidth = layer.value(QStringLiteral("cropWidth"), 1.0)
                                                 .toDouble();
                    const double cropHeight = layer.value(QStringLiteral("cropHeight"), 1.0)
                                                  .toDouble();
                    if (cropX >= 0.0 && cropY >= 0.0
                        && cropWidth > 0.0 && cropHeight > 0.0
                        && cropX + cropWidth <= 1.0
                        && cropY + cropHeight <= 1.0) {
                        sourceRect = QRectF(cropX * image.width(),
                                            cropY * image.height(),
                                            cropWidth * image.width(),
                                            cropHeight * image.height());
                    }
                }
                QSizeF imageSize = sourceRect.size();
                imageSize.scale(localRect.size(),
                    type == QStringLiteral("background")
                        ? Qt::KeepAspectRatioByExpanding
                        : (type == QStringLiteral("image")
                           && !layer.value(QStringLiteral("aspectLocked"), true).toBool()
                               ? Qt::IgnoreAspectRatio : Qt::KeepAspectRatio));
                const QRectF imageRect(
                    localRect.center().x() - imageSize.width() / 2.0,
                    localRect.center().y() - imageSize.height() / 2.0,
                    imageSize.width(), imageSize.height());
                painter.save();
                painter.setClipRect(localRect);
                painter.drawImage(imageRect, image, sourceRect);
                painter.restore();
            }
        } else if (type != QStringLiteral("shape")
                   && type != QStringLiteral("background")
                   && type != QStringLiteral("image")
                   && type != QStringLiteral("qrCode")) {
            QFont font(layer.value(QStringLiteral("fontFamily")).toString());
            font.setPixelSize(layer.value(QStringLiteral("fontSize")).toInt());
            font.setWeight(layer.value(QStringLiteral("layerName")).toString()
                                   == QStringLiteral("Song lyrics")
                               ? QFont::Black
                               : static_cast<QFont::Weight>(
                                     layer.value(QStringLiteral("fontWeight")).toInt()));
            font.setItalic(layer.value(QStringLiteral("fontItalic")).toBool());
            font.setUnderline(layer.value(QStringLiteral("underline")).toBool());
            const QString content = layer.value(QStringLiteral("content")).toString();
            const QString alignmentName =
                layer.value(QStringLiteral("alignment")).toString();
            const Qt::Alignment alignment =
                alignmentName == QStringLiteral("Center") ? Qt::AlignHCenter
                : alignmentName == QStringLiteral("Right") ? Qt::AlignRight
                : alignmentName == QStringLiteral("Justify") ? Qt::AlignJustify
                                                               : Qt::AlignLeft;
            const QRectF textRect = localRect.adjusted(10, 4, -10, -4);
            QTextDocument document;
            document.setDocumentMargin(0);
            document.setDefaultFont(font);
            QTextOption textOption;
            textOption.setWrapMode(QTextOption::WordWrap);
            textOption.setAlignment(alignment);
            document.setDefaultTextOption(textOption);
            const QColor textColor(layer.value(QStringLiteral("textColor")).toString());
            const QString cssColor = QStringLiteral("rgba(%1,%2,%3,%4)")
                .arg(textColor.red())
                .arg(textColor.green())
                .arg(textColor.blue())
                .arg(textColor.alphaF(), 0, 'f', 3);
            const QString html = QStringLiteral(
                "<div style='color:%1; line-height:%2%%'>%3</div>")
                .arg(cssColor,
                     QString::number(layer.value(QStringLiteral("lineSpacing"),
                                                 1.0).toDouble() * 100.0),
                     content.toHtmlEscaped().replace(QLatin1Char('\n'),
                                                      QStringLiteral("<br/>")));
            document.setHtml(html);
            document.setTextWidth(textRect.width());
            painter.setFont(font);
            painter.translate(textRect.left(),
                              textRect.top()
                                  + qMax(0.0, (textRect.height()
                                               - document.size().height()) / 2.0));
            document.drawContents(&painter,
                                  QRectF(0, 0, textRect.width(),
                                         document.size().height()));
        }
        painter.restore();
    }
    return output;
}

void GraphicsEngine::saveSnapshot() {
    m_undoStack.append(snapshot());
    if (m_undoStack.size() > 100) {
        m_undoStack.removeFirst();
    }
    m_redoStack.clear();
    emit historyChanged();
}

void GraphicsEngine::restoreSnapshot(const Snapshot& snapshotValue) {
    beginResetModel();
    m_layers = snapshotValue.layers;
    m_compositionMode = snapshotValue.mode;
    m_backgroundColor = snapshotValue.backgroundColor;
    m_backgroundGradient = snapshotValue.backgroundGradient;
    endResetModel();
    emit layerCountChanged();
    emit compositionModeChanged();
    emit layerPropertiesChanged({});
    schedulePersistence();
}

void GraphicsEngine::schedulePersistence() {
    if (m_initialized) {
        m_persistenceTimer.start();
    }
}

void GraphicsEngine::persist() {
    if (!m_settings || !m_initialized) {
        return;
    }

    QJsonArray layers;
    for (const QVariantMap& layer : m_layers) {
        layers.append(QJsonObject::fromVariantMap(serializeLayer(layer)));
    }
    if (!m_settings->setValue(
            QStringLiteral("graphics/layers"),
            QString::fromUtf8(QJsonDocument(layers).toJson(QJsonDocument::Compact)))
        || !m_settings->setValue(
            QStringLiteral("graphics/compositionMode"), m_compositionMode)
        || !m_settings->setValue(
            QStringLiteral("graphics/backgroundColor"), m_backgroundColor)
        || !m_settings->setValue(
            QStringLiteral("graphics/backgroundGradient"),
            QString::fromUtf8(QJsonDocument(
                QJsonObject::fromVariantMap(m_backgroundGradient))
                                  .toJson(QJsonDocument::Compact)))
        || !m_settings->setValue(
            QStringLiteral("graphics/templates"),
            QString::fromUtf8(QJsonDocument(
                QJsonArray::fromVariantList(m_savedTemplates))
                                  .toJson(QJsonDocument::Compact)))) {
        setErrorMessage(QStringLiteral("Graphics settings could not be saved."));
        return;
    }
}

void GraphicsEngine::updateCountdowns() {
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    for (int i = 0; i < m_layers.size(); ++i) {
        QVariantMap& layer = m_layers[i];
        if (layer.value(QStringLiteral("layerType")).toString()
            != QStringLiteral("countdown")) {
            continue;
        }
        const qint64 remaining = qMax<qint64>(
            0, layer.value(QStringLiteral("countdownEndsAt")).toLongLong() - now);
        const QString text = countdownText(remaining);
        if (layer.value(QStringLiteral("content")).toString() == text) {
            continue;
        }
        layer.insert(QStringLiteral("content"), text);
        const QModelIndex modelIndex = createIndex(i, 0);
        emit dataChanged(modelIndex, modelIndex, {ContentRole});
    }
}

void GraphicsEngine::setErrorMessage(const QString& message) {
    if (m_errorMessage == message) {
        return;
    }
    m_errorMessage = message;
    emit errorMessageChanged();
    if (!message.isEmpty()) {
        emit errorOccurred(message);
    }
}

int GraphicsEngine::indexOfLayer(const QString& layerId) const {
    for (int i = 0; i < m_layers.size(); ++i) {
        if (m_layers.at(i).value(QStringLiteral("layerId")).toString() == layerId) {
            return i;
        }
    }
    return -1;
}

QVariantMap GraphicsEngine::makeLayer(const QString& layerType) const {
    const int index = LayerTypes.indexOf(layerType);
    if (index < 0) {
        return {};
    }
    const QStringList names{
        QStringLiteral("Text"),
        QStringLiteral("Image"),
        QStringLiteral("Background"),
        QStringLiteral("Lower third"),
        QStringLiteral("Announcement"),
        QStringLiteral("Bible verse"),
        QStringLiteral("Ticker"),
        QStringLiteral("Alert"),
        QStringLiteral("Countdown"),
        QStringLiteral("QR code"),
        QStringLiteral("Shape")
    };
    QVariantMap layer{
        {QStringLiteral("layerId"), newLayerId()},
        {QStringLiteral("layerName"), names.at(index)},
        {QStringLiteral("layerType"), layerType},
        {QStringLiteral("shapeType"), QStringLiteral("rectangle")},
        {QStringLiteral("cornerRadius"), 0.0},
        {QStringLiteral("groupId"), QString()},
        {QStringLiteral("content"), layerType == QStringLiteral("text")
                ? QStringLiteral("New text")
                : QString()},
        {QStringLiteral("subtitle"), QString()},
        {QStringLiteral("imageSource"), QString()},
        {QStringLiteral("x"), 0.08},
        {QStringLiteral("y"), 0.72},
        {QStringLiteral("width"), 0.62},
        {QStringLiteral("height"), 0.18},
        {QStringLiteral("rotation"), 0.0},
        {QStringLiteral("opacity"), 1.0},
        {QStringLiteral("visible"), true},
        {QStringLiteral("locked"), false},
        {QStringLiteral("fontFamily"), QStringLiteral("Arial")},
        {QStringLiteral("fontSize"), 36},
        {QStringLiteral("fontWeight"), 75},
        {QStringLiteral("fontItalic"), false},
        {QStringLiteral("underline"), false},
        {QStringLiteral("lineSpacing"), 1.0},
        {QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")},
        {QStringLiteral("backgroundColor"), QStringLiteral("#B3000000")},
        {QStringLiteral("borderColor"), QStringLiteral("#00000000")},
        {QStringLiteral("borderWidth"), 0.0},
        {QStringLiteral("outlineEnabled"), false},
        {QStringLiteral("shadowColor"), QStringLiteral("#99000000")},
        {QStringLiteral("shadowBlur"), 0.0},
        {QStringLiteral("shadowX"), 0.0},
        {QStringLiteral("shadowY"), 4.0},
        {QStringLiteral("alignment"), QStringLiteral("Left")},
        {QStringLiteral("entranceAnimation"), QStringLiteral("Fade")},
        {QStringLiteral("entranceSlideDirection"), QStringLiteral("Left")},
        {QStringLiteral("exitAnimation"), QStringLiteral("Fade")},
        {QStringLiteral("animationDurationMs"), 350},
        {QStringLiteral("activeAfterMs"), 0},
        {QStringLiteral("activeDurationMs"), 0},
        {QStringLiteral("animationRepeat"), false},
        {QStringLiteral("animationStartAtMs"), 0LL},
        {QStringLiteral("tickerSpeed"), 90},
        {QStringLiteral("countdownSeconds"), 60},
        {QStringLiteral("countdownEndsAt"), QDateTime::currentSecsSinceEpoch() + 60},
        {QStringLiteral("templateBehavior"), QStringLiteral("static")},
        {QStringLiteral("behaviorValue"), QString()}
    };

    if (layerType == QStringLiteral("image")
        || layerType == QStringLiteral("background")) {
        layer.insert(QStringLiteral("x"), 0.05);
        layer.insert(QStringLiteral("y"), 0.05);
        layer.insert(QStringLiteral("width"), 0.35);
        layer.insert(QStringLiteral("height"), 0.35);
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#00000000"));
    } else if (layerType == QStringLiteral("ticker")) {
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Alert ticker"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Announcement ticker text"));
        layer.insert(QStringLiteral("x"), 0.0);
        layer.insert(QStringLiteral("y"), 0.90);
        layer.insert(QStringLiteral("width"), 1.0);
        layer.insert(QStringLiteral("height"), 0.08);
    } else if (layerType == QStringLiteral("countdown")) {
        layer.insert(QStringLiteral("content"), countdownText(60));
        layer.insert(QStringLiteral("x"), 0.35);
        layer.insert(QStringLiteral("y"), 0.38);
        layer.insert(QStringLiteral("width"), 0.30);
        layer.insert(QStringLiteral("height"), 0.20);
        layer.insert(QStringLiteral("fontSize"), 96);
        layer.insert(QStringLiteral("alignment"), QStringLiteral("Center"));
    } else if (layerType == QStringLiteral("qrCode")) {
        layer.insert(QStringLiteral("x"), 0.72);
        layer.insert(QStringLiteral("y"), 0.67);
        layer.insert(QStringLiteral("width"), 0.20);
        layer.insert(QStringLiteral("height"), 0.27);
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#FFFFFFFF"));
    }
    if (layerType == QStringLiteral("image")) {
        layer.insert(QStringLiteral("imageWidth"), 0);
        layer.insert(QStringLiteral("imageHeight"), 0);
        layer.insert(QStringLiteral("cropX"), 0.0);
        layer.insert(QStringLiteral("cropY"), 0.0);
        layer.insert(QStringLiteral("cropWidth"), 1.0);
        layer.insert(QStringLiteral("cropHeight"), 1.0);
        layer.insert(QStringLiteral("aspectLocked"), true);
    } else if (layerType == QStringLiteral("shape")) {
        layer.insert(QStringLiteral("x"), 0.30);
        layer.insert(QStringLiteral("y"), 0.30);
        layer.insert(QStringLiteral("width"), 0.30);
        layer.insert(QStringLiteral("height"), 0.30);
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#9960A5FA"));
        layer.insert(QStringLiteral("borderColor"), QStringLiteral("#FFFFFFFF"));
        layer.insert(QStringLiteral("borderWidth"), 3.0);
        layer.insert(QStringLiteral("aspectLocked"), false);
    }
    return layer;
}

QVariantMap GraphicsEngine::builtInTemplate(const QString& name) const {
    QVariantMap layer;
    if (name == QStringLiteral("Speaker strap")) {
        layer = makeLayer(QStringLiteral("lowerThird"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Speaker name strap"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Speaker Name"));
        layer.insert(QStringLiteral("subtitle"), QStringLiteral("Speaker title"));
        layer.insert(QStringLiteral("y"), 0.76);
        layer.insert(QStringLiteral("width"), 0.65);
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#D916202A"));
    } else if (name == QStringLiteral("Event title")) {
        layer = makeLayer(QStringLiteral("text"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Event title"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Event Title"));
        layer.insert(QStringLiteral("x"), 0.16);
        layer.insert(QStringLiteral("y"), 0.08);
        layer.insert(QStringLiteral("width"), 0.68);
        layer.insert(QStringLiteral("height"), 0.16);
        layer.insert(QStringLiteral("fontSize"), 48);
        layer.insert(QStringLiteral("alignment"), QStringLiteral("Center"));
    } else if (name == QStringLiteral("Announcement")) {
        layer = makeLayer(QStringLiteral("announcement"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Announcement"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Announcement text"));
        layer.insert(QStringLiteral("x"), 0.10);
        layer.insert(QStringLiteral("y"), 0.30);
        layer.insert(QStringLiteral("width"), 0.80);
        layer.insert(QStringLiteral("height"), 0.40);
        layer.insert(QStringLiteral("fontSize"), 44);
        layer.insert(QStringLiteral("alignment"), QStringLiteral("Center"));
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#D9101822"));
    } else if (name == QStringLiteral("Bible verse")) {
        layer = makeLayer(QStringLiteral("bibleVerse"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Bible verse"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Enter scripture text"));
        layer.insert(QStringLiteral("subtitle"), QStringLiteral("Book 1:1"));
        layer.insert(QStringLiteral("x"), 0.08);
        layer.insert(QStringLiteral("y"), 0.64);
        layer.insert(QStringLiteral("width"), 0.84);
        layer.insert(QStringLiteral("height"), 0.22);
        layer.insert(QStringLiteral("fontSize"), 30);
        layer.insert(QStringLiteral("alignment"), QStringLiteral("Center"));
        layer.insert(QStringLiteral("backgroundColor"), QStringLiteral("#B30B1119"));
    } else if (name == QStringLiteral("Alert ticker")) {
        layer = makeLayer(QStringLiteral("ticker"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Alert ticker"));
        layer.insert(QStringLiteral("content"), QStringLiteral("Important announcement"));
    } else if (name == QStringLiteral("Countdown")) {
        layer = makeLayer(QStringLiteral("countdown"));
    } else if (name == QStringLiteral("QR code")) {
        layer = makeLayer(QStringLiteral("qrCode"));
        layer.insert(QStringLiteral("content"), QStringLiteral("https://smstudio.local"));
    } else if (name == QStringLiteral("Full-screen background")) {
        layer = makeLayer(QStringLiteral("background"));
        layer.insert(QStringLiteral("layerName"), QStringLiteral("Full-screen background"));
        layer.insert(QStringLiteral("x"), 0.0);
        layer.insert(QStringLiteral("y"), 0.0);
        layer.insert(QStringLiteral("width"), 1.0);
        layer.insert(QStringLiteral("height"), 1.0);
    }
    return layer;
}

QVariantMap GraphicsEngine::normalizeLayer(const QVariantMap& layer) const {
    QVariantMap normalized = makeLayer(
        layer.value(QStringLiteral("layerType")).toString());
    if (normalized.isEmpty()) {
        return {};
    }
    for (auto it = normalized.begin(); it != normalized.end(); ++it) {
        if (layer.contains(it.key())) {
            it.value() = layer.value(it.key());
        }
    }
    if (normalized.value(QStringLiteral("layerId")).toString().isEmpty()) {
        normalized.insert(QStringLiteral("layerId"), newLayerId());
    }

    if (normalized.value(QStringLiteral("layerType")).toString()
        == QStringLiteral("image")) {
        const QStringList cropProperties{
            QStringLiteral("cropX"), QStringLiteral("cropY"),
            QStringLiteral("cropWidth"), QStringLiteral("cropHeight")
        };
        bool hasStoredCrop = true;
        for (const QString& property : cropProperties)
            hasStoredCrop = hasStoredCrop && layer.contains(property);

        const QString imageSource = normalized.value(
            QStringLiteral("imageSource")).toString();
        if (!hasStoredCrop && !imageSource.isEmpty()) {
            const QImage image = readImageSource(imageSource, nullptr);
            if (!image.isNull()) {
                const QRect bounds = imageContentRect(image, false, nullptr);
                if (!bounds.isEmpty()) {
                    const double cropX = static_cast<double>(bounds.x()) / image.width();
                    const double cropY = static_cast<double>(bounds.y()) / image.height();
                    const double cropWidth =
                        static_cast<double>(bounds.width()) / image.width();
                    const double cropHeight =
                        static_cast<double>(bounds.height()) / image.height();
                    const double x = normalized.value(QStringLiteral("x")).toDouble();
                    const double y = normalized.value(QStringLiteral("y")).toDouble();
                    const double width = normalized.value(QStringLiteral("width")).toDouble();
                    const double height = normalized.value(QStringLiteral("height")).toDouble();
                    QSizeF displayedSize(image.size());
                    displayedSize.scale(QSizeF(width, height), Qt::KeepAspectRatio);
                    const double displayedX = x + (width - displayedSize.width()) / 2.0;
                    const double displayedY = y + (height - displayedSize.height()) / 2.0;
                    normalized.insert(QStringLiteral("x"),
                                      displayedX + cropX * displayedSize.width());
                    normalized.insert(QStringLiteral("y"),
                                      displayedY + cropY * displayedSize.height());
                    normalized.insert(QStringLiteral("width"),
                                      cropWidth * displayedSize.width());
                    normalized.insert(QStringLiteral("height"),
                                      cropHeight * displayedSize.height());
                    normalized.insert(QStringLiteral("imageWidth"), image.width());
                    normalized.insert(QStringLiteral("imageHeight"), image.height());
                    normalized.insert(QStringLiteral("cropX"), cropX);
                    normalized.insert(QStringLiteral("cropY"), cropY);
                    normalized.insert(QStringLiteral("cropWidth"), cropWidth);
                    normalized.insert(QStringLiteral("cropHeight"), cropHeight);
                }
            }
        } else if (!imageSource.isEmpty()) {
            bool widthOk = false;
            bool heightOk = false;
            const int imageWidth = normalized.value(
                QStringLiteral("imageWidth")).toInt(&widthOk);
            const int imageHeight = normalized.value(
                QStringLiteral("imageHeight")).toInt(&heightOk);
            if (!widthOk || !heightOk || imageWidth <= 0 || imageHeight <= 0) {
                const QImage image = readImageSource(imageSource, nullptr);
                if (!image.isNull()) {
                    normalized.insert(QStringLiteral("imageWidth"), image.width());
                    normalized.insert(QStringLiteral("imageHeight"), image.height());
                }
            }
            bool validCrop = true;
            for (const QString& property : cropProperties) {
                bool converted = false;
                const double value = normalized.value(property).toDouble(&converted);
                validCrop = validCrop && converted && std::isfinite(value);
            }
            const double cropX = normalized.value(QStringLiteral("cropX")).toDouble();
            const double cropY = normalized.value(QStringLiteral("cropY")).toDouble();
            const double cropWidth = normalized.value(QStringLiteral("cropWidth")).toDouble();
            const double cropHeight = normalized.value(QStringLiteral("cropHeight")).toDouble();
            validCrop = validCrop && cropX >= 0.0 && cropY >= 0.0
                && cropWidth > 0.0 && cropHeight > 0.0
                && cropX + cropWidth <= 1.0 && cropY + cropHeight <= 1.0;
            if (!validCrop) {
                normalized.insert(QStringLiteral("cropX"), 0.0);
                normalized.insert(QStringLiteral("cropY"), 0.0);
                normalized.insert(QStringLiteral("cropWidth"), 1.0);
                normalized.insert(QStringLiteral("cropHeight"), 1.0);
            }
        }
    }
    return normalized;
}

GraphicsEngine::Snapshot GraphicsEngine::snapshot() const {
    return {m_layers, m_compositionMode, m_backgroundColor, m_backgroundGradient};
}
