#pragma once

#include "ErrorManager.h"
#include "MediaTaskExecutor.h"
#include "bible/BibleModule.h"
#include "composition/ProgramComposition.h"
#include "composition/SceneManager.h"
#include "displays/WindowsDisplayManager.h"
#include "graphics/GraphicsEngine.h"
#include "library/BackgroundPlaybackEngine.h"
#include "library/MediaLibrary.h"
#include "media/GStreamerRuntime.h"
#include "presentation/PresentationManager.h"
#include "projects/ProjectManager.h"
#include "settings/SettingsManager.h"
#include "srt/SrtProgramReceiver.h"
#include "worship/WorshipPresentationModule.h"
#include "transitions/TransitionEngine.h"

#include <QObject>
#include <QString>

class ApplicationController final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString runtimeStatus READ runtimeStatus NOTIFY runtimeStatusChanged)
    Q_PROPERTY(ErrorManager* errors READ errors CONSTANT)
    Q_PROPERTY(SettingsManager* settings READ settings CONSTANT)
    Q_PROPERTY(ProjectManager* projects READ projects CONSTANT)
    Q_PROPERTY(WindowsDisplayManager* displays READ displays CONSTANT)
    Q_PROPERTY(GraphicsEngine* graphics READ graphics CONSTANT)
    Q_PROPERTY(BibleModule* bible READ bible CONSTANT)
    Q_PROPERTY(WorshipPresentationModule* worship READ worship CONSTANT)
    Q_PROPERTY(MediaLibrary* mediaLibrary READ mediaLibrary CONSTANT)
    Q_PROPERTY(BackgroundPlaybackEngine* backgroundPlayback READ backgroundPlayback CONSTANT)
    Q_PROPERTY(ProgramComposition* programComposition READ programComposition CONSTANT)
    Q_PROPERTY(SceneManager* scenes READ scenes CONSTANT)
    Q_PROPERTY(TransitionEngine* transitions READ transitions CONSTANT)
    Q_PROPERTY(PresentationManager* presentation READ presentation CONSTANT)
    Q_PROPERTY(SrtProgramReceiver* receiver READ receiver CONSTANT)

public:
    explicit ApplicationController(const QString& settingsDatabasePath,
                                   QObject* parent = nullptr);
    ~ApplicationController() override;

    bool initialize(QString* errorMessage);
    void shutdown();
    Q_INVOKABLE void refreshWorkspace();
    // Runs one configured emergency presentation action: live, alert, black, background, or restore.
    Q_INVOKABLE bool emergencyAction(const QString& action);

    [[nodiscard]] QString version() const;
    [[nodiscard]] QString runtimeStatus() const;
    [[nodiscard]] ErrorManager* errors();
    [[nodiscard]] SettingsManager* settings();
    [[nodiscard]] ProjectManager* projects();
    [[nodiscard]] WindowsDisplayManager* displays();
    [[nodiscard]] GraphicsEngine* graphics();
    [[nodiscard]] BibleModule* bible();
    [[nodiscard]] WorshipPresentationModule* worship();
    [[nodiscard]] MediaLibrary* mediaLibrary();
    [[nodiscard]] BackgroundPlaybackEngine* backgroundPlayback();
    [[nodiscard]] ProgramComposition* programComposition();
    [[nodiscard]] SceneManager* scenes();
    [[nodiscard]] TransitionEngine* transitions();
    [[nodiscard]] PresentationManager* presentation();
    [[nodiscard]] SrtProgramReceiver* receiver();

signals:
    void runtimeStatusChanged();

private:
    void handleEmergencyBackgroundChange();
    bool restoreEmergencyBackground();

    ErrorManager m_errors;
    SettingsManager m_settings;
    MediaLibrary m_mediaLibrary;
    BibleModule m_bible;
    WindowsDisplayManager m_displays;
    ProgramComposition m_programComposition;
    GraphicsEngine m_graphics;
    WorshipPresentationModule m_worship;
    BackgroundPlaybackEngine m_backgroundPlayback;
    TransitionEngine m_transitions;
    SceneManager m_scenes;
    ProjectManager m_projects;
    PresentationManager m_presentation;
    GStreamerRuntime m_gstreamer;
    MediaTaskExecutor m_mediaTasks;
    SrtProgramReceiver m_receiver;
    QString m_emergencyOperation;
    QString m_emergencyTargetMediaId;
    QString m_emergencyPreviousMediaId;
    QString m_emergencyPreviousPlaybackState;
    double m_emergencyPreviousPositionMs = 0.0;
    double m_emergencyPreviousVolume = 0.75;
    bool m_emergencyPreviousMuted = false;
    bool m_emergencyPreviousLoop = false;
    bool m_emergencyFallbackActive = false;
    bool m_emergencyCompositionRestored = false;
    QString m_runtimeStatus = QStringLiteral("Initializing");
    bool m_initialized = false;
};
