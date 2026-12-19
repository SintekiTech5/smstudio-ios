#include "graphics/GraphicsEngine.h"
#include "settings/SettingsManager.h"

#include <QFile>
#include <QImageReader>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QUrl>
#include <QtTest>

class GraphicsEngineTests final : public QObject {
    Q_OBJECT

private slots:
    void editsUndoRedoAndRenderLayers();
    void supportsBackgroundGradientsAcrossSnapshots();
    void positionsBibleAndTickerOverlaysWithoutOverlap();
    void locksAndReordersLayers();
    void persistsLayersAndReusableTemplates();
    void importsTransparentPngIntoManagedAssets();
    void detectsAndRendersImageContentBounds();
    void optionallyTrimsJpegWhitespace();
    void rendersAnimatedShapeLayerProperties();
    void validatesQrPayloadLength();
    void validatesAndPersistsTemplateBehaviors();
};

void GraphicsEngineTests::supportsBackgroundGradientsAcrossSnapshots() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));

    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));
    QVERIFY(graphics.setBackgroundGradient(QStringLiteral("#FF512F"),
                                           QStringLiteral("#F09819"),
                                           QStringLiteral("Horizontal")));
    const QVariantMap gradient = graphics.backgroundGradient();
    QVERIFY(gradient.value(QStringLiteral("enabled")).toBool());
    QCOMPARE(gradient.value(QStringLiteral("startColor")).toString(),
             QStringLiteral("#FF512F"));
    QCOMPARE(gradient.value(QStringLiteral("endColor")).toString(),
             QStringLiteral("#F09819"));
    QCOMPARE(gradient.value(QStringLiteral("orientation")).toString(),
             QStringLiteral("Horizontal"));
    QVERIFY(!graphics.setBackgroundGradient(QStringLiteral("invalid"),
                                            QStringLiteral("#F09819"),
                                            QStringLiteral("Diagonal")));
    QVERIFY(graphics.undo());
    QVERIFY(graphics.backgroundGradient().isEmpty());
    QVERIFY(graphics.redo());
    QCOMPARE(graphics.backgroundGradient(), gradient);

    QVERIFY(graphics.setBackgroundColor(QStringLiteral("#081321")));
    QVERIFY(graphics.backgroundGradient().isEmpty());
    QVERIFY(graphics.undo());
    QCOMPARE(graphics.backgroundGradient(), gradient);
    graphics.shutdown();

    GraphicsEngine restored(&settings);
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.backgroundGradient(), gradient);
    restored.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::editsUndoRedoAndRenderLayers() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));

    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));
    const QVariantMap layer = graphics.addLayer(QStringLiteral("text"));
    QVERIFY(!layer.isEmpty());
    QCOMPARE(graphics.rowCount(), 1);
    QVERIFY(graphics.canUndo());

    const QString layerId = layer.value(QStringLiteral("layerId")).toString();
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("content"),
                                      QStringLiteral("Live lower third")));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("content")).toString(),
             QStringLiteral("Live lower third"));
    QVERIFY(graphics.undo());
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("content")).toString(),
             QStringLiteral("New text"));
    QVERIFY(graphics.redo());
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("content")).toString(),
             QStringLiteral("Live lower third"));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("alignment"),
                                      QStringLiteral("Justify")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("fontItalic"), true));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("underline"), true));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("lineSpacing"), 1.4));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("alignment")).toString(),
             QStringLiteral("Justify"));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("fontItalic")).toBool(), true);
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("underline")).toBool(), true);
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("lineSpacing")).toDouble(), 1.4);
    QVERIFY(!graphics.setLayerProperty(layerId, QStringLiteral("alignment"),
                                       QStringLiteral("Invalid")));
    QVERIFY(!graphics.setLayerProperty(layerId, QStringLiteral("lineSpacing"), 2.1));

    const QImage overlay = graphics.renderOverlay(QSize(640, 360));
    QVERIFY(!overlay.isNull());
    QVERIFY(overlay.pixelColor(320, 320).alpha() > 0);
    QVERIFY(graphics.setCompositionMode(QStringLiteral("Camera only")));
    QVERIFY(graphics.renderOverlay(QSize(640, 360)).pixelColor(320, 320).alpha() == 0);

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::positionsBibleAndTickerOverlaysWithoutOverlap() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap bible = graphics.applyTemplate(QStringLiteral("Bible verse"));
    const QVariantMap ticker = graphics.addLayer(QStringLiteral("ticker"));
    QVERIFY(!bible.isEmpty());
    QVERIFY(!ticker.isEmpty());
    QCOMPARE(ticker.value(QStringLiteral("x")).toDouble(), 0.0);
    QCOMPARE(ticker.value(QStringLiteral("width")).toDouble(), 1.0);
    const double bibleBottom = bible.value(QStringLiteral("y")).toDouble()
        + bible.value(QStringLiteral("height")).toDouble();
    QVERIFY(ticker.value(QStringLiteral("y")).toDouble() > bibleBottom);

    QVERIFY(graphics.setCompositionMode(QStringLiteral("Camera with graphics")));
    const QImage overlay = graphics.renderOverlay(QSize(640, 360));
    QVERIFY(!overlay.isNull());
    const int bibleLeft = qRound(bible.value(QStringLiteral("x")).toDouble() * 640);
    const int bibleTop = qRound(bible.value(QStringLiteral("y")).toDouble() * 360);
    QVERIFY(overlay.pixelColor(bibleLeft, bibleTop).alpha()
            < overlay.pixelColor(bibleLeft + 20, bibleTop + 20).alpha());

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::locksAndReordersLayers() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap first = graphics.addLayer(QStringLiteral("text"));
    const QVariantMap second = graphics.addLayer(QStringLiteral("announcement"));
    QVERIFY(!first.isEmpty());
    QVERIFY(!second.isEmpty());
    const QString firstId = first.value(QStringLiteral("layerId")).toString();

    QVERIFY(graphics.moveLayer(0, 1));
    QCOMPARE(graphics.layerAt(1).value(QStringLiteral("layerId")).toString(), firstId);
    QVERIFY(graphics.setLayerLocked(firstId, true));
    QVERIFY(!graphics.setLayerProperty(firstId, QStringLiteral("content"),
                                       QStringLiteral("Locked edit")));
    QVERIFY(!graphics.moveLayer(1, 0));
    QVERIFY(!graphics.removeLayer(firstId));
    QVERIFY(graphics.setLayerLocked(firstId, false));
    QVERIFY(graphics.removeLayer(firstId));
    QCOMPARE(graphics.layerCount(), 1);

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::persistsLayersAndReusableTemplates() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));

    QString layerId;
    {
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        const QVariantMap layer = graphics.applyTemplate(QStringLiteral("Speaker strap"));
        QVERIFY(!layer.isEmpty());
        layerId = layer.value(QStringLiteral("layerId")).toString();
        QVERIFY(graphics.saveTemplate(QStringLiteral("Sunday service"), layerId));
        QVERIFY(graphics.setCompositionMode(QStringLiteral("Picture-in-picture")));
        graphics.shutdown();
    }

    GraphicsEngine restored(&settings);
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.layerCount(), 1);
    QCOMPARE(restored.compositionMode(), QStringLiteral("Picture-in-picture"));
    QVERIFY(restored.templateNames().contains(QStringLiteral("Sunday service")));
    const QVariantMap copy = restored.applyTemplate(QStringLiteral("Sunday service"));
    QVERIFY(!copy.isEmpty());
    QVERIFY(copy.value(QStringLiteral("layerId")).toString() != layerId);
    QCOMPARE(restored.layerCount(), 2);
    restored.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::importsTransparentPngIntoManagedAssets() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString sourcePath = directory.filePath(QStringLiteral("logo.png"));
    QImage source(16, 16, QImage::Format_ARGB32_Premultiplied);
    source.fill(Qt::transparent);
    source.setPixelColor(8, 8, Qt::green);
    QVERIFY(source.save(sourcePath, "PNG"));

    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap layer = graphics.addImageLayer(
        QUrl::fromLocalFile(sourcePath).toString());
    QVERIFY(!layer.isEmpty());
    const QString importedPath =
        QUrl(layer.value(QStringLiteral("imageSource")).toString()).toLocalFile();
    QVERIFY(importedPath != sourcePath);
    QVERIFY(QFile::exists(importedPath));
    QVERIFY(QFile::remove(sourcePath));
    QImageReader importedReader(importedPath);
    const QImage imported = importedReader.read();
    QVERIFY2(!imported.isNull(), qPrintable(importedReader.errorString()));
    QCOMPARE(imported.pixelColor(0, 0).alpha(), 0);
    QCOMPARE(imported.pixelColor(8, 8), QColor(Qt::green));

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::detectsAndRendersImageContentBounds() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString sourcePath = directory.filePath(QStringLiteral("cropped.png"));
    QImage source(20, 20, QImage::Format_ARGB32_Premultiplied);
    source.fill(Qt::transparent);
    for (int y = 5; y < 15; ++y) {
        for (int x = 5; x < 15; ++x)
            source.setPixelColor(x, y, Qt::green);
    }
    QVERIFY(source.save(sourcePath, "PNG"));

    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap bounds = graphics.imageContentBounds(
        QUrl::fromLocalFile(sourcePath).toString());
    QVERIFY(bounds.value(QStringLiteral("valid")).toBool());
    QCOMPARE(qRound(bounds.value(QStringLiteral("cropX")).toDouble() * 20), 5);
    QCOMPARE(qRound(bounds.value(QStringLiteral("cropY")).toDouble() * 20), 5);
    QCOMPARE(qRound(bounds.value(QStringLiteral("cropWidth")).toDouble() * 20), 10);
    QCOMPARE(qRound(bounds.value(QStringLiteral("cropHeight")).toDouble() * 20), 10);
    QCOMPARE(bounds.value(QStringLiteral("hasTransparency")).toBool(), true);

    const QVariantMap layer = graphics.addImageLayer(
        QUrl::fromLocalFile(sourcePath).toString());
    QVERIFY(!layer.isEmpty());
    const QString layerId = layer.value(QStringLiteral("layerId")).toString();
    QCOMPARE(qRound(layer.value(QStringLiteral("cropX")).toDouble() * 20), 5);
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("x"), 0.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("y"), 0.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("width"), 1.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("height"), 1.0));
    QVERIFY(!graphics.setImageCrop(layerId, -0.1, 0.0, 0.5, 0.5));

    const QImage rendered = graphics.renderOverlay(QSize(100, 100));
    QVERIFY(rendered.pixelColor(50, 50).green() > 200);
    const QString importedPath = QUrl(
        graphics.layerById(layerId).value(QStringLiteral("imageSource")).toString())
        .toLocalFile();
    const QImage preservedSource(importedPath);
    QCOMPARE(preservedSource.size(), QSize(20, 20));
    QCOMPARE(preservedSource.pixelColor(0, 0).alpha(), 0);
    QCOMPARE(preservedSource.pixelColor(5, 5), QColor(Qt::green));

    const QVariantMap textLayer = graphics.addLayer(QStringLiteral("text"));
    QVERIFY(!graphics.setImageCrop(
        textLayer.value(QStringLiteral("layerId")).toString(), 0.0, 0.0, 1.0, 1.0));

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::optionallyTrimsJpegWhitespace() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString sourcePath = directory.filePath(QStringLiteral("whitespace.jpg"));
    QImage source(40, 30, QImage::Format_RGB32);
    source.fill(Qt::white);
    for (int y = 6; y < 24; ++y) {
        for (int x = 8; x < 32; ++x)
            source.setPixelColor(x, y, QColor(20, 80, 140));
    }
    QVERIFY(source.save(sourcePath, "JPEG", 100));

    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QString sourceUrl = QUrl::fromLocalFile(sourcePath).toString();
    const QVariantMap untrimmed = graphics.imageContentBounds(sourceUrl, false);
    const QVariantMap trimmed = graphics.imageContentBounds(sourceUrl, true);
    QVERIFY(untrimmed.value(QStringLiteral("valid")).toBool());
    QVERIFY(trimmed.value(QStringLiteral("valid")).toBool());
    QCOMPARE(untrimmed.value(QStringLiteral("cropX")).toDouble(), 0.0);
    QCOMPARE(untrimmed.value(QStringLiteral("cropWidth")).toDouble(), 1.0);
    QVERIFY(qRound(trimmed.value(QStringLiteral("cropX")).toDouble() * 40) >= 5);
    QVERIFY(qRound(trimmed.value(QStringLiteral("cropX")).toDouble() * 40) <= 10);
    QVERIFY(qRound(trimmed.value(QStringLiteral("cropY")).toDouble() * 30) >= 3);
    QVERIFY(qRound(trimmed.value(QStringLiteral("cropY")).toDouble() * 30) <= 8);
    QVERIFY(trimmed.value(QStringLiteral("cropWidth")).toDouble() < 0.8);
    QCOMPARE(QImage(sourcePath).size(), QSize(40, 30));

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::rendersAnimatedShapeLayerProperties() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap shape = graphics.addLayer(QStringLiteral("shape"));
    QVERIFY(!shape.isEmpty());
    const QString layerId = shape.value(QStringLiteral("layerId")).toString();
    QVERIFY(!shape.value(QStringLiteral("outlineEnabled")).toBool());
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("borderWidth"), 3));
    QVERIFY(graphics.layerById(layerId)
                .value(QStringLiteral("outlineEnabled")).toBool());
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("outlineEnabled"), false));
    QVERIFY(!graphics.layerById(layerId)
                 .value(QStringLiteral("outlineEnabled")).toBool());
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("shapeType"),
                                      QStringLiteral("circle")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("x"), 0.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("y"), 0.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("width"), 1.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("height"), 1.0));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("backgroundColor"),
                                      QStringLiteral("#FFFF0000")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("opacity"), 0.5));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("groupId"),
                                      QStringLiteral("group-test")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("activeAfterMs"), 1000));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("activeDurationMs"), 73000));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("animationRepeat"), true));
    QVERIFY(!graphics.setLayerProperty(
        layerId, QStringLiteral("activeDurationMs"), 3600001));

    const QVariantMap updated = graphics.layerById(layerId);
    QCOMPARE(updated.value(QStringLiteral("shapeType")).toString(),
             QStringLiteral("circle"));
    QCOMPARE(updated.value(QStringLiteral("groupId")).toString(),
             QStringLiteral("group-test"));
    QCOMPARE(updated.value(QStringLiteral("activeDurationMs")).toInt(), 73000);
    QCOMPARE(updated.value(QStringLiteral("animationRepeat")).toBool(), true);
    const QImage rendered = graphics.renderOverlay(QSize(100, 100));
    QVERIFY(rendered.pixelColor(50, 50).alpha() >= 126);
    QCOMPARE(rendered.pixelColor(2, 2).alpha(), 0);

    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("shapeType"),
                                      QStringLiteral("rectangle")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("cornerRadius"), 0.25));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("opacity"), 1.0));
    const QVariantMap roundedShape = graphics.layerById(layerId);
    QCOMPARE(roundedShape.value(QStringLiteral("cornerRadius")).toDouble(), 0.25);
    QCOMPARE(roundedShape.value(QStringLiteral("backgroundColor")).toString(),
             QStringLiteral("#FFFF0000"));
    const QImage roundedRendered = graphics.renderOverlay(QSize(100, 100));
    QCOMPARE(roundedRendered.pixelColor(2, 2).alpha(), 0);
    QVERIFY(roundedRendered.pixelColor(50, 50).alpha() > 0);

    const QVariantMap text = graphics.addLayer(QStringLiteral("text"));
    QVERIFY(!text.isEmpty());
    QVERIFY(!graphics.setLayerProperty(
        text.value(QStringLiteral("layerId")).toString(),
        QStringLiteral("cornerRadius"), 0.25));

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::validatesQrPayloadLength() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap qr = graphics.addLayer(QStringLiteral("qrCode"));
    QVERIFY(!qr.isEmpty());
    const QString qrSource = qr.value(QStringLiteral("imageSource")).toString();
    const QString pngDataPrefix = QStringLiteral("data:image/png;base64,");
    QVERIFY(qrSource.startsWith(pngDataPrefix));
    const QImage qrImage = QImage::fromData(QByteArray::fromBase64(
        qrSource.mid(pngDataPrefix.size()).toLatin1()), "PNG");
    QVERIFY(!qrImage.isNull());
    const QString layerId = qr.value(QStringLiteral("layerId")).toString();
    QVERIFY(!graphics.setLayerProperty(layerId, QStringLiteral("content"),
                                       QString(107, QLatin1Char('x'))));
    QVERIFY(graphics.errorMessage().contains(QStringLiteral("106 UTF-8 bytes")));
    QVERIFY(graphics.layerById(layerId).value(QStringLiteral("content")).toString()
                == QStringLiteral("https://smstudio.local"));
    QVERIFY(graphics.setCompositionMode(QStringLiteral("Camera with graphics")));
    const QImage qrOverlay = graphics.renderOverlay(QSize(640, 360));
    QVERIFY(qrOverlay.pixelColor(520, 290).alpha() > 0);

    graphics.shutdown();
    settings.shutdown();
}

void GraphicsEngineTests::validatesAndPersistsTemplateBehaviors() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(settings.initialize(&error), qPrintable(error));
    GraphicsEngine graphics(&settings);
    QVERIFY2(graphics.initialize(&error), qPrintable(error));

    const QVariantMap layer = graphics.addLayer(QStringLiteral("text"));
    QVERIFY(!layer.isEmpty());
    const QString layerId = layer.value(QStringLiteral("layerId")).toString();
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("templateBehavior"),
                                      QStringLiteral("sponsor-rotation")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("behaviorValue"),
                                      QStringLiteral("5000\nSponsor One\nSponsor Two")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("entranceAnimation"),
                                      QStringLiteral("Pulse")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("exitAnimation"),
                                      QStringLiteral("Rotate")));
    QVERIFY(graphics.setLayerProperty(layerId, QStringLiteral("activeDurationMs"), 73000));
    QVERIFY(graphics.setLayerProperty(
        layerId, QStringLiteral("entranceSlideDirection"), QStringLiteral("Right")));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("templateBehavior")).toString(),
             QStringLiteral("sponsor-rotation"));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("behaviorValue")).toString(),
             QStringLiteral("5000\nSponsor One\nSponsor Two"));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("entranceAnimation")).toString(),
             QStringLiteral("Pulse"));
    QCOMPARE(graphics.layerById(layerId).value(QStringLiteral("exitAnimation")).toString(),
             QStringLiteral("Rotate"));
    QCOMPARE(graphics.layerById(layerId)
                 .value(QStringLiteral("entranceSlideDirection")).toString(),
             QStringLiteral("Right"));
    QVERIFY(!graphics.setLayerProperty(
        layerId, QStringLiteral("entranceSlideDirection"), QStringLiteral("Diagonal")));
    QVERIFY(!graphics.setLayerProperty(layerId, QStringLiteral("templateBehavior"),
                                       QStringLiteral("unsupported")));
    QVERIFY(!graphics.setLayerProperty(layerId, QStringLiteral("behaviorValue"),
                                       QString(4097, QLatin1Char('x'))));

    graphics.shutdown();
    GraphicsEngine restored(&settings);
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.layerById(layerId).value(QStringLiteral("templateBehavior")).toString(),
             QStringLiteral("sponsor-rotation"));
    QCOMPARE(restored.layerById(layerId).value(QStringLiteral("behaviorValue")).toString(),
             QStringLiteral("5000\nSponsor One\nSponsor Two"));
    QCOMPARE(restored.layerById(layerId).value(QStringLiteral("entranceAnimation")).toString(),
             QStringLiteral("Pulse"));
    QCOMPARE(restored.layerById(layerId).value(QStringLiteral("exitAnimation")).toString(),
             QStringLiteral("Rotate"));
    QCOMPARE(restored.layerById(layerId)
                 .value(QStringLiteral("entranceSlideDirection")).toString(),
             QStringLiteral("Right"));
    QCOMPARE(restored.layerById(layerId)
                 .value(QStringLiteral("activeDurationMs")).toInt(),
             73000);
    restored.shutdown();
    settings.shutdown();
}

QTEST_MAIN(GraphicsEngineTests)
#include "tst_graphicsengine.moc"
