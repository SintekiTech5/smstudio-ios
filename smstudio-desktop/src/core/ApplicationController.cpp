#include "ApplicationController.h"

#include <QLoggingCategory>

Q_LOGGING_CATEGORY(applicationControllerLog, "smstudio.core.application")

ApplicationController::ApplicationController(const QString& settingsDatabasePath,
                                             QObject* parent)
    : QObject(parent),
      m_settings(settingsDatabasePath),
      m_mediaLibrary(settingsDatabasePath),
      m_bible(settingsDatabasePath),
      m_displays(),
      m_programComposition(),
      m_graphics(&m_settings),
      m_worship(settingsDatabasePath, &m_programComposition, &m_graphics),
      m_backgroundPlayback(&m_mediaLibrary, &m_programComposition),
      m_transitions(),
      m_scenes(&m_settings, &m_graphics, &m_programComposition,
               &m_backgroundPlayback, &m_transitions),
      m_projects(&m_settings, &m_scenes, &m_graphics, &m_mediaLibrary,
                 &m_bible, &m_worship),
      m_presentation(&m_displays, &m_programComposition, &m_graphics, &m_scenes) {
    connect(&m_backgroundPlayback, &BackgroundPlaybackEngine::programChanged,
            this, &ApplicationController::handleEmergencyBackgroundChange);
    connect(&m_settings, &SettingsManager::persistenceError, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("settings.persistence"), message);
            });
    connect(&m_mediaTasks, &MediaTaskExecutor::taskFailed, &m_errors,
            [this](const QString& taskName, const QString& message) {
                m_errors.report(taskName, message);
            });
    connect(&m_receiver, &SrtProgramReceiver::errorRaised, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("srt.receiver"), message);
            });
    connect(&m_receiver, &SrtProgramReceiver::frameReady,
            &m_programComposition, &ProgramComposition::setVideoFrame);
    connect(&m_graphics, &GraphicsEngine::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("graphics.engine"), message);
            });
    connect(&m_mediaLibrary, &MediaLibrary::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("media.library"), message);
            });
    connect(&m_bible, &BibleModule::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("bible.module"), message);
            });
    connect(&m_worship, &WorshipPresentationModule::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("worship.presentation"), message);
            });
    connect(&m_backgroundPlayback, &BackgroundPlaybackEngine::errorOccurred,
            &m_errors, [this](const QString& message) {
                m_errors.report(QStringLiteral("media.background"), message);
            });
    connect(&m_scenes, &SceneManager::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("scenes"), message);
            });
    connect(&m_projects, &ProjectManager::errorOccurred, &m_errors,
            [this](const QString& message) {
                m_errors.report(QStringLiteral("projects"), message);
            });
}

void ApplicationController::refreshWorkspace() {
    m_graphics.clearRenderCache();
    m_displays.refreshDisplays();
}

bool ApplicationController::emergencyAction(const QString& action) {
    if (m_emergencyOperation == QStringLiteral("fallback")
        || m_emergencyOperation == QStringLiteral("restore")) {
        if (action == QStringLiteral("restore")
            && m_emergencyOperation == QStringLiteral("fallback")) {
            return restoreEmergencyBackground();
        }
        m_errors.report(QStringLiteral("emergency.presentation"),
                        QStringLiteral("Wait for the emergency background switch to finish."));
        return false;
    }

    if (action == QStringLiteral("live")) {
        return m_worship.quickAction(QStringLiteral("live"));
    }
    if (action == QStringLiteral("alert")) {
        return m_worship.showEmergencyAnnouncement(
            m_settings.value(QStringLiteral("emergency/title"),
                              QStringLiteral("EMERGENCY ANNOUNCEMENT")).toString(),
            m_settings.value(QStringLiteral("emergency/message")).toString());
    }
    if (action == QStringLiteral("black")) {
        return m_worship.quickAction(QStringLiteral("black"));
    }
    if (action == QStringLiteral("restore")) {
        return m_emergencyFallbackActive
            ? restoreEmergencyBackground()
            : m_worship.quickAction(QStringLiteral("restore"));
    }
    if (action != QStringLiteral("background")) {
        m_errors.report(QStringLiteral("emergency.presentation"),
                        QStringLiteral("Unknown emergency action: %1").arg(action));
        return false;
    }
    if (m_emergencyFallbackActive) {
        m_errors.report(QStringLiteral("emergency.presentation"),
                        QStringLiteral("Restore the active emergency background first."));
        return false;
    }

    const QString mediaId =
        m_settings.value(QStringLiteral("emergency/fallbackMediaId")).toString();
    const QVariantMap media = m_mediaLibrary.itemById(mediaId);
    if (media.isEmpty()
        || media.value(QStringLiteral("mediaType")).toString() != QStringLiteral("image")) {
        m_errors.report(QStringLiteral("emergency.presentation"),
                        QStringLiteral("Select an available still image as the fallback background."));
        return false;
    }

    m_emergencyPreviousMediaId = m_backgroundPlayback.programMediaId();
    m_emergencyPreviousPlaybackState = m_backgroundPlayback.programState();
    m_emergencyPreviousPositionMs = m_backgroundPlayback.programPositionMs();
    m_emergencyPreviousVolume = m_backgroundPlayback.programVolume();
    m_emergencyPreviousMuted = m_backgroundPlayback.programMuted();
    m_emergencyPreviousLoop = m_backgroundPlayback.programLoop();
    m_emergencyFallbackActive = true;
    m_emergencyCompositionRestored = false;
    m_emergencyTargetMediaId = mediaId;
    m_emergencyOperation = QStringLiteral("fallback");
    m_worship.beginEmergencyOverride();
    if (!m_backgroundPlayback.loadProgram(mediaId)) {
        m_emergencyOperation.clear();
        m_errors.report(QStringLiteral("emergency.presentation"),
                        m_backgroundPlayback.errorMessage());
        restoreEmergencyBackground();
        return false;
    }
    return true;
}

void ApplicationController::handleEmergencyBackgroundChange() {
    if (m_emergencyOperation.isEmpty()
        || m_backgroundPlayback.programMediaId() != m_emergencyTargetMediaId) {
        return;
    }

    const QString state = m_backgroundPlayback.programState();
    if (state == QStringLiteral("Error")) {
        const QString message = m_backgroundPlayback.errorMessage().isEmpty()
            ? QStringLiteral("The emergency background could not be loaded.")
            : m_backgroundPlayback.errorMessage();
        m_errors.report(QStringLiteral("emergency.presentation"), message);
        if (m_emergencyOperation == QStringLiteral("fallback")) {
            m_emergencyOperation.clear();
            restoreEmergencyBackground();
        } else {
            m_emergencyOperation.clear();
            m_programComposition.setBlackedOut(true);
        }
        return;
    }
    if (state != QStringLiteral("Ready")) {
        return;
    }

    if (m_emergencyOperation == QStringLiteral("fallback")) {
        m_graphics.setCompositionMode(QStringLiteral("Full-screen background"));
        m_programComposition.setBlackedOut(false);
        m_emergencyOperation.clear();
        return;
    }

    if (m_emergencyOperation == QStringLiteral("restore")) {
        m_emergencyOperation.clear();
        m_backgroundPlayback.setProgramLoop(m_emergencyPreviousLoop);
        m_backgroundPlayback.setProgramVolume(m_emergencyPreviousVolume);
        m_backgroundPlayback.setProgramMuted(m_emergencyPreviousMuted);
        if (m_emergencyPreviousPositionMs > 0.0) {
            m_backgroundPlayback.seekProgram(m_emergencyPreviousPositionMs);
        }
        if (m_emergencyPreviousPlaybackState != QStringLiteral("Playing")) {
            m_backgroundPlayback.pauseProgram();
        }
        m_programComposition.setBlackedOut(false);
        m_emergencyOperation.clear();
        m_emergencyFallbackActive = false;
        m_emergencyCompositionRestored = false;
        m_emergencyPreviousMediaId.clear();
        m_emergencyPreviousPlaybackState.clear();
        m_emergencyPreviousPositionMs = 0.0;
        m_emergencyPreviousVolume = 0.75;
        m_emergencyPreviousMuted = false;
        m_emergencyPreviousLoop = false;
    }
}

bool ApplicationController::restoreEmergencyBackground() {
    if (!m_emergencyFallbackActive) {
        return m_worship.quickAction(QStringLiteral("restore"));
    }

    m_emergencyOperation.clear();
    m_emergencyTargetMediaId.clear();
    if (!m_emergencyCompositionRestored) {
        if (!m_worship.quickAction(QStringLiteral("restore"))) {
            return false;
        }
        m_emergencyCompositionRestored = true;
    }
    m_programComposition.setBlackedOut(true);

    if (m_emergencyPreviousMediaId.isEmpty()) {
        m_backgroundPlayback.clearProgram();
        m_programComposition.setBlackedOut(false);
        m_emergencyFallbackActive = false;
        m_emergencyCompositionRestored = false;
        m_emergencyPreviousPlaybackState.clear();
        m_emergencyPreviousPositionMs = 0.0;
        m_emergencyPreviousVolume = 0.75;
        m_emergencyPreviousMuted = false;
        m_emergencyPreviousLoop = false;
        return true;
    }

    m_emergencyTargetMediaId = m_emergencyPreviousMediaId;
    m_emergencyOperation = QStringLiteral("restore");
    if (!m_backgroundPlayback.loadProgram(m_emergencyPreviousMediaId)) {
        m_emergencyOperation.clear();
        m_errors.report(QStringLiteral("emergency.presentation"),
                        QStringLiteral("Could not reload the previous Program background: %1")
                            .arg(m_backgroundPlayback.errorMessage()));
        return false;
    }
    return true;
}

ApplicationController::~ApplicationController() {
    shutdown();
}

bool ApplicationController::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (!m_settings.initialize(errorMessage)) {
        m_runtimeStatus = QStringLiteral("Settings unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    if (!m_mediaLibrary.initialize(errorMessage)) {
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Media library unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    if (!m_bible.initialize(errorMessage)) {
        m_mediaLibrary.shutdown();
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Bible module unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    QString graphicsError;
    if (!m_graphics.initialize(&graphicsError)) {
        m_errors.report(QStringLiteral("graphics.initialize"), graphicsError);
    }
    QString transitionsError;
    if (!m_transitions.initialize(&transitionsError)) {
        m_errors.report(QStringLiteral("transitions.initialize"), transitionsError);
    }
    if (!m_worship.initialize(errorMessage)) {
        m_bible.shutdown();
        m_mediaLibrary.shutdown();
        m_graphics.shutdown();
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Worship module unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    if (!m_gstreamer.initialize(errorMessage)) {
        m_worship.shutdown();
        m_bible.shutdown();
        m_mediaLibrary.shutdown();
        m_graphics.shutdown();
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Media runtime unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    QString receiverError;
    if (!m_receiver.initialize(&receiverError)) {
        m_errors.report(QStringLiteral("srt.receiver.unavailable"), receiverError);
    }
    QString backgroundError;
    if (!m_backgroundPlayback.initialize(&backgroundError)) {
        m_errors.report(QStringLiteral("media.background.initialize"), backgroundError);
    }
    QString scenesError;
    if (!m_scenes.initialize(&scenesError)) {
        m_errors.report(QStringLiteral("scenes.initialize"), scenesError);
    }

    QString moduleError;
    if (!m_projects.initialize(&moduleError)) {
        if (errorMessage) {
            *errorMessage = moduleError;
        }
        m_backgroundPlayback.shutdown();
        m_scenes.shutdown();
        m_transitions.shutdown();
        m_worship.shutdown();
        m_bible.shutdown();
        m_mediaLibrary.shutdown();
        m_gstreamer.shutdown();
        m_graphics.shutdown();
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Project module unavailable");
        emit runtimeStatusChanged();
        return false;
    }
    if (!m_displays.initialize(&moduleError)) {
        if (errorMessage) {
            *errorMessage = moduleError;
        }
        m_projects.shutdown();
        m_backgroundPlayback.shutdown();
        m_scenes.shutdown();
        m_transitions.shutdown();
        m_worship.shutdown();
        m_bible.shutdown();
        m_mediaLibrary.shutdown();
        m_gstreamer.shutdown();
        m_graphics.shutdown();
        m_settings.shutdown();
        m_runtimeStatus = QStringLiteral("Display module unavailable");
        emit runtimeStatusChanged();
        return false;
    }

    m_initialized = true;
    m_runtimeStatus = QStringLiteral("Foundation ready");
    emit runtimeStatusChanged();
    qCInfo(applicationControllerLog) << "Application foundation initialized.";
    return true;
}

void ApplicationController::shutdown() {
    if (!m_initialized) {
        m_presentation.shutdown();
        m_receiver.shutdown();
        m_backgroundPlayback.shutdown();
        m_scenes.shutdown();
        m_transitions.shutdown();
        m_mediaTasks.shutdown();
        m_worship.shutdown();
        m_bible.shutdown();
        m_mediaLibrary.shutdown();
        m_graphics.shutdown();
        m_settings.shutdown();
        return;
    }

    m_receiver.shutdown();
    m_backgroundPlayback.shutdown();
    m_scenes.shutdown();
    m_transitions.shutdown();
    m_mediaTasks.shutdown();
    m_presentation.shutdown();
    m_displays.shutdown();
    m_projects.shutdown();
    m_worship.shutdown();
    m_bible.shutdown();
    m_mediaLibrary.shutdown();
    m_gstreamer.shutdown();
    m_graphics.shutdown();
    m_settings.shutdown();
    m_initialized = false;
    m_runtimeStatus = QStringLiteral("Stopped");
    emit runtimeStatusChanged();
    qCInfo(applicationControllerLog) << "Application foundation shut down.";
}

QString ApplicationController::version() const {
    return QStringLiteral(SMSTUDIO_VERSION);
}

QString ApplicationController::runtimeStatus() const {
    return m_runtimeStatus;
}

ErrorManager* ApplicationController::errors() {
    return &m_errors;
}

SettingsManager* ApplicationController::settings() {
    return &m_settings;
}

ProjectManager* ApplicationController::projects() {
    return &m_projects;
}

WindowsDisplayManager* ApplicationController::displays() {
    return &m_displays;
}

GraphicsEngine* ApplicationController::graphics() {
    return &m_graphics;
}

BibleModule* ApplicationController::bible() {
    return &m_bible;
}

WorshipPresentationModule* ApplicationController::worship() {
    return &m_worship;
}

MediaLibrary* ApplicationController::mediaLibrary() {
    return &m_mediaLibrary;
}

BackgroundPlaybackEngine* ApplicationController::backgroundPlayback() {
    return &m_backgroundPlayback;
}

ProgramComposition* ApplicationController::programComposition() {
    return &m_programComposition;
}

SceneManager* ApplicationController::scenes() {
    return &m_scenes;
}

TransitionEngine* ApplicationController::transitions() {
    return &m_transitions;
}

PresentationManager* ApplicationController::presentation() {
    return &m_presentation;
}

SrtProgramReceiver* ApplicationController::receiver() {
    return &m_receiver;
}
