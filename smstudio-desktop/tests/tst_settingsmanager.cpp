#include "settings/SettingsManager.h"

#include <QJSEngine>
#include <QJSValue>
#include <QTemporaryDir>
#include <QtTest>

class SettingsManagerTest final : public QObject {
    Q_OBJECT

private slots:
    void exposesSettingsMethodsToQml() {
        QVERIFY(SettingsManager::staticMetaObject.indexOfMethod(
                    "value(QString,QVariant)") >= 0);
        QVERIFY(SettingsManager::staticMetaObject.indexOfMethod(
                    "setValue(QString,QVariant)") >= 0);
    }

    void persistsValuesAcrossInstances() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        const QString databasePath = directory.filePath(QStringLiteral("settings.sqlite"));

        {
            SettingsManager settings(databasePath);
            QString error;
            QVERIFY2(settings.initialize(&error), qPrintable(error));
            QVERIFY(settings.setValue(QStringLiteral("workspace/sidebarWidth"), 248));
            QVERIFY(settings.setValue(QStringLiteral("workspace/showInspector"), true));
        }

        SettingsManager reopened(databasePath);
        QString error;
        QVERIFY2(reopened.initialize(&error), qPrintable(error));
        QCOMPARE(reopened.value(QStringLiteral("workspace/sidebarWidth")).toInt(), 248);
        QVERIFY(reopened.value(QStringLiteral("workspace/showInspector")).toBool());
        QCOMPARE(reopened.value(QStringLiteral("missing/value"), QStringLiteral("fallback")).toString(),
                 QStringLiteral("fallback"));
    }

    void rejectsEmptyKeys() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));
        QVERIFY(!settings.setValue(QString(), 1));
    }

    void persistsJavaScriptTemplateState() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        const QString databasePath = directory.filePath(QStringLiteral("settings.sqlite"));

        {
            SettingsManager settings(databasePath);
            QString error;
            QVERIFY2(settings.initialize(&error), qPrintable(error));

            QJSEngine engine;
            const QJSValue templateState = engine.evaluate(QStringLiteral(
                "({layers:{demo:["
                "{kind:'text',textContent:'Saved title'},"
                "{kind:'shape',shapeType:'rectangle',cornerRadius:0.25,"
                "outlineWidth:0,outlineEnabled:false,"
                "entranceAnimation:'Zoom',exitAnimation:'Bounce',"
                "animationDurationMs:5000,activeAfterMs:2000,"
                "activeDurationMs:10000,animationRepeat:true}"
                "]},metadata:{behavior:'static'},custom:[],favorites:[]})"));
            QVERIFY(!templateState.isError());
            QVERIFY(settings.setValue(QStringLiteral("templates/libraryState"),
                                      QVariant::fromValue(templateState)));
        }

        SettingsManager reopened(databasePath);
        QString error;
        QVERIFY2(reopened.initialize(&error), qPrintable(error));
        const QVariantMap state = reopened.value(
            QStringLiteral("templates/libraryState")).toMap();
        const QVariantList layers = state.value(QStringLiteral("layers"))
                                        .toMap().value(QStringLiteral("demo")).toList();
        QCOMPARE(layers.size(), 2);
        QJSEngine reloadEngine;
        reloadEngine.globalObject().setProperty(
            QStringLiteral("state"),
            reloadEngine.toScriptValue(
                reopened.value(QStringLiteral("templates/libraryState"))));
        const QJSValue normalizedState = reloadEngine.evaluate(
            QStringLiteral("JSON.parse(JSON.stringify(state))"));
        QVERIFY(!normalizedState.isError());
        QVERIFY(normalizedState.property(QStringLiteral("layers"))
                    .property(QStringLiteral("demo")).isArray());
        QCOMPARE(normalizedState.property(QStringLiteral("layers"))
                     .property(QStringLiteral("demo"))
                     .property(0).property(QStringLiteral("textContent")).toString(),
                 QStringLiteral("Saved title"));
        QCOMPARE(layers.at(0).toMap().value(QStringLiteral("kind")).toString(),
                 QStringLiteral("text"));
        QCOMPARE(layers.at(0).toMap().value(QStringLiteral("textContent")).toString(),
                 QStringLiteral("Saved title"));
        QCOMPARE(layers.at(1).toMap().value(QStringLiteral("kind")).toString(),
                 QStringLiteral("shape"));
        QCOMPARE(layers.at(1).toMap().value(QStringLiteral("shapeType")).toString(),
                 QStringLiteral("rectangle"));
        const QVariantMap shape = layers.at(1).toMap();
        QCOMPARE(shape.value(QStringLiteral("cornerRadius")).toDouble(), 0.25);
        QCOMPARE(shape.value(QStringLiteral("outlineWidth")).toInt(), 0);
        QVERIFY(!shape.value(QStringLiteral("outlineEnabled")).toBool());
        QCOMPARE(shape.value(QStringLiteral("entranceAnimation")).toString(),
                     QStringLiteral("Zoom"));
        QCOMPARE(shape.value(QStringLiteral("exitAnimation")).toString(),
                     QStringLiteral("Bounce"));
        QCOMPARE(shape.value(QStringLiteral("animationDurationMs")).toInt(), 5000);
        QCOMPARE(shape.value(QStringLiteral("activeAfterMs")).toInt(), 2000);
        QCOMPARE(shape.value(QStringLiteral("activeDurationMs")).toInt(), 10000);
        QVERIFY(shape.value(QStringLiteral("animationRepeat")).toBool());
    }

    void validatesEmergencyShortcuts() {
        QTemporaryDir directory;
        QVERIFY(directory.isValid());
        SettingsManager settings(directory.filePath(QStringLiteral("settings.sqlite")));
        QString error;
        QVERIFY2(settings.initialize(&error), qPrintable(error));

        QVERIFY(settings.setValue(QStringLiteral("shortcuts/emergencyLive"),
                                 QStringLiteral("Ctrl+Alt+Shift+1")));
        QVERIFY(!settings.setValue(QStringLiteral("shortcuts/emergencyAlert"),
                                  QStringLiteral("Ctrl+Alt+Shift+1")));
        QVERIFY(!settings.setValue(QStringLiteral("shortcuts/emergencyBlack"),
                                  QStringLiteral("DefinitelyNotAKey")));
        QVERIFY(settings.setValue(QStringLiteral("shortcuts/emergencyAlert"),
                                 QStringLiteral("Ctrl+Alt+Shift+2")));
        QVERIFY(settings.setValue(QStringLiteral("shortcuts/emergencyBlack"),
                                 QString()));
    }
};

QTEST_GUILESS_MAIN(SettingsManagerTest)
#include "tst_settingsmanager.moc"
