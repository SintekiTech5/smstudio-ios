#include "core/ApplicationController.h"

#include <QImage>
#include <QScopeGuard>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QUrl>
#include <QtTest>

class EmergencyControlsTests final : public QObject {
    Q_OBJECT

private slots:
    void alertLiveRestoreAndFallbackBackground();
};

void EmergencyControlsTests::alertLiveRestoreAndFallbackBackground() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    ApplicationController controller(
        directory.filePath(QStringLiteral("emergency.sqlite")));
    QString initializationError;
    QVERIFY2(controller.initialize(&initializationError),
             qPrintable(initializationError));
    auto shutdown = qScopeGuard([&controller] { controller.shutdown(); });

    const QString imagePath =
        directory.filePath(QStringLiteral("fallback.png"));
    QImage fallbackImage(320, 180, QImage::Format_RGB32);
    fallbackImage.fill(Qt::darkBlue);
    QVERIFY(fallbackImage.save(imagePath));

    QSignalSpy importSpy(controller.mediaLibrary(),
                         &MediaLibrary::importCompleted);
    QVERIFY(importSpy.isValid());
    QVERIFY(controller.mediaLibrary()->importFiles(
        {QUrl::fromLocalFile(imagePath).toString()},
        QStringLiteral("Backgrounds")));
    QTRY_VERIFY_WITH_TIMEOUT(importSpy.count() > 0, 10000);
    const QList<QVariant> importResult = importSpy.takeFirst();
    QVERIFY(importResult.at(1).toBool());
    const QString fallbackMediaId = importResult.at(0).toString();
    QVERIFY(!fallbackMediaId.isEmpty());

    controller.settings()->setValue(QStringLiteral("emergency/title"),
                                    QStringLiteral("EMERGENCY"));
    controller.settings()->setValue(QStringLiteral("emergency/message"),
                                    QStringLiteral("Please leave calmly."));
    controller.settings()->setValue(QStringLiteral("emergency/fallbackMediaId"),
                                    fallbackMediaId);

    controller.programComposition()->setPresentationCard({
        {QStringLiteral("title"), QStringLiteral("Current programme")},
        {QStringLiteral("body"), QStringLiteral("Original content")}
    });
    controller.graphics()->setCompositionMode(
        QStringLiteral("Camera with graphics"));

    QVERIFY(controller.emergencyAction(QStringLiteral("alert")));
    QCOMPARE(controller.programComposition()->presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("EMERGENCY"));
    QVERIFY(controller.emergencyAction(QStringLiteral("live")));
    QCOMPARE(controller.graphics()->compositionMode(),
             QStringLiteral("Camera only"));
    QVERIFY(controller.emergencyAction(QStringLiteral("restore")));
    QCOMPARE(controller.programComposition()->presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Current programme"));
    QCOMPARE(controller.graphics()->compositionMode(),
             QStringLiteral("Camera with graphics"));

    QVERIFY(controller.emergencyAction(QStringLiteral("background")));
    QTRY_VERIFY_WITH_TIMEOUT(
        !controller.programComposition()->blackedOut()
            && controller.backgroundPlayback()->programMediaId() == fallbackMediaId,
        10000);
    QCOMPARE(controller.graphics()->compositionMode(),
             QStringLiteral("Full-screen background"));
    QVERIFY(controller.emergencyAction(QStringLiteral("restore")));
    QTRY_VERIFY_WITH_TIMEOUT(
        !controller.programComposition()->blackedOut()
            && controller.backgroundPlayback()->programMediaId().isEmpty(),
        10000);
    QCOMPARE(controller.programComposition()->presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Current programme"));
    QCOMPARE(controller.graphics()->compositionMode(),
             QStringLiteral("Camera with graphics"));
}

QTEST_MAIN(EmergencyControlsTests)
#include "tst_emergencycontrols.moc"
