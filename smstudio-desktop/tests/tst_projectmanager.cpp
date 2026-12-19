#include "composition/ProgramComposition.h"
#include "composition/SceneManager.h"
#include "graphics/GraphicsEngine.h"
#include "projects/ProjectManager.h"
#include "settings/SettingsManager.h"
#include "transitions/TransitionEngine.h"

#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QtTest>

class ProjectManagerTests final : public QObject {
    Q_OBJECT

private slots:
    void projectRoundTripAndSettingsBackup() {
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
        ProjectManager projects(&settings, &scenes, &graphics,
                                nullptr,
                                nullptr,
                                nullptr,
                                directory.filePath(QStringLiteral("projects")));
        QVERIFY2(projects.initialize(&error), qPrintable(error));

        QVERIFY(settings.setValue(QStringLiteral("display/preferredId"),
                                  QStringLiteral("Projector")));
        QVERIFY(settings.setValue(QStringLiteral("appearance/theme"),
                                  QStringLiteral("Dark")));
        QVERIFY(settings.setValue(QStringLiteral("srt/pairingCode"),
                                  QStringLiteral("123456")));
        QVERIFY(scenes.setPreviewCompositionMode(QStringLiteral("Camera only")));
        QVERIFY2(projects.createProject(QStringLiteral("Sunday service"), &error),
                 qPrintable(error));
        const QString path = projects.activeProjectPath();
        QVERIFY(QFileInfo::exists(path));

        QFile projectFile(path);
        QVERIFY(projectFile.open(QIODevice::ReadOnly));
        const QJsonObject settingsInProject = QJsonDocument::fromJson(
            projectFile.readAll()).object().value(QStringLiteral("state"))
                .toObject().value(QStringLiteral("settings")).toObject();
        QVERIFY(settingsInProject.contains(QStringLiteral("display/preferredId")));
        QVERIFY(!settingsInProject.contains(QStringLiteral("srt/pairingCode")));
        projectFile.close();

        QVERIFY(scenes.setPreviewCompositionMode(
            QStringLiteral("Full-screen background")));
        QVERIFY(settings.setValue(QStringLiteral("display/preferredId"),
                                  QStringLiteral("Primary display")));
        QVERIFY2(projects.openProject(path, &error), qPrintable(error));
        QCOMPARE(scenes.previewScene().value(
                     QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Camera only"));
        QCOMPARE(settings.value(QStringLiteral("display/preferredId")).toString(),
                 QStringLiteral("Projector"));
        QCOMPARE(settings.value(QStringLiteral("srt/pairingCode")).toString(),
                 QStringLiteral("123456"));

        QVERIFY(projects.duplicateProject(path, QStringLiteral("Sunday copy")));
        QCOMPARE(projects.projectPaths().size(), 2);
        QVERIFY(projects.renameProject(QStringLiteral("Sunday renamed")));
        QCOMPARE(projects.activeProjectName(), QStringLiteral("Sunday renamed"));

        const QString backupPath = directory.filePath(QStringLiteral("settings.smbak"));
        QVERIFY(projects.backupSettings(backupPath));
        QVERIFY(settings.setValue(QStringLiteral("appearance/theme"),
                                  QStringLiteral("Light")));
        QVERIFY(projects.restoreSettings(backupPath));
        QCOMPARE(settings.value(QStringLiteral("appearance/theme")).toString(),
                 QStringLiteral("Dark"));

        projects.closeProject();
        projects.shutdown();
        QVERIFY2(projects.initialize(&error), qPrintable(error));
        QVERIFY(projects.recoveryAvailable());
        QVERIFY(projects.recoverProject());
        QCOMPARE(scenes.previewScene().value(
                     QStringLiteral("compositionMode")).toString(),
                 QStringLiteral("Camera only"));
        projects.shutdown();
        scenes.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }
};

QTEST_MAIN(ProjectManagerTests)
#include "tst_projectmanager.moc"
