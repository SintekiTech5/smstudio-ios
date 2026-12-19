#include "PresentationOutputWindow.h"

#include "composition/ProgramComposition.h"
#include "composition/SceneManager.h"
#include "graphics/GraphicsEngine.h"

#include <QQuickItem>
#include <QScreen>
#include <QUrl>
#include <QVariant>
#include <QLoggingCategory>

namespace {
Q_LOGGING_CATEGORY(presentationOutputLog, "smstudio.presentation.output")
}

PresentationOutputWindow::PresentationOutputWindow(ProgramComposition* composition,
                                                   GraphicsEngine* graphics,
                                                   SceneManager* scenes)
    : QQuickView() {
    setColor(Qt::black);
    setTitle(QStringLiteral("SMSTUDIO Programme Output"));
    setResizeMode(QQuickView::SizeRootObjectToView);
    setSource(QUrl(QStringLiteral(
        "qrc:/qt/qml/SMStudio/Desktop/resources/qml/CompositionView.qml")));
    if (status() == QQuickView::Error) {
        for (const QQmlError& error : errors()) {
            qCWarning(presentationOutputLog).noquote() << error.toString();
        }
    } else if (rootObject()) {
        rootObject()->setProperty(
            "composition", QVariant::fromValue(static_cast<QObject*>(composition)));
        rootObject()->setProperty(
            "graphics", QVariant::fromValue(static_cast<QObject*>(graphics)));
        rootObject()->setProperty(
            "sceneManager", QVariant::fromValue(static_cast<QObject*>(scenes)));
        rootObject()->setProperty("bus", QStringLiteral("program"));
    }
}

bool PresentationOutputWindow::isReady() const {
    return status() == QQuickView::Ready && rootObject();
}

void PresentationOutputWindow::showOnScreen(QScreen* screen, bool fullScreen) {
    if (!screen) {
        return;
    }
    setScreen(screen);
    setCursor(Qt::BlankCursor);
    if (fullScreen) {
        setFlags(Qt::Window | Qt::FramelessWindowHint
                 | Qt::WindowStaysOnTopHint | Qt::WindowDoesNotAcceptFocus);
        setGeometry(screen->geometry());
        showFullScreen();
        return;
    }

    setFlags(Qt::Window | Qt::WindowDoesNotAcceptFocus);
    const QRect available = screen->availableGeometry();
    const QSize size(qMin(1280, available.width()), qMin(720, available.height()));
    resize(size);
    setPosition(available.center().x() - size.width() / 2,
                available.center().y() - size.height() / 2);
    show();
}

void PresentationOutputWindow::setFillMode(const QString& mode) {
    if (rootObject()) {
        rootObject()->setProperty("fillMode", mode);
    }
}
