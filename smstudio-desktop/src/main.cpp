#include "core/ApplicationController.h"
#include "core/AppConfig.h"
#include "core/Logging.h"
#include "networking/WifiSignalMonitor.h"
#include "video/VideoFrameItem.h"

#include <QDebug>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QQuickStyle>
#include <qqml.h>

#include <cstdlib>

int main(int argc, char* argv[]) {
    QGuiApplication application(argc, argv);
    QCoreApplication::setOrganizationName(QString::fromLatin1(AppConfig::OrganizationName));
    QCoreApplication::setOrganizationDomain(QString::fromLatin1(AppConfig::OrganizationDomain));
    QCoreApplication::setApplicationName(QString::fromLatin1(AppConfig::ApplicationName));
    QCoreApplication::setApplicationVersion(QString::fromLatin1(AppConfig::Version));
    QGuiApplication::setQuitOnLastWindowClosed(true);
    QGuiApplication::setWindowIcon(QIcon(
        QStringLiteral(":/qt/qml/SMStudio/Desktop/resources/icons/android-logo.png")));
    QQuickStyle::setStyle(QStringLiteral("Fusion"));
    qmlRegisterType<VideoFrameItem>("SMStudio.Video", 1, 0, "VideoFrameItem");

    QString errorMessage;
    if (!Logging::install(AppConfig::logFilePath(), &errorMessage)) {
        qCritical().noquote() << "Could not initialize application logging:" << errorMessage;
        return EXIT_FAILURE;
    }

    ApplicationController controller(AppConfig::settingsDatabasePath());
    if (!controller.initialize(&errorMessage)) {
        controller.errors()->report(QStringLiteral("startup.failed"), errorMessage);
        controller.shutdown();
        Logging::shutdown();
        return EXIT_FAILURE;
    }
    if (!controller.bible()->importMissingLocalTranslations()) {
        qWarning().noquote() << "Default Bible import could not be started:"
                             << controller.bible()->statusMessage();
    }

    WifiSignalMonitor wifiSignalMonitor;
    QQmlApplicationEngine engine;
    engine.addImportPath(
        QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("qml")));
    engine.rootContext()->setContextProperty(QStringLiteral("appController"), &controller);
    engine.rootContext()->setContextProperty(QStringLiteral("wifiSignal"),
                                             &wifiSignalMonitor);
    engine.rootContext()->setContextProperty(QStringLiteral("settingsManager"),
                                             controller.settings());
    engine.rootContext()->setContextProperty(QStringLiteral("displayManager"),
                                             controller.displays());
    engine.rootContext()->setContextProperty(QStringLiteral("presentationManager"),
                                             controller.presentation());

    QObject::connect(&application, &QCoreApplication::aboutToQuit,
                     &controller, &ApplicationController::shutdown);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed,
                     &application, [] { QCoreApplication::exit(EXIT_FAILURE); },
                     Qt::QueuedConnection);
    engine.loadFromModule(QStringLiteral("SMStudio.Desktop"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        controller.shutdown();
        Logging::shutdown();
        return EXIT_FAILURE;
    }
    if (auto* controlWindow =
            qobject_cast<QQuickWindow*>(engine.rootObjects().constFirst())) {
        controller.presentation()->setControlScreen(controlWindow->screen());
        QObject::connect(controlWindow, &QWindow::screenChanged,
                         &controller, [&controller](QScreen* screen) {
                             controller.presentation()->setControlScreen(screen);
                         });
    }

    const int exitCode = application.exec();
    controller.shutdown();
    Logging::shutdown();
    return exitCode;
}
