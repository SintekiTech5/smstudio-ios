#include "PresentationManager.h"

#include "composition/ProgramComposition.h"
#include "composition/SceneManager.h"
#include "displays/WindowsDisplayManager.h"
#include "graphics/GraphicsEngine.h"
#include "presentation/PresentationOutputWindow.h"

#include <QGuiApplication>
#include <QScreen>

namespace {
const QString DisabledMode = QStringLiteral("Disabled");
const QString WindowedMode = QStringLiteral("Windowed preview");
const QString ProjectorMode = QStringLiteral("Full-screen projector output");
const QString TelevisionMode = QStringLiteral("Full-screen television output");
const QString MirroredMode = QStringLiteral("Mirrored programme output");

bool isKnownMode(const QString& mode) {
    return mode == DisabledMode || mode == WindowedMode || mode == ProjectorMode
        || mode == TelevisionMode || mode == MirroredMode;
}
}

PresentationManager::PresentationManager(WindowsDisplayManager* displayManager,
                                         ProgramComposition* composition,
                                         GraphicsEngine* graphics,
                                         SceneManager* scenes,
                                         QObject* parent)
    : QObject(parent),
      m_displayManager(displayManager),
      m_composition(composition),
      m_graphics(graphics),
      m_scenes(scenes) {
    connect(m_displayManager, &WindowsDisplayManager::displaysChanged,
            this, &PresentationManager::synchronizeOutputs);
}

PresentationManager::~PresentationManager() {
    shutdown();
}

QString PresentationManager::mode() const {
    return m_mode;
}

QStringList PresentationManager::selectedDisplayIds() const {
    return m_selectedDisplayIds;
}

QString PresentationManager::fillMode() const {
    return m_fillMode;
}

QString PresentationManager::status() const {
    return m_status;
}

int PresentationManager::activeOutputCount() const {
    return m_windows.size();
}

void PresentationManager::setControlScreen(QScreen* screen) {
    if (m_controlScreen == screen) {
        return;
    }
    m_controlScreen = screen;
    synchronizeOutputs();
}

void PresentationManager::setMode(const QString& mode) {
    if (!isKnownMode(mode) || m_mode == mode) {
        return;
    }
    m_mode = mode;
    emit configurationChanged();
    synchronizeOutputs();
    if (m_mode == DisabledMode) {
        m_displayManager->restoreDisplayModes();
    }
}

void PresentationManager::setSelectedDisplayIds(const QStringList& displayIds) {
    QStringList validIds;
    for (const QString& displayId : displayIds) {
        if (m_displayManager->screenForId(displayId)
            && !validIds.contains(displayId)) {
            validIds.append(displayId);
        }
    }
    if (m_selectedDisplayIds == validIds) {
        return;
    }
    m_selectedDisplayIds = validIds;
    emit configurationChanged();
    synchronizeOutputs();
}

void PresentationManager::setFillMode(const QString& fillMode) {
    if ((fillMode != QStringLiteral("Fit") && fillMode != QStringLiteral("Fill"))
        || m_fillMode == fillMode) {
        return;
    }
    m_fillMode = fillMode;
    emit configurationChanged();
    synchronizeOutputs();
}

void PresentationManager::shutdown() {
    closeOutputs();
    if (m_status != QStringLiteral("Output disabled")) {
        m_status = QStringLiteral("Output disabled");
        emit statusChanged();
    }
}

void PresentationManager::synchronizeOutputs() {
    if (m_mode == DisabledMode) {
        closeOutputs();
        if (m_status != QStringLiteral("Output disabled")) {
            m_status = QStringLiteral("Output disabled");
            emit statusChanged();
        }
        return;
    }

    QList<QPair<QString, QScreen*>> targets;
    for (const QString& displayId : m_selectedDisplayIds) {
        QScreen* screen = m_displayManager->screenForId(displayId);
        if (!screen) {
            continue;
        }
        if (m_controlScreen && screen == m_controlScreen) {
            continue;
        }
        targets.append(qMakePair(displayId, screen));
        if (m_mode == WindowedMode || m_mode == ProjectorMode
            || m_mode == TelevisionMode) {
            break;
        }
    }

    if (targets.isEmpty()) {
        closeOutputs();
        const QString message = m_selectedDisplayIds.isEmpty()
            ? QStringLiteral("Select a display for programme output")
            : QStringLiteral("Select an audience display different from the operator display");
        if (m_status != message) {
            m_status = message;
            emit statusChanged();
        }
        return;
    }

    QStringList targetIds;
    for (const auto& target : std::as_const(targets)) {
        targetIds.append(target.first);
    }
    const QStringList existingIds = m_windows.keys();
    for (const QString& existingId : existingIds) {
        if (!targetIds.contains(existingId)) {
            PresentationOutputWindow* window = m_windows.take(existingId);
            window->close();
            delete window;
        }
    }

    const bool fullScreen = m_mode != WindowedMode;
    for (const auto& target : std::as_const(targets)) {
        PresentationOutputWindow* window = m_windows.value(target.first, nullptr);
        if (!window) {
            window = new PresentationOutputWindow(m_composition, m_graphics, m_scenes);
            if (!window->isReady()) {
                delete window;
                closeOutputs();
                const QString message = QStringLiteral(
                    "Programme output could not be initialized. Check the application log.");
                if (m_status != message) {
                    m_status = message;
                    emit statusChanged();
                }
                return;
            }
            m_windows.insert(target.first, window);
        }
        window->setFillMode(m_fillMode);
        window->showOnScreen(target.second, fullScreen);
    }

    const QString nextStatus = QStringLiteral("Programme output live on %1 display(s)")
                                   .arg(m_windows.size());
    if (m_status != nextStatus) {
        m_status = nextStatus;
        emit statusChanged();
    }
}

void PresentationManager::closeOutputs() {
    const QList<PresentationOutputWindow*> windows = m_windows.values();
    m_windows.clear();
    for (PresentationOutputWindow* window : windows) {
        window->close();
        delete window;
    }
}
