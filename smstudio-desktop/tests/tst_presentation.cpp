#include "composition/ProgramComposition.h"
#include "displays/WindowsDisplayManager.h"
#include "presentation/PresentationManager.h"

#include <QGuiApplication>
#include <QScreen>
#include <QSignalSpy>
#include <QtTest>

class PresentationTests final : public QObject {
    Q_OBJECT

private slots:
    void compositionPublishesLatestFrame();
    void fullScreenOutputDoesNotCoverControlDisplay();
};

void PresentationTests::compositionPublishesLatestFrame() {
    ProgramComposition composition;
    QSignalSpy frameSpy(&composition, &ProgramComposition::frameReady);
    QVERIFY(frameSpy.isValid());
    QVERIFY(!composition.hasFrame());

    QImage frame(320, 180, QImage::Format_ARGB32);
    frame.fill(Qt::red);
    composition.setVideoFrame(frame);

    QVERIFY(composition.hasFrame());
    QCOMPARE(composition.sourceSize(), QSize(320, 180));
    QCOMPARE(composition.frame(), frame);
    QCOMPARE(frameSpy.count(), 1);
}

void PresentationTests::fullScreenOutputDoesNotCoverControlDisplay() {
    QScreen* controlScreen = QGuiApplication::primaryScreen();
    if (!controlScreen) {
        QSKIP("No display is available to the Qt platform plugin.");
    }

    WindowsDisplayManager displays;
    QString error;
    QVERIFY2(displays.initialize(&error), qPrintable(error));

    ProgramComposition composition;
    PresentationManager presentation(&displays, &composition, nullptr);
    presentation.setControlScreen(controlScreen);
    presentation.setSelectedDisplayIds({controlScreen->name()});

    presentation.setMode(QStringLiteral("Full-screen projector output"));
    QCOMPARE(presentation.activeOutputCount(), 0);
    QVERIFY(presentation.status().contains(QStringLiteral("operator display")));

    presentation.setMode(QStringLiteral("Windowed preview"));
    QCOMPARE(presentation.activeOutputCount(), 0);
    QVERIFY(presentation.status().contains(QStringLiteral("operator display")));

    presentation.setMode(QStringLiteral("Mirrored programme output"));
    QCOMPARE(presentation.activeOutputCount(), 0);
    presentation.shutdown();
    displays.shutdown();
}

QTEST_MAIN(PresentationTests)
#include "tst_presentation.moc"
