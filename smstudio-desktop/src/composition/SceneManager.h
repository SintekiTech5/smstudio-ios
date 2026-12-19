#pragma once

#include "transitions/TransitionEngine.h"

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class BackgroundPlaybackEngine;
class GraphicsEngine;
class ProgramComposition;
class SettingsManager;

class SceneManager final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap previewScene READ previewScene NOTIFY previewSceneChanged)
    Q_PROPERTY(QVariantMap programScene READ programScene NOTIFY programSceneChanged)
    Q_PROPERTY(QVariantMap previousProgramScene READ previousProgramScene
               NOTIFY previousProgramSceneChanged)
    Q_PROPERTY(QVariantList scenes READ scenes NOTIFY scenesChanged)
    Q_PROPERTY(QVariantList transitionTemplates READ transitionTemplates
               NOTIFY transitionTemplatesChanged)
    Q_PROPERTY(QString previewName READ previewName NOTIFY previewSceneChanged)
    Q_PROPERTY(QString programName READ programName NOTIFY programSceneChanged)
    Q_PROPERTY(bool programFrozen READ programFrozen NOTIFY programFrozenChanged)
    Q_PROPERTY(TransitionEngine* transitions READ transitions CONSTANT)

public:
    SceneManager(SettingsManager* settings,
                 GraphicsEngine* graphics,
                 ProgramComposition* composition,
                 BackgroundPlaybackEngine* backgroundPlayback,
                 TransitionEngine* transitions,
                 QObject* parent = nullptr);

    [[nodiscard]] QVariantMap previewScene() const;
    [[nodiscard]] QVariantMap programScene() const;
    [[nodiscard]] QVariantMap previousProgramScene() const;
    [[nodiscard]] QVariantList scenes() const;
    [[nodiscard]] QVariantList transitionTemplates() const;
    [[nodiscard]] QString previewName() const;
    [[nodiscard]] QString programName() const;
    [[nodiscard]] bool programFrozen() const;
    [[nodiscard]] TransitionEngine* transitions() const;

    bool initialize(QString* errorMessage);
    void shutdown();

    Q_INVOKABLE bool take(const QString& transitionStyle = QStringLiteral("Cut"),
                          int durationMs = 500);
    Q_INVOKABLE bool takeScene(const QString& sceneId,
                               const QString& transitionStyle = QStringLiteral("Cut"),
                               int durationMs = 500);
    Q_INVOKABLE bool saveScene(const QString& name);
    Q_INVOKABLE bool loadScene(const QString& sceneId);
    Q_INVOKABLE bool renameScene(const QString& sceneId, const QString& name);
    Q_INVOKABLE bool duplicateScene(const QString& sceneId);
    Q_INVOKABLE bool deleteScene(const QString& sceneId);
    Q_INVOKABLE bool moveScene(int fromIndex, int toIndex);
    Q_INVOKABLE bool saveTransitionTemplate(const QString& name,
                                            const QString& style,
                                            int durationMs);
    Q_INVOKABLE bool deleteTransitionTemplate(const QString& id);
    Q_INVOKABLE bool takeTransitionTemplate(const QString& id);
    Q_INVOKABLE bool restorePrevious(const QString& transitionStyle = QStringLiteral("Dissolve"),
                                     int durationMs = 500);
    Q_INVOKABLE void setProgramFrozen(bool frozen);
    Q_INVOKABLE void refreshPreviewFromProgram();
    Q_INVOKABLE bool setPreviewCompositionMode(const QString& mode);
    Q_INVOKABLE bool setPreviewBackgroundColor(const QString& color);
    Q_INVOKABLE bool setPreviewBackgroundGradient(const QString& startColor,
                                                  const QString& endColor,
                                                  const QString& orientation);
    Q_INVOKABLE bool syncProgramLayer(const QString& layerId);
    Q_INVOKABLE bool setPreviewTickerOverlay(const QVariantMap& ticker);
    Q_INVOKABLE bool clearPreviewScreen();
    Q_INVOKABLE bool clearPreviewTemplate();
    Q_INVOKABLE void clearPreviewScripture();
    Q_INVOKABLE void clearPreviewTickerOverlay();
    Q_INVOKABLE bool clearProgramScripture();
    Q_INVOKABLE QVariantMap exportProjectState() const;
    Q_INVOKABLE bool importProjectState(const QVariantMap& state);

signals:
    void previewSceneChanged();
    void programSceneChanged();
    void previousProgramSceneChanged();
    void scenesChanged();
    void transitionTemplatesChanged();
    void programFrozenChanged();
    void projectStateChanged();
    void errorOccurred(const QString& message);

private:
    [[nodiscard]] QVariantMap captureGraphics() const;
    [[nodiscard]] QVariantMap captureProgramState() const;
    [[nodiscard]] QVariantMap capturePreviewState() const;
    [[nodiscard]] QVariantMap normalizeScene(const QVariantMap& scene) const;
    [[nodiscard]] QString makeThumbnail(const QVariantMap& scene) const;
    [[nodiscard]] QVariantMap findScene(const QString& sceneId) const;
    void syncPreviewGraphics();
    void syncPreviewBackground();
    void syncProgramOverlays();
    void syncProgramGraphics();
    bool applySceneToProgram(const QVariantMap& scene);
    bool persistScenes();
    bool persistTransitionTemplates();
    bool validateSceneCatalog(const QVariantList& scenes,
                              QVariantList* normalized,
                              QString* errorMessage) const;

    SettingsManager* m_settings = nullptr;
    GraphicsEngine* m_graphics = nullptr;
    ProgramComposition* m_composition = nullptr;
    BackgroundPlaybackEngine* m_backgroundPlayback = nullptr;
    TransitionEngine* m_transitions = nullptr;
    QVariantMap m_previewScene;
    QVariantMap m_programScene;
    QVariantMap m_previousProgramScene;
    QVariantList m_scenes;
    QVariantList m_transitionTemplates;
    QString m_previewName = QStringLiteral("Preview");
    QString m_programName = QStringLiteral("Program");
    bool m_programFrozen = false;
    bool m_fadeToBlackPending = false;
    bool m_previewOnlyGraphicsChange = false;
    bool m_applyingScene = false;
    bool m_initialized = false;
    quint64 m_animationReplayGeneration = 0;
};
