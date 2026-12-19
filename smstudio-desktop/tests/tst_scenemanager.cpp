#include "composition/ProgramComposition.h"
#include "composition/SceneManager.h"
#include "graphics/GraphicsEngine.h"
#include "settings/SettingsManager.h"
#include "transitions/TransitionEngine.h"

#include <QImage>
#include <QTemporaryDir>
#include <QtTest>

class SceneManagerTests final : public QObject {
    Q_OBJECT

private slots:
    void previewEditsStayOffProgramUntilTake() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        composition.setScripture({
            {QStringLiteral("text"), QStringLiteral("Existing scripture")},
            {QStringLiteral("reference"), QStringLiteral("John 3:16")}
        });
        composition.setVideoFrame(QImage(64, 36, QImage::Format_RGB32));
        QSignalSpy frames(&composition, &ProgramComposition::frameReady);
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));
        QVERIFY(scenes.programScene().value(QStringLiteral("hasScripture")).toBool());
        scenes.clearPreviewScripture();
        QVERIFY(!scenes.previewScene().value(QStringLiteral("hasScripture")).toBool());
        QVERIFY(scenes.programScene().value(QStringLiteral("hasScripture")).toBool());

        const QString programMode =
            scenes.programScene().value(QStringLiteral("compositionMode")).toString();
        QVERIFY(scenes.setPreviewCompositionMode(QStringLiteral("Camera only")));
        QCOMPARE(scenes.previewScene().value(QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Camera only"));
        QCOMPARE(scenes.programScene().value(QStringLiteral("compositionMode")).toString(),
                 programMode);

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QCOMPARE(scenes.programScene().value(QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Camera only"));
        QVERIFY(!scenes.programScene().value(QStringLiteral("hasScripture")).toBool());
        QVERIFY(composition.hasFrame());
        QCOMPARE(composition.frame().size(), QSize(64, 36));
        QCOMPARE(frames.count(), 0);
        scenes.setProgramFrozen(true);
        QVERIFY(scenes.programFrozen());
        QCOMPARE(scenes.programScene().value(QStringLiteral("cameraFrame"))
                     .value<QImage>().size(), QSize(64, 36));
        scenes.setProgramFrozen(false);
        graphics.shutdown();
        settings.shutdown();
    }

    void previewGradientStaysOffProgramUntilTake() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        QVERIFY(scenes.setPreviewBackgroundGradient(
            QStringLiteral("#FF512F"), QStringLiteral("#F09819"),
            QStringLiteral("Horizontal")));
        QVERIFY(scenes.previewScene().value(QStringLiteral("backgroundGradient"))
                    .toMap().value(QStringLiteral("enabled")).toBool());
        QVERIFY(scenes.programScene().value(QStringLiteral("backgroundGradient"))
                    .toMap().isEmpty());

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QCOMPARE(scenes.programScene().value(QStringLiteral("backgroundGradient"))
                     .toMap().value(QStringLiteral("startColor")).toString(),
                 QStringLiteral("#FF512F"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void clearingPreviewTickerDoesNotChangeProgram() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        composition.setTickerOverlay({
            {QStringLiteral("text"), QStringLiteral("Live ticker")},
            {QStringLiteral("visible"), true}
        });
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        QCOMPARE(scenes.previewScene().value(QStringLiteral("tickerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Live ticker"));
        scenes.clearPreviewTickerOverlay();
        QVERIFY(scenes.previewScene().value(QStringLiteral("tickerOverlay"))
                    .toMap().isEmpty());
        QCOMPARE(scenes.programScene().value(QStringLiteral("tickerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Live ticker"));
        QCOMPARE(composition.tickerOverlay().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Live ticker"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void clearingPreviewScreenKeepsTickerAndProgramIntact() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        composition.setTickerOverlay({
            {QStringLiteral("text"), QStringLiteral("Live ticker")},
            {QStringLiteral("visible"), true}
        });
        composition.setPresentationCard({
            {QStringLiteral("body"), QStringLiteral("Live announcement")}
        });
        composition.setTimerOverlay({
            {QStringLiteral("text"), QStringLiteral("00:30")}
        });
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        const QVariantMap templateLayer = graphics.addLayer(QStringLiteral("text"));
        QVERIFY(templateLayer.value(QStringLiteral("layerId")).isValid());
        QVERIFY(graphics.setLayerProperty(
            templateLayer.value(QStringLiteral("layerId")).toString(),
            QStringLiteral("layerName"),
            QStringLiteral("Event template: Sunday services / Title")));
        QVERIFY(graphics.addLayer(QStringLiteral("background"))
                    .value(QStringLiteral("layerId")).isValid());
        QVERIFY(graphics.addLayer(QStringLiteral("ticker"))
                    .value(QStringLiteral("layerId")).isValid());
        QVERIFY(scenes.setPreviewTickerOverlay({
            {QStringLiteral("text"), QStringLiteral("Preview ticker")}
        }));
        QVERIFY(scenes.setPreviewBackgroundGradient(
            QStringLiteral("#FF512F"), QStringLiteral("#F09819"),
            QStringLiteral("Horizontal")));
        QVERIFY(scenes.setPreviewCompositionMode(
            QStringLiteral("Full-screen background")));

        QVERIFY(scenes.clearPreviewScreen());

        QCOMPARE(graphics.layerCount(), 3);
        bool templateLayerPreserved = false;
        bool backgroundLayerPreserved = false;
        bool tickerLayerPreserved = false;
        for (int i = 0; i < graphics.layerCount(); ++i) {
            const QVariantMap layer = graphics.layerAt(i);
            templateLayerPreserved = templateLayerPreserved
                || layer.value(QStringLiteral("layerName")).toString()
                       .startsWith(QStringLiteral("Event template: "));
            backgroundLayerPreserved = backgroundLayerPreserved
                || layer.value(QStringLiteral("layerType")).toString()
                       == QStringLiteral("background");
            tickerLayerPreserved = tickerLayerPreserved
                || layer.value(QStringLiteral("layerType")).toString()
                       == QStringLiteral("ticker");
        }
        QVERIFY(templateLayerPreserved);
        QVERIFY(backgroundLayerPreserved);
        QVERIFY(tickerLayerPreserved);
        QCOMPARE(scenes.previewScene().value(QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Full-screen background"));
        QCOMPARE(scenes.previewScene().value(QStringLiteral("backgroundGradient"))
                     .toMap().value(QStringLiteral("startColor")).toString(),
                 QStringLiteral("#FF512F"));
        QCOMPARE(scenes.previewScene().value(QStringLiteral("tickerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Preview ticker"));
        QVERIFY(scenes.previewScene().value(QStringLiteral("presentationCard"))
                    .toMap().isEmpty());
        QVERIFY(scenes.previewScene().value(QStringLiteral("timerOverlay"))
                    .toMap().isEmpty());
        QCOMPARE(scenes.programScene().value(QStringLiteral("tickerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Live ticker"));
        QCOMPARE(scenes.programScene().value(QStringLiteral("presentationCard"))
                     .toMap().value(QStringLiteral("body")).toString(),
                 QStringLiteral("Live announcement"));
        QCOMPARE(scenes.programScene().value(QStringLiteral("timerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("00:30"));
        QCOMPARE(composition.tickerOverlay().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Live ticker"));

        QVERIFY(scenes.clearPreviewTemplate());
        QCOMPARE(graphics.layerCount(), 2);
        bool backgroundRemains = false;
        bool tickerRemains = false;
        for (int i = 0; i < graphics.layerCount(); ++i) {
            const QString layerType =
                graphics.layerAt(i).value(QStringLiteral("layerType")).toString();
            backgroundRemains = backgroundRemains
                || layerType == QStringLiteral("background");
            tickerRemains = tickerRemains
                || layerType == QStringLiteral("ticker");
        }
        QVERIFY(backgroundRemains);
        QVERIFY(tickerRemains);
        QCOMPARE(scenes.programScene().value(QStringLiteral("presentationCard"))
                     .toMap().value(QStringLiteral("body")).toString(),
                 QStringLiteral("Live announcement"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void previewTickerReachesProgramOnlyAfterTake() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        const QVariantMap legacyTicker{
            {QStringLiteral("text"), QStringLiteral("Legacy alert")},
            {QStringLiteral("direction"), QStringLiteral("Left")},
            {QStringLiteral("speed"), 100},
            {QStringLiteral("fontSize"), 50}
        };
        QVERIFY(scenes.setPreviewTickerOverlay(legacyTicker));
        const QVariantMap legacy = scenes.previewScene()
            .value(QStringLiteral("tickerOverlay")).toMap();
        QCOMPARE(legacy.value(QStringLiteral("fontFamily")).toString(),
                 QStringLiteral("Arial"));
        QCOMPARE(legacy.value(QStringLiteral("fontWeight")).toString(),
                 QStringLiteral("Semibold"));
        QCOMPARE(legacy.value(QStringLiteral("textOpacity")).toInt(), 100);
        QCOMPARE(legacy.value(QStringLiteral("textOverflow")).toString(),
                 QStringLiteral("Clip"));
        QCOMPARE(legacy.value(QStringLiteral("textDirection")).toString(),
                 QStringLiteral("Left-to-Right"));

        const QVariantMap ticker{
            {QStringLiteral("text"), QStringLiteral("Preview first")},
            {QStringLiteral("direction"), QStringLiteral("Left")},
            {QStringLiteral("speed"), 100},
            {QStringLiteral("fontSize"), 28},
            {QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")},
            {QStringLiteral("backgroundColor"), QStringLiteral("#B3000000")}
        };
        QVERIFY(scenes.setPreviewTickerOverlay(ticker));
        QCOMPARE(scenes.previewScene().value(QStringLiteral("tickerOverlay"))
                     .toMap().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Preview first"));
        QVERIFY(composition.tickerOverlay().isEmpty());

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QCOMPARE(composition.tickerOverlay().value(QStringLiteral("text")).toString(),
                 QStringLiteral("Preview first"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void alertTickerTypographySurvivesProjectRoundTrip() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        const QVariantMap ticker{
            {QStringLiteral("text"), QStringLiteral("Preview alert")},
            {QStringLiteral("direction"), QStringLiteral("Left")},
            {QStringLiteral("speed"), 100},
            {QStringLiteral("fontFamily"), QStringLiteral("Georgia")},
            {QStringLiteral("fontSize"), 42},
            {QStringLiteral("fontWeight"), QStringLiteral("Bold")},
            {QStringLiteral("textColor"), QStringLiteral("#FF22AAEE")},
            {QStringLiteral("textOpacity"), 63},
            {QStringLiteral("textAlignment"), QStringLiteral("Right")},
            {QStringLiteral("textTransform"), QStringLiteral("Uppercase")},
            {QStringLiteral("textDecoration"), QStringLiteral("Underline")},
            {QStringLiteral("lineHeight"), 1.4},
            {QStringLiteral("letterSpacing"), 3},
            {QStringLiteral("verticalAlignment"), QStringLiteral("Bottom")},
            {QStringLiteral("textWrapping"), true},
            {QStringLiteral("textOverflow"), QStringLiteral("Wrap")},
            {QStringLiteral("textDirection"), QStringLiteral("Right-to-Left")}
        };
        QVERIFY(scenes.setPreviewTickerOverlay(ticker));
        const QVariantMap staged =
            scenes.previewScene().value(QStringLiteral("tickerOverlay")).toMap();
        QCOMPARE(staged.value(QStringLiteral("fontWeight")).toString(),
                 QStringLiteral("Bold"));
        QCOMPARE(staged.value(QStringLiteral("textOpacity")).toInt(), 63);
        QCOMPARE(staged.value(QStringLiteral("lineHeight")).toDouble(), 1.4);
        QCOMPARE(staged.value(QStringLiteral("textDirection")).toString(),
                 QStringLiteral("Right-to-Left"));

        const QVariantMap project = scenes.exportProjectState();
        scenes.clearPreviewTickerOverlay();
        QVERIFY(scenes.importProjectState(project));
        const QVariantMap restored = scenes.previewScene()
            .value(QStringLiteral("tickerOverlay")).toMap();
        QCOMPARE(restored.value(QStringLiteral("fontFamily")).toString(),
                 QStringLiteral("Georgia"));
        QCOMPARE(restored.value(QStringLiteral("fontSize")).toInt(), 42);
        QCOMPARE(restored.value(QStringLiteral("fontWeight")).toString(),
                 QStringLiteral("Bold"));
        QCOMPARE(restored.value(QStringLiteral("textColor")).toString(),
                 QStringLiteral("#FF22AAEE"));
        QCOMPARE(restored.value(QStringLiteral("textOpacity")).toInt(), 63);
        QCOMPARE(restored.value(QStringLiteral("textAlignment")).toString(),
                 QStringLiteral("Right"));
        QCOMPARE(restored.value(QStringLiteral("textTransform")).toString(),
                 QStringLiteral("Uppercase"));
        QCOMPARE(restored.value(QStringLiteral("textDecoration")).toString(),
                 QStringLiteral("Underline"));
        QCOMPARE(restored.value(QStringLiteral("lineHeight")).toDouble(), 1.4);
        QCOMPARE(restored.value(QStringLiteral("letterSpacing")).toDouble(), 3.0);
        QCOMPARE(restored.value(QStringLiteral("verticalAlignment")).toString(),
                 QStringLiteral("Bottom"));
        QVERIFY(restored.value(QStringLiteral("textWrapping")).toBool());
        QCOMPARE(restored.value(QStringLiteral("textOverflow")).toString(),
                 QStringLiteral("Wrap"));
        QCOMPARE(restored.value(QStringLiteral("textDirection")).toString(),
                 QStringLiteral("Right-to-Left"));

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QCOMPARE(composition.tickerOverlay().value(QStringLiteral("fontWeight")).toString(),
                 QStringLiteral("Bold"));
        QCOMPARE(composition.tickerOverlay().value(QStringLiteral("letterSpacing")).toDouble(),
                 3.0);

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void clearingProgramScriptureRemovesGraphicsDuplicates() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        const QVariantMap scriptureLayer =
            graphics.addLayer(QStringLiteral("bibleVerse"));
        const QVariantMap tickerLayer = graphics.addLayer(QStringLiteral("ticker"));
        QVERIFY(!scriptureLayer.isEmpty());
        QVERIFY(!tickerLayer.isEmpty());
        QVERIFY(graphics.setCompositionMode(
            QStringLiteral("Scripture presentation")));
        ProgramComposition composition;
        composition.setScripture({
            {QStringLiteral("text"), QStringLiteral("Old scripture")},
            {QStringLiteral("reference"), QStringLiteral("John 3:16")}
        });
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));
        QVERIFY(scenes.previewScene().value(QStringLiteral("hasScripture")).toBool());

        QVERIFY(scenes.clearProgramScripture());
        QVERIFY(!composition.hasScripture());
        QVERIFY(!scenes.previewScene().value(QStringLiteral("hasScripture")).toBool());
        QVERIFY(scenes.previewScene().value(QStringLiteral("scriptureText"))
                    .toString().isEmpty());
        QCOMPARE(scenes.programScene().value(QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Camera with graphics"));
        const QVariantList programLayers =
            scenes.programScene().value(QStringLiteral("layers")).toList();
        QCOMPARE(programLayers.size(), 1);
        QCOMPARE(programLayers.first().toMap().value(QStringLiteral("layerType")).toString(),
                 QStringLiteral("ticker"));
        QVERIFY(graphics.layerById(
            scriptureLayer.value(QStringLiteral("layerId")).toString()).isEmpty());
        QVERIFY(!graphics.layerById(
            tickerLayer.value(QStringLiteral("layerId")).toString()).isEmpty());

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void takingBibleGraphicReplacesProgramScripture() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        const QVariantMap scriptureLayer = graphics.addLayer(QStringLiteral("bibleVerse"));
        QVERIFY(!scriptureLayer.isEmpty());
        QVERIFY(graphics.setLayerProperty(
            scriptureLayer.value(QStringLiteral("layerId")).toString(),
            QStringLiteral("content"), QStringLiteral("Gen. 1:1")));
        ProgramComposition composition;
        composition.setScripture({
            {QStringLiteral("text"), QStringLiteral("Heb. 11:13")},
            {QStringLiteral("reference"), QStringLiteral("Hebrews 11:13")}
        });
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        QVERIFY(scenes.previewScene().value(QStringLiteral("hasScripture")).toBool());
        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QVERIFY(!composition.hasScripture());
        QVERIFY(!scenes.programScene().value(QStringLiteral("hasScripture")).toBool());
        QVERIFY(!scenes.previewScene().value(QStringLiteral("hasScripture")).toBool());
        QCOMPARE(scenes.programScene().value(QStringLiteral("layers")).toList().size(), 1);
        QCOMPARE(scenes.programScene().value(QStringLiteral("layers")).toList().first()
                     .toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("Gen. 1:1"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void syncingPreviewLayerUpdatesOnlyItsProgramCopy() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        const QVariantMap bibleLayer = graphics.addLayer(QStringLiteral("bibleVerse"));
        const QVariantMap tickerLayer = graphics.addLayer(QStringLiteral("ticker"));
        QVERIFY(!bibleLayer.isEmpty());
        QVERIFY(!tickerLayer.isEmpty());
        const QString bibleLayerId = bibleLayer.value(QStringLiteral("layerId")).toString();
        const QString tickerLayerId = tickerLayer.value(QStringLiteral("layerId")).toString();
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));
        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));

        QVERIFY(graphics.setLayerProperty(bibleLayerId, QStringLiteral("fontSize"), 48));
        QVERIFY(graphics.setLayerProperty(bibleLayerId, QStringLiteral("x"), 0.2));
        QVERIFY(graphics.setLayerProperty(tickerLayerId, QStringLiteral("content"),
                                          QStringLiteral("Preview only")));
        QVERIFY(scenes.syncProgramLayer(bibleLayerId));

        const QVariantList programLayers =
            scenes.programScene().value(QStringLiteral("layers")).toList();
        QCOMPARE(programLayers.size(), 2);
        QCOMPARE(programLayers.at(0).toMap().value(QStringLiteral("fontSize")).toInt(), 48);
        QCOMPARE(programLayers.at(0).toMap().value(QStringLiteral("x")).toDouble(), 0.2);
        QCOMPARE(programLayers.at(1).toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("Announcement ticker text"));

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }

    void scenesPersistAndTransitionsComplete() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        QVERIFY(scenes.saveScene(QStringLiteral("Sunday service")));
        QCOMPARE(scenes.scenes().size(), 1);
        const QString id = scenes.scenes().first().toMap()
                               .value(QStringLiteral("id")).toString();
        QVERIFY(scenes.renameScene(id, QStringLiteral("Morning service")));
        QVERIFY(scenes.duplicateScene(id));
        QCOMPARE(scenes.scenes().size(), 2);
        QVERIFY(scenes.moveScene(1, 0));
        QVERIFY(scenes.loadScene(id));

        QVERIFY(scenes.saveTransitionTemplate(QStringLiteral("Short wipe"),
                                              QStringLiteral("Wipe"), 80));
        QCOMPARE(scenes.transitionTemplates().size(), 1);
        const QString templateId = scenes.transitionTemplates().first().toMap()
                                       .value(QStringLiteral("id")).toString();
        QVERIFY(scenes.takeTransitionTemplate(templateId));
        QVERIFY(transitions.active());
        QTRY_VERIFY_WITH_TIMEOUT(!transitions.active(), 1500);
        QCOMPARE(transitions.progress(), 1.0);
        scenes.shutdown();
        graphics.shutdown();

        const QString saved = settings.value(
            QStringLiteral("production/scenes")).toString();
        QVERIFY(!saved.isEmpty());
        SceneManager reloaded(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(reloaded.initialize(&error), qPrintable(error));
        QCOMPARE(reloaded.scenes().size(), 2);
        QCOMPARE(reloaded.transitionTemplates().size(), 1);
        reloaded.shutdown();
        settings.shutdown();
    }

    void templateAnimationsReplayWhenPreviewIsTakenLive() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        GraphicsEngine graphics(&settings);
        QVERIFY2(graphics.initialize(&error), qPrintable(error));
        ProgramComposition composition;
        TransitionEngine transitions;
        SceneManager scenes(&settings, &graphics, &composition, nullptr, &transitions);
        QVERIFY2(scenes.initialize(&error), qPrintable(error));

        const QVariantMap layer = graphics.addLayer(QStringLiteral("text"));
        QVERIFY(!layer.isEmpty());
        const QString layerId = layer.value(QStringLiteral("layerId")).toString();
        QVERIFY(graphics.setLayerProperty(
            layerId, QStringLiteral("layerName"),
            QStringLiteral("Event template: Test / Title")));
        QVERIFY(graphics.setLayerProperty(
            layerId, QStringLiteral("activeAfterMs"), 2500));
        QVERIFY(graphics.setLayerProperty(
            layerId, QStringLiteral("activeDurationMs"), 73000));

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        QVariantMap programLayer;
        for (const QVariant& value : scenes.programScene()
                 .value(QStringLiteral("layers")).toList()) {
            const QVariantMap candidate = value.toMap();
            if (candidate.value(QStringLiteral("layerId")).toString() == layerId) {
                programLayer = candidate;
                break;
            }
        }
        QVERIFY(!programLayer.isEmpty());
        const qulonglong firstGeneration =
            programLayer.value(QStringLiteral("animationReplayGeneration")).toULongLong();
        QVERIFY(firstGeneration > 0);
        QCOMPARE(programLayer.value(QStringLiteral("activeAfterMs")).toInt(), 2500);
        QCOMPARE(programLayer.value(QStringLiteral("activeDurationMs")).toInt(), 73000);

        const QVariantList previewLayers =
            scenes.previewScene().value(QStringLiteral("layers")).toList();
        for (const QVariant& value : previewLayers) {
            const QVariantMap candidate = value.toMap();
            if (candidate.value(QStringLiteral("layerId")).toString() == layerId) {
                QVERIFY(!candidate.contains(QStringLiteral("animationReplayGeneration")));
            }
        }

        QVERIFY(scenes.take(QStringLiteral("Cut"), 0));
        for (const QVariant& value : scenes.programScene()
                 .value(QStringLiteral("layers")).toList()) {
            const QVariantMap candidate = value.toMap();
            if (candidate.value(QStringLiteral("layerId")).toString() == layerId) {
                QVERIFY(candidate.value(QStringLiteral("animationReplayGeneration"))
                            .toULongLong() > firstGeneration);
            }
        }
        const QVariantMap exportedProgram =
            scenes.exportProjectState().value(QStringLiteral("programScene")).toMap();
        for (const QVariant& value : exportedProgram.value(QStringLiteral("layers")).toList()) {
            const QVariantMap candidate = value.toMap();
            QVERIFY(!candidate.contains(QStringLiteral("animationReplayGeneration")));
        }

        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }
};

QTEST_MAIN(SceneManagerTests)
#include "tst_scenemanager.moc"
