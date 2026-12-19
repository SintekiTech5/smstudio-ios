#pragma once

#include "IProjectStore.h"

#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class GraphicsEngine;
class MediaLibrary;
class BibleModule;
class SceneManager;
class SettingsManager;
class WorshipPresentationModule;

class ProjectManager final : public QObject, public IProjectStore {
    Q_OBJECT
    Q_PROPERTY(QString activeProjectName READ activeProjectName NOTIFY activeProjectChanged)
    Q_PROPERTY(QString activeProjectPath READ activeProjectPath NOTIFY activeProjectChanged)
    Q_PROPERTY(QStringList projectPaths READ projectPaths NOTIFY projectsChanged)
    Q_PROPERTY(bool recoveryAvailable READ recoveryAvailable NOTIFY recoveryChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)

public:
    explicit ProjectManager(SettingsManager* settings = nullptr,
                            SceneManager* scenes = nullptr,
                            GraphicsEngine* graphics = nullptr,
                            MediaLibrary* mediaLibrary = nullptr,
                            BibleModule* bible = nullptr,
                            WorshipPresentationModule* worship = nullptr,
                            QString projectsDirectory = {},
                            QObject* parent = nullptr);

    [[nodiscard]] QString moduleId() const override;
    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;
    bool createProject(const QString& name, QString* errorMessage) override;
    bool openProject(const QString& path, QString* errorMessage) override;
    bool saveProject(QString* errorMessage) override;
    void closeProject() noexcept override;

    [[nodiscard]] QString activeProjectName() const;
    [[nodiscard]] QString activeProjectPath() const;
    [[nodiscard]] QStringList projectPaths() const;
    [[nodiscard]] bool recoveryAvailable() const;
    [[nodiscard]] QString errorMessage() const;

    Q_INVOKABLE bool saveAsProject(const QString& path);
    Q_INVOKABLE bool duplicateProject(const QString& path,
                                      const QString& newName);
    Q_INVOKABLE bool renameProject(const QString& newName);
    Q_INVOKABLE bool deleteProject(const QString& path);
    Q_INVOKABLE bool recoverProject();
    Q_INVOKABLE bool backupSettings(const QString& path);
    Q_INVOKABLE bool restoreSettings(const QString& path);
    Q_INVOKABLE bool createProjectFromUi(const QString& name);
    Q_INVOKABLE bool openProjectFromUi(const QString& path);
    Q_INVOKABLE bool saveProjectFromUi();

signals:
    void activeProjectChanged();
    void projectsChanged();
    void recoveryChanged();
    void errorMessageChanged();
    void errorOccurred(const QString& message);

private:
    [[nodiscard]] QVariantMap captureProjectState(QString* errorMessage) const;
    [[nodiscard]] QVariantList captureLibraryData(QString* errorMessage) const;
    bool restoreLibraryData(const QVariantList& data, QString* errorMessage);
    bool applyProjectState(const QVariantMap& state, QString* errorMessage);
    bool writeProjectFile(const QString& path, const QString& name,
                          const QVariantMap& state, QString* errorMessage) const;
    bool readProjectFile(const QString& path, QString* name,
                         QVariantMap* state, QString* errorMessage) const;
    bool writeRecovery(QString* errorMessage);
    void scheduleAutosave();
    void refreshProjects();
    void setErrorMessage(const QString& message);
    [[nodiscard]] QString normalizedProjectPath(const QString& path) const;

    SettingsManager* m_settings = nullptr;
    SceneManager* m_scenes = nullptr;
    GraphicsEngine* m_graphics = nullptr;
    MediaLibrary* m_mediaLibrary = nullptr;
    BibleModule* m_bible = nullptr;
    WorshipPresentationModule* m_worship = nullptr;
    QString m_projectsDirectory;
    QString m_recoveryPath;
    QString m_activeProjectPath;
    QStringList m_projectPaths;
    QString m_activeProjectName = QStringLiteral("No project open");
    QString m_errorMessage;
    QTimer m_autosaveTimer;
    bool m_recoveryAvailable = false;
    bool m_applyingProject = false;
    bool m_initialized = false;
};
