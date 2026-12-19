#include "SceneManager.h"

#include "AlertTickerTypography.h"
#include "ProgramComposition.h"
#include "graphics/GraphicsEngine.h"
#include "library/BackgroundPlaybackEngine.h"
#include "settings/SettingsManager.h"
#include "transitions/TransitionEngine.h"

#include <QColor>
#include <QBuffer>
#include <QImage>
#include <QIODevice>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QSet>
#include <QUuid>

namespace {
QVariantMap stripRuntimeFields(QVariantMap scene) {
    scene.remove(QStringLiteral("backgroundFrame"));
    scene.remove(QStringLiteral("cameraFrame"));
    if (scene.contains(QStringLiteral("layers"))) {
        QVariantList layers = scene.value(QStringLiteral("layers")).toList();
        for (qsizetype i = 0; i < layers.size(); ++i) {
            QVariantMap layer = layers.at(i).toMap();
            if (layer.remove(QStringLiteral("animationReplayGeneration")) > 0) {
                layers[i] = layer;
            }
        }
        scene.insert(QStringLiteral("layers"), layers);
    }
    return scene;
}

bool isKnownTransitionStyle(const QString& style) {
    static const QStringList styles{
        QStringLiteral("Cut"), QStringLiteral("Fade"),
        QStringLiteral("Fade to black"), QStringLiteral("Fade from black"),
        QStringLiteral("Dissolve"), QStringLiteral("Slide"), QStringLiteral("Wipe")
    };
    return styles.contains(style);
}

bool isEventTemplateLayer(const QVariantMap& layer) {
    return layer.value(QStringLiteral("layerName")).toString()
        .startsWith(QStringLiteral("Event template: "));
}

void clearScriptureState(QVariantMap& scene) {
    scene.insert(QStringLiteral("hasScripture"), false);
    scene.insert(QStringLiteral("scriptureState"), QVariantMap{});
    scene.insert(QStringLiteral("scriptureText"), QString());
    scene.insert(QStringLiteral("scriptureReference"), QString());
    scene.insert(QStringLiteral("scriptureShowReference"), false);
    scene.insert(QStringLiteral("scriptureOverlay"), false);
    scene.insert(QStringLiteral("scriptureAnimation"), QStringLiteral("None"));
    scene.insert(QStringLiteral("scriptureAnimationDurationMs"), 0);
}
}

SceneManager::SceneManager(SettingsManager* settings,
                           GraphicsEngine* graphics,
                           ProgramComposition* composition,
                           BackgroundPlaybackEngine* backgroundPlayback,
                           TransitionEngine* transitions,
                           QObject* parent)
    : QObject(parent),
      m_settings(settings),
      m_graphics(graphics),
      m_composition(composition),
      m_backgroundPlayback(backgroundPlayback),
      m_transitions(transitions) {
    if (m_graphics) {
        connect(m_graphics, &QAbstractItemModel::dataChanged,
                this, &SceneManager::syncPreviewGraphics);
        connect(m_graphics, &QAbstractItemModel::modelReset,
                this, &SceneManager::syncPreviewGraphics);
        connect(m_graphics, &GraphicsEngine::compositionModeChanged,
                this, &SceneManager::syncPreviewGraphics);
        connect(m_graphics, &GraphicsEngine::layerCountChanged,
                this, &SceneManager::syncPreviewGraphics);
        connect(m_graphics, &GraphicsEngine::compositionModeChanged,
                this, &SceneManager::syncProgramGraphics);
    }
    if (m_backgroundPlayback) {
        connect(m_backgroundPlayback, &BackgroundPlaybackEngine::previewChanged,
                this, &SceneManager::syncPreviewBackground);
    }
    if (m_composition) {
        connect(m_composition, &ProgramComposition::scriptureChanged,
                this, &SceneManager::syncProgramOverlays);
        connect(m_composition, &ProgramComposition::overlaysChanged,
                this, &SceneManager::syncProgramOverlays);
        connect(m_composition, &ProgramComposition::backgroundMediaChanged,
                this, [this] {
                    if (!m_applyingScene) {
                        m_programScene.insert(QStringLiteral("backgroundMediaId"),
                                              m_composition->backgroundMediaId());
                        m_programScene.insert(QStringLiteral("backgroundMediaType"),
                                              m_composition->backgroundMediaType());
                        m_programScene.insert(QStringLiteral("hasBackground"),
                                              m_composition->hasBackground());
                        emit programSceneChanged();
                    }
                });
        connect(m_composition, &ProgramComposition::backgroundFrameChanged,
                this, [this] {
                    if (!m_applyingScene && !m_programScene.isEmpty()) {
                        m_programScene.insert(QStringLiteral("backgroundFrame"),
                                              m_composition->backgroundFrame());
                        m_programScene.insert(QStringLiteral("hasBackground"),
                                              m_composition->hasBackground());
                        emit programSceneChanged();
                    }
                });
    }
    if (m_transitions) {
        connect(m_transitions, &TransitionEngine::transitionFinished,
                this, [this] {
                    if (!m_fadeToBlackPending || !m_composition) {
                        return;
                    }
                    m_fadeToBlackPending = false;
                    m_programScene.insert(QStringLiteral("blackedOut"), true);
                    m_applyingScene = true;
                    m_composition->setBlackedOut(true);
                    m_applyingScene = false;
                    emit programSceneChanged();
                });
    }
}

QVariantMap SceneManager::previewScene() const { return m_previewScene; }
QVariantMap SceneManager::programScene() const { return m_programScene; }
QVariantMap SceneManager::previousProgramScene() const { return m_previousProgramScene; }
QVariantList SceneManager::scenes() const { return m_scenes; }
QVariantList SceneManager::transitionTemplates() const { return m_transitionTemplates; }
QString SceneManager::previewName() const { return m_previewName; }
QString SceneManager::programName() const { return m_programName; }
bool SceneManager::programFrozen() const { return m_programFrozen; }
TransitionEngine* SceneManager::transitions() const { return m_transitions; }

bool SceneManager::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (!m_settings || !m_graphics || !m_composition || !m_transitions) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Scene manager dependencies are unavailable.");
        }
        return false;
    }
    m_programScene = captureProgramState();
    m_programName = QStringLiteral("Program");
    m_programScene.insert(QStringLiteral("name"), m_programName);
    m_previewScene = m_programScene;
    m_previewName = QStringLiteral("Preview");
    m_initialized = true;

    const QString encoded = m_settings->value(
        QStringLiteral("production/scenes"), QString()).toString();
    if (!encoded.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(encoded.toUtf8(),
                                                               &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
            emit errorOccurred(QStringLiteral("Saved scenes could not be parsed: %1")
                                   .arg(parseError.errorString()));
        } else {
            QString catalogError;
            if (!validateSceneCatalog(document.array().toVariantList(),
                                      &m_scenes, &catalogError)) {
                emit errorOccurred(catalogError);
                m_scenes.clear();
            }
        }
    }
    const QString templatesJson = m_settings->value(
        QStringLiteral("production/transitionTemplates"), QString()).toString();
    if (!templatesJson.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(
            templatesJson.toUtf8(), &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
            emit errorOccurred(QStringLiteral(
                "Saved transition templates could not be parsed: %1")
                                  .arg(parseError.errorString()));
        } else {
            QSet<QString> ids;
            for (const QVariant& value : document.array().toVariantList()) {
                const QVariantMap entry = value.toMap();
                const QString id = entry.value(QStringLiteral("id")).toString();
                const QString name = entry.value(QStringLiteral("name")).toString().trimmed();
                const QString style = entry.value(QStringLiteral("style")).toString();
                const int duration = entry.value(QStringLiteral("durationMs")).toInt();
                if (id.isEmpty() || ids.contains(id) || name.isEmpty()
                    || !isKnownTransitionStyle(style) || duration < 0 || duration > 10000) {
                    emit errorOccurred(QStringLiteral(
                        "A saved transition template is invalid and was skipped."));
                    continue;
                }
                ids.insert(id);
                m_transitionTemplates.append(entry);
            }
        }
    }

    if (m_backgroundPlayback
        && !m_programScene.value(QStringLiteral("backgroundMediaId"))
                .toString().isEmpty()) {
        if (!m_backgroundPlayback->loadPreview(
                m_programScene.value(QStringLiteral("backgroundMediaId")).toString())) {
            emit errorOccurred(m_backgroundPlayback->errorMessage());
        }
    }
    emit previewSceneChanged();
    emit programSceneChanged();
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void SceneManager::shutdown() {
    if (m_initialized) {
        persistScenes();
    }
    m_initialized = false;
}

QVariantMap SceneManager::captureGraphics() const {
    return m_graphics ? m_graphics->sceneSnapshot() : QVariantMap{};
}

QVariantMap SceneManager::captureProgramState() const {
    QVariantMap state = captureGraphics();
    if (!m_composition) {
        return state;
    }
    const QVariantMap scripture = m_composition->scriptureState();
    state.insert(QStringLiteral("hasScripture"),
                 !scripture.value(QStringLiteral("text")).toString().isEmpty());
    state.insert(QStringLiteral("scriptureState"), scripture);
    state.insert(QStringLiteral("scriptureText"), scripture.value(QStringLiteral("text")).toString());
    state.insert(QStringLiteral("scriptureReference"), scripture.value(QStringLiteral("reference")).toString());
    state.insert(QStringLiteral("scriptureShowReference"), scripture.value(QStringLiteral("showReference"), true).toBool());
    state.insert(QStringLiteral("scriptureOverlay"), scripture.value(QStringLiteral("overlay"), false).toBool());
    state.insert(QStringLiteral("scriptureFontFamily"), scripture.value(QStringLiteral("fontFamily"), QStringLiteral("Georgia")).toString());
    state.insert(QStringLiteral("scriptureFontSize"), scripture.value(QStringLiteral("fontSize"), 30).toInt());
    state.insert(QStringLiteral("scriptureFontWeight"), scripture.value(QStringLiteral("fontWeight"), 50).toInt());
    state.insert(QStringLiteral("scriptureTextColor"), scripture.value(QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")).toString());
    state.insert(QStringLiteral("scriptureReferenceColor"), scripture.value(QStringLiteral("referenceColor"), QStringLiteral("#FF55D6BE")).toString());
    state.insert(QStringLiteral("scriptureReferenceFontSize"), scripture.value(QStringLiteral("referenceFontSize"), 24).toInt());
    state.insert(QStringLiteral("scriptureAlignment"), scripture.value(QStringLiteral("alignment"), QStringLiteral("Center")).toString());
    state.insert(QStringLiteral("scriptureLineSpacing"), scripture.value(QStringLiteral("lineSpacing"), 1.2).toDouble());
    state.insert(QStringLiteral("scripturePanelColor"), scripture.value(QStringLiteral("panelColor"), QStringLiteral("#B3000000")).toString());
    state.insert(QStringLiteral("scriptureShadowColor"), scripture.value(QStringLiteral("shadowColor"), QStringLiteral("#99000000")).toString());
    state.insert(QStringLiteral("scriptureShadowBlur"), scripture.value(QStringLiteral("shadowBlur"), 12.0).toDouble());
    state.insert(QStringLiteral("scriptureAnimationDurationMs"), scripture.value(QStringLiteral("animationDurationMs"), 350).toInt());
    state.insert(QStringLiteral("scriptureAnimation"), scripture.value(QStringLiteral("animation"), QStringLiteral("Fade")).toString());
    state.insert(QStringLiteral("presentationCard"), m_composition->presentationCard());
    state.insert(QStringLiteral("tickerOverlay"), m_composition->tickerOverlay());
    state.insert(QStringLiteral("timerOverlay"), m_composition->timerOverlay());
    state.insert(QStringLiteral("blackedOut"), m_composition->blackedOut());
    state.insert(QStringLiteral("backgroundMediaId"), m_composition->backgroundMediaId());
    state.insert(QStringLiteral("backgroundMediaType"), m_composition->backgroundMediaType());
    state.insert(QStringLiteral("backgroundFrame"), m_composition->backgroundFrame());
    state.insert(QStringLiteral("hasBackground"), m_composition->hasBackground());
    return state;
}

QVariantMap SceneManager::capturePreviewState() const {
    QVariantMap state = m_previewScene;
    const QVariantMap graphics = captureGraphics();
    for (auto it = graphics.cbegin(); it != graphics.cend(); ++it) {
        state.insert(it.key(), it.value());
    }
    if (m_backgroundPlayback) {
        const QString previewId = m_backgroundPlayback->previewMediaId();
        if (!previewId.isEmpty() || m_previewScene.value(
                QStringLiteral("backgroundMediaId")).toString().isEmpty()) {
            state.insert(QStringLiteral("backgroundMediaId"), previewId);
            state.insert(QStringLiteral("backgroundMediaType"),
                         m_backgroundPlayback->previewMediaType());
        }
        state.insert(QStringLiteral("backgroundFrame"), m_backgroundPlayback->previewFrame());
        state.insert(QStringLiteral("hasBackground"), !previewId.isEmpty());
    }
    return state;
}

QVariantMap SceneManager::normalizeScene(const QVariantMap& scene) const {
    QVariantMap normalized = scene;
    normalized.insert(QStringLiteral("layers"),
                      scene.value(QStringLiteral("layers")).toList());
    normalized.insert(QStringLiteral("compositionMode"),
                      scene.value(QStringLiteral("compositionMode"),
                                  QStringLiteral("Camera with graphics")).toString());
    const QString color = scene.value(QStringLiteral("backgroundColor"),
                                      QStringLiteral("#080b10")).toString();
    normalized.insert(QStringLiteral("backgroundColor"),
                      QColor(color).isValid() ? color : QStringLiteral("#080b10"));
    normalized.insert(QStringLiteral("backgroundGradient"),
                      scene.value(QStringLiteral("backgroundGradient")).toMap());
    normalized.insert(QStringLiteral("scriptureState"),
                      scene.value(QStringLiteral("scriptureState")).toMap());
    normalized.insert(QStringLiteral("presentationCard"),
                      scene.value(QStringLiteral("presentationCard")).toMap());
    const QVariantMap ticker = scene.value(QStringLiteral("tickerOverlay")).toMap();
    normalized.insert(QStringLiteral("tickerOverlay"),
                      ticker.isEmpty()
                          ? QVariantMap{}
                          : AlertTickerTypography::normalize(ticker));
    normalized.insert(QStringLiteral("timerOverlay"),
                      scene.value(QStringLiteral("timerOverlay")).toMap());
    normalized.insert(QStringLiteral("hasBackground"),
                      scene.value(QStringLiteral("hasBackground"),
                                  !scene.value(QStringLiteral("backgroundMediaId"))
                                       .toString().isEmpty()).toBool());
    return normalized;
}

QString SceneManager::makeThumbnail(const QVariantMap& scene) const {
    QImage image(QSize(320, 180), QImage::Format_ARGB32_Premultiplied);
    image.fill(QColor(scene.value(QStringLiteral("backgroundColor"),
                                  QStringLiteral("#080b10")).toString()));
    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setPen(QColor(QStringLiteral("#55d6be")));
    painter.drawRoundedRect(QRectF(8, 8, 304, 164), 8, 8);
    painter.setPen(Qt::white);
    QFont titleFont(QStringLiteral("Segoe UI"));
    titleFont.setPixelSize(14);
    titleFont.setBold(true);
    painter.setFont(titleFont);
    painter.drawText(QRect(18, 18, 284, 28), Qt::AlignLeft | Qt::AlignVCenter,
                     scene.value(QStringLiteral("compositionMode")).toString());
    const QVariantMap card = scene.value(QStringLiteral("presentationCard")).toMap();
    const QVariantMap scripture = scene.value(QStringLiteral("scriptureState")).toMap();
    const QString text = !card.value(QStringLiteral("body")).toString().isEmpty()
                             ? card.value(QStringLiteral("body")).toString()
                             : scripture.value(QStringLiteral("text")).toString();
    QFont bodyFont(QStringLiteral("Segoe UI"));
    bodyFont.setPixelSize(20);
    painter.setFont(bodyFont);
    painter.drawText(QRect(20, 52, 280, 88), Qt::AlignCenter | Qt::TextWordWrap,
                     text.left(120));
    painter.end();
    return QStringLiteral("data:image/png;base64,")
           + QString::fromLatin1([&image] {
                 QByteArray bytes;
                 QBuffer buffer(&bytes);
                 buffer.open(QIODevice::WriteOnly);
                 image.save(&buffer, "PNG");
                 return bytes.toBase64();
             }());
}

QVariantMap SceneManager::findScene(const QString& sceneId) const {
    for (const QVariant& value : m_scenes) {
        const QVariantMap scene = value.toMap();
        if (scene.value(QStringLiteral("id")).toString() == sceneId) {
            return scene;
        }
    }
    return {};
}

void SceneManager::syncPreviewGraphics() {
    if (!m_initialized || m_applyingScene) {
        return;
    }
    const QVariantMap graphics = captureGraphics();
    for (auto it = graphics.cbegin(); it != graphics.cend(); ++it) {
        m_previewScene.insert(it.key(), it.value());
    }
    emit previewSceneChanged();
}

bool SceneManager::syncProgramLayer(const QString& layerId) {
    if (!m_graphics) {
        emit errorOccurred(QStringLiteral("Graphics dependencies are unavailable."));
        return false;
    }

    const QVariantMap updatedLayer = m_graphics->layerById(layerId);
    if (updatedLayer.isEmpty()) {
        return true;
    }

    QVariantList programLayers = m_programScene.value(QStringLiteral("layers")).toList();
    for (qsizetype i = 0; i < programLayers.size(); ++i) {
        const QVariantMap programLayer = programLayers.at(i).toMap();
        if (programLayer.value(QStringLiteral("layerId")).toString() != layerId) {
            continue;
        }
        if (programLayer == updatedLayer) {
            return true;
        }
        programLayers[i] = updatedLayer;
        m_programScene.insert(QStringLiteral("layers"), programLayers);
        emit programSceneChanged();
        return true;
    }
    return true;
}

void SceneManager::syncPreviewBackground() {
    if (!m_initialized || m_applyingScene || !m_backgroundPlayback) {
        return;
    }
    const QString mediaId = m_backgroundPlayback->previewMediaId();
    const QString mediaType = m_backgroundPlayback->previewMediaType();
    const bool mediaSelectionChanged =
        m_previewScene.value(QStringLiteral("backgroundMediaId")).toString() != mediaId
        || m_previewScene.value(QStringLiteral("backgroundMediaType")).toString()
               != mediaType;
    m_previewScene.insert(QStringLiteral("backgroundMediaId"), mediaId);
    m_previewScene.insert(QStringLiteral("backgroundMediaType"), mediaType);
    m_previewScene.insert(QStringLiteral("hasBackground"),
                          !mediaId.isEmpty());
    m_previewScene.insert(QStringLiteral("backgroundFrame"),
                          m_backgroundPlayback->previewFrame());
    emit previewSceneChanged();
    if (mediaSelectionChanged) {
        emit projectStateChanged();
    }
}

void SceneManager::syncProgramOverlays() {
    if (!m_initialized || m_applyingScene) {
        return;
    }
    const QVariantMap current = captureProgramState();
    bool persistentChange = false;
    static const QStringList keys{
        QStringLiteral("hasScripture"), QStringLiteral("scriptureState"),
        QStringLiteral("scriptureText"),
        QStringLiteral("scriptureReference"), QStringLiteral("scriptureShowReference"),
        QStringLiteral("scriptureOverlay"), QStringLiteral("scriptureFontFamily"),
        QStringLiteral("scriptureFontSize"), QStringLiteral("scriptureFontWeight"),
        QStringLiteral("scriptureTextColor"), QStringLiteral("scriptureReferenceColor"),
        QStringLiteral("scriptureReferenceFontSize"), QStringLiteral("scriptureAlignment"),
        QStringLiteral("scriptureLineSpacing"), QStringLiteral("scripturePanelColor"),
        QStringLiteral("scriptureShadowColor"), QStringLiteral("scriptureShadowBlur"),
        QStringLiteral("scriptureAnimationDurationMs"), QStringLiteral("scriptureAnimation"),
        QStringLiteral("presentationCard"), QStringLiteral("tickerOverlay"),
        QStringLiteral("timerOverlay"), QStringLiteral("blackedOut")
    };
    for (const QString& key : keys) {
        const QVariant previousValue = m_programScene.value(key);
        const QVariant currentValue = current.value(key);
        if (key == QStringLiteral("tickerOverlay")
            || key == QStringLiteral("timerOverlay")) {
            QVariantMap previousOverlay = previousValue.toMap();
            QVariantMap currentOverlay = currentValue.toMap();
            const QString previousText =
                previousOverlay.value(QStringLiteral("text")).toString();
            const QString currentText =
                currentOverlay.value(QStringLiteral("text")).toString();
            previousOverlay.remove(QStringLiteral("text"));
            currentOverlay.remove(QStringLiteral("text"));
            persistentChange = persistentChange
                || previousOverlay != currentOverlay
                || previousText.isEmpty() != currentText.isEmpty();
        } else {
            persistentChange = persistentChange || previousValue != currentValue;
        }
        m_programScene.insert(key, current.value(key));
    }
    emit programSceneChanged();
    if (persistentChange) {
        emit projectStateChanged();
    }
}

void SceneManager::syncProgramGraphics() {
    if (!m_initialized || m_applyingScene || m_previewOnlyGraphicsChange) {
        return;
    }
    const QVariantMap graphics = captureGraphics();
    for (auto it = graphics.cbegin(); it != graphics.cend(); ++it) {
        m_programScene.insert(it.key(), it.value());
    }
    emit programSceneChanged();
}

bool SceneManager::applySceneToProgram(const QVariantMap& scene) {
    m_applyingScene = true;
    if (m_backgroundPlayback) {
        const QString mediaId = scene.value(QStringLiteral("backgroundMediaId")).toString();
        if (mediaId.isEmpty()) {
            m_backgroundPlayback->clearProgram();
        } else {
            if (!m_backgroundPlayback->loadProgram(mediaId)) {
                m_applyingScene = false;
                emit errorOccurred(m_backgroundPlayback->errorMessage());
                return false;
            }
        }
    }
    const QVariantMap scripture = scene.value(QStringLiteral("scriptureState")).toMap();
    if (scripture.value(QStringLiteral("text")).toString().isEmpty()) {
        m_composition->clearScripture();
    } else {
        m_composition->setScripture(scripture);
    }
    const QVariantMap card = scene.value(QStringLiteral("presentationCard")).toMap();
    if (card.value(QStringLiteral("body")).toString().isEmpty()) {
        m_composition->clearPresentationCard();
    } else {
        m_composition->setPresentationCard(card);
    }
    const QVariantMap ticker = scene.value(QStringLiteral("tickerOverlay")).toMap();
    if (ticker.value(QStringLiteral("text")).toString().isEmpty()) {
        m_composition->clearTickerOverlay();
    } else {
        m_composition->setTickerOverlay(ticker);
    }
    const QVariantMap timer = scene.value(QStringLiteral("timerOverlay")).toMap();
    if (timer.value(QStringLiteral("text")).toString().isEmpty()) {
        m_composition->clearTimerOverlay();
    } else {
        m_composition->setTimerOverlay(timer);
    }
    m_composition->setBlackedOut(scene.value(QStringLiteral("blackedOut")).toBool());
    m_applyingScene = false;
    return true;
}

bool SceneManager::persistScenes() {
    if (!m_settings) {
        return false;
    }
    QJsonArray array;
    for (const QVariant& value : m_scenes) {
        QVariantMap scene = value.toMap();
        scene.insert(QStringLiteral("state"),
                     stripRuntimeFields(scene.value(QStringLiteral("state")).toMap()));
        array.append(QJsonObject::fromVariantMap(scene));
    }
    if (!m_settings->setValue(
            QStringLiteral("production/scenes"),
            QString::fromUtf8(QJsonDocument(array).toJson(QJsonDocument::Compact)))) {
        emit errorOccurred(QStringLiteral("Could not save the scene library."));
        return false;
    }
    return true;
}

bool SceneManager::persistTransitionTemplates() {
    if (!m_settings) {
        return false;
    }
    if (!m_settings->setValue(
            QStringLiteral("production/transitionTemplates"),
            QString::fromUtf8(QJsonDocument(
                QJsonArray::fromVariantList(m_transitionTemplates))
                                  .toJson(QJsonDocument::Compact)))) {
        emit errorOccurred(QStringLiteral("Could not save transition templates."));
        return false;
    }
    return true;
}

bool SceneManager::validateSceneCatalog(const QVariantList& scenesValue,
                                        QVariantList* normalized,
                                        QString* errorMessage) const {
    QVariantList result;
    QSet<QString> ids;
    for (const QVariant& value : scenesValue) {
        const QVariantMap entry = value.toMap();
        const QString id = entry.value(QStringLiteral("id")).toString();
        const QString name = entry.value(QStringLiteral("name")).toString().trimmed();
        const QVariantMap state = entry.value(QStringLiteral("state")).toMap();
        if (id.isEmpty() || ids.contains(id) || name.isEmpty()
            || state.value(QStringLiteral("layers")).toList().size() > 200) {
            if (errorMessage) {
                *errorMessage = QStringLiteral("Saved scene data contains an invalid entry.");
            }
            return false;
        }
        ids.insert(id);
        QVariantMap item = entry;
        item.insert(QStringLiteral("name"), name.left(100));
        item.insert(QStringLiteral("state"), normalizeScene(state));
        result.append(item);
    }
    if (normalized) {
        *normalized = result;
    }
    return true;
}

bool SceneManager::take(const QString& transitionStyle, int durationMs) {
    if (m_transitions->active()) {
        m_transitions->cancelTransition();
    }
    m_fadeToBlackPending = transitionStyle == QStringLiteral("Fade to black")
                           && durationMs > 0;
    QString error;
    if (!m_transitions->beginTransition(transitionStyle, durationMs, &error)) {
        m_fadeToBlackPending = false;
        emit errorOccurred(error);
        return false;
    }
    QVariantMap nextScene = capturePreviewState();
    QVariantList layers = nextScene.value(QStringLiteral("layers")).toList();
    bool hasTemplateLayers = false;
    for (qsizetype i = 0; i < layers.size(); ++i) {
        QVariantMap layer = layers.at(i).toMap();
        if (!isEventTemplateLayer(layer)) {
            continue;
        }
        layer.insert(QStringLiteral("animationReplayGeneration"),
                     QVariant::fromValue(++m_animationReplayGeneration));
        layers[i] = layer;
        hasTemplateLayers = true;
    }
    if (hasTemplateLayers) {
        nextScene.insert(QStringLiteral("layers"), layers);
    }
    bool hasBibleVerseLayer = false;
    for (const QVariant& value : nextScene.value(QStringLiteral("layers")).toList()) {
        const QVariantMap layer = value.toMap();
        if (layer.value(QStringLiteral("layerType")).toString()
                == QStringLiteral("bibleVerse")
            && layer.value(QStringLiteral("visible"), true).toBool()) {
            hasBibleVerseLayer = true;
            break;
        }
    }
    if (hasBibleVerseLayer) {
        clearScriptureState(nextScene);
        clearPreviewScripture();
    }
    if (m_programFrozen) {
        nextScene.insert(QStringLiteral("cameraFrame"),
                         m_programScene.value(QStringLiteral("cameraFrame"),
                                              m_composition->frame()));
    }
    if (m_backgroundPlayback && !nextScene.value(
            QStringLiteral("backgroundMediaId")).toString().isEmpty()) {
        nextScene.insert(QStringLiteral("backgroundFrame"),
                         m_backgroundPlayback->previewFrame());
        nextScene.insert(QStringLiteral("hasBackground"),
                         !m_backgroundPlayback->previewFrame().isNull());
    }
    if (!applySceneToProgram(nextScene)) {
        m_fadeToBlackPending = false;
        m_transitions->cancelTransition();
        return false;
    }
    if (transitionStyle == QStringLiteral("Fade from black")) {
        nextScene.insert(QStringLiteral("blackedOut"), false);
        m_composition->setBlackedOut(false);
    }
    m_previousProgramScene = m_programScene;
    m_programScene = nextScene;
    m_programScene.insert(QStringLiteral("name"), m_previewName);
    m_programName = m_previewName;
    emit previousProgramSceneChanged();
    emit programSceneChanged();
    emit projectStateChanged();
    if (transitionStyle == QStringLiteral("Fade to black") && durationMs <= 0) {
        m_programScene.insert(QStringLiteral("blackedOut"), true);
        m_composition->setBlackedOut(true);
        emit programSceneChanged();
    }
    return true;
}

bool SceneManager::takeScene(const QString& sceneId,
                             const QString& transitionStyle,
                             int durationMs) {
    if (!loadScene(sceneId)) {
        return false;
    }
    return take(transitionStyle, durationMs);
}

bool SceneManager::saveScene(const QString& nameValue) {
    const QString name = nameValue.trimmed();
    if (name.isEmpty() || name.size() > 100) {
        emit errorOccurred(QStringLiteral("Enter a scene name between 1 and 100 characters."));
        return false;
    }
    QVariantMap state = capturePreviewState();
    QVariantMap scene{
        {QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces)},
        {QStringLiteral("name"), name},
        {QStringLiteral("state"), stripRuntimeFields(state)}
    };
    scene.insert(QStringLiteral("thumbnail"), makeThumbnail(state));
    m_scenes.append(scene);
    if (!persistScenes()) {
        m_scenes.removeLast();
        return false;
    }
    emit scenesChanged();
    emit projectStateChanged();
    return true;
}

bool SceneManager::loadScene(const QString& sceneId) {
    const QVariantMap entry = findScene(sceneId);
    if (entry.isEmpty()) {
        emit errorOccurred(QStringLiteral("The selected scene is no longer available."));
        return false;
    }
    const QVariantMap state = normalizeScene(entry.value(QStringLiteral("state")).toMap());
    m_applyingScene = true;
    if (m_backgroundPlayback) {
        const QString mediaId = state.value(QStringLiteral("backgroundMediaId")).toString();
        if (mediaId.isEmpty()) {
            m_backgroundPlayback->clearPreview();
        } else if (!m_backgroundPlayback->loadPreview(mediaId)) {
            m_applyingScene = false;
            emit errorOccurred(m_backgroundPlayback->errorMessage());
            return false;
        }
    }
    if (!m_graphics->restoreSceneSnapshot(state)) {
        m_applyingScene = false;
        emit errorOccurred(m_graphics->errorMessage());
        return false;
    }
    m_previewScene = state;
    m_previewName = entry.value(QStringLiteral("name")).toString();
    m_applyingScene = false;
    emit previewSceneChanged();
    return true;
}

bool SceneManager::renameScene(const QString& sceneId, const QString& nameValue) {
    const QString name = nameValue.trimmed();
    if (name.isEmpty() || name.size() > 100) {
        emit errorOccurred(QStringLiteral("Enter a scene name between 1 and 100 characters."));
        return false;
    }
    for (int i = 0; i < m_scenes.size(); ++i) {
        const QVariantMap oldEntry = m_scenes.at(i).toMap();
        QVariantMap entry = oldEntry;
        if (entry.value(QStringLiteral("id")).toString() != sceneId) {
            continue;
        }
        entry.insert(QStringLiteral("name"), name);
        m_scenes[i] = entry;
        if (!persistScenes()) {
            m_scenes[i] = oldEntry;
            return false;
        }
        emit scenesChanged();
        emit projectStateChanged();
        return true;
    }
    emit errorOccurred(QStringLiteral("The selected scene is no longer available."));
    return false;
}

bool SceneManager::duplicateScene(const QString& sceneId) {
    QVariantMap entry = findScene(sceneId);
    if (entry.isEmpty()) {
        emit errorOccurred(QStringLiteral("The selected scene is no longer available."));
        return false;
    }
    entry.insert(QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces));
    entry.insert(QStringLiteral("name"),
                 entry.value(QStringLiteral("name")).toString().left(94)
                     + QStringLiteral(" Copy"));
    m_scenes.append(entry);
    if (!persistScenes()) {
        m_scenes.removeLast();
        return false;
    }
    emit scenesChanged();
    emit projectStateChanged();
    return true;
}

bool SceneManager::deleteScene(const QString& sceneId) {
    for (int i = 0; i < m_scenes.size(); ++i) {
        if (m_scenes.at(i).toMap().value(QStringLiteral("id")).toString() == sceneId) {
            const QVariant oldEntry = m_scenes.at(i);
            m_scenes.removeAt(i);
            if (!persistScenes()) {
                m_scenes.insert(i, oldEntry);
                return false;
            }
            emit scenesChanged();
            emit projectStateChanged();
            return true;
        }
    }
    emit errorOccurred(QStringLiteral("The selected scene is no longer available."));
    return false;
}

bool SceneManager::moveScene(int fromIndex, int toIndex) {
    if (fromIndex < 0 || fromIndex >= m_scenes.size()
        || toIndex < 0 || toIndex >= m_scenes.size()) {
        emit errorOccurred(QStringLiteral("The requested scene position is invalid."));
        return false;
    }
    if (fromIndex == toIndex) {
        return true;
    }
    m_scenes.move(fromIndex, toIndex);
    if (!persistScenes()) {
        m_scenes.move(toIndex, fromIndex);
        return false;
    }
    emit scenesChanged();
    emit projectStateChanged();
    return true;
}

bool SceneManager::saveTransitionTemplate(const QString& nameValue,
                                         const QString& style,
                                         int durationMs) {
    const QString name = nameValue.trimmed();
    if (name.isEmpty() || name.size() > 100 || !isKnownTransitionStyle(style)
        || durationMs < 0 || durationMs > 10000) {
        emit errorOccurred(QStringLiteral(
            "Enter a valid template name, transition style, and duration."));
        return false;
    }
    m_transitionTemplates.append(QVariantMap{
        {QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces)},
        {QStringLiteral("name"), name},
        {QStringLiteral("style"), style},
        {QStringLiteral("durationMs"), durationMs}
    });
    if (!persistTransitionTemplates()) {
        m_transitionTemplates.removeLast();
        return false;
    }
    emit transitionTemplatesChanged();
    emit projectStateChanged();
    return true;
}

bool SceneManager::deleteTransitionTemplate(const QString& id) {
    for (int i = 0; i < m_transitionTemplates.size(); ++i) {
        if (m_transitionTemplates.at(i).toMap()
                .value(QStringLiteral("id")).toString() == id) {
            const QVariant oldEntry = m_transitionTemplates.at(i);
            m_transitionTemplates.removeAt(i);
            if (!persistTransitionTemplates()) {
                m_transitionTemplates.insert(i, oldEntry);
                return false;
            }
            emit transitionTemplatesChanged();
            emit projectStateChanged();
            return true;
        }
    }
    emit errorOccurred(QStringLiteral("The transition template is no longer available."));
    return false;
}

bool SceneManager::takeTransitionTemplate(const QString& id) {
    for (const QVariant& value : m_transitionTemplates) {
        const QVariantMap item = value.toMap();
        if (item.value(QStringLiteral("id")).toString() == id) {
            return take(item.value(QStringLiteral("style")).toString(),
                        item.value(QStringLiteral("durationMs")).toInt());
        }
    }
    emit errorOccurred(QStringLiteral("The transition template is no longer available."));
    return false;
}

bool SceneManager::restorePrevious(const QString& transitionStyle, int durationMs) {
    if (m_previousProgramScene.isEmpty()) {
        emit errorOccurred(QStringLiteral("There is no previous programme scene to restore."));
        return false;
    }
    m_previewScene = m_previousProgramScene;
    m_previewName = m_previousProgramScene.value(QStringLiteral("name"),
                                                 QStringLiteral("Previous")).toString();
    emit previewSceneChanged();
    return take(transitionStyle, durationMs);
}

void SceneManager::setProgramFrozen(bool frozen) {
    if (m_programFrozen == frozen) {
        return;
    }
    m_programFrozen = frozen;
    if (frozen && m_composition) {
        m_programScene.insert(QStringLiteral("cameraFrame"), m_composition->frame());
    } else {
        m_programScene.remove(QStringLiteral("cameraFrame"));
    }
    emit programFrozenChanged();
    emit programSceneChanged();
    emit projectStateChanged();
}

void SceneManager::refreshPreviewFromProgram() {
    m_previewScene = m_programScene;
    m_previewName = m_programName;
    if (m_graphics) {
        const QVariantMap graphics = captureGraphics();
        for (auto it = graphics.cbegin(); it != graphics.cend(); ++it) {
            m_previewScene.insert(it.key(), it.value());
        }

    }
    emit previewSceneChanged();
    emit projectStateChanged();
}

bool SceneManager::setPreviewCompositionMode(const QString& mode) {
    m_previewOnlyGraphicsChange = true;
    const bool success = m_graphics && m_graphics->setCompositionMode(mode);
    m_previewOnlyGraphicsChange = false;
    if (success && m_previewScene.value(QStringLiteral("compositionMode")).toString()
                       != mode) {
        m_previewScene.insert(QStringLiteral("compositionMode"), mode);
        emit previewSceneChanged();
    }
    return success;
}

bool SceneManager::setPreviewBackgroundColor(const QString& color) {
    m_previewOnlyGraphicsChange = true;
    const bool success = m_graphics && m_graphics->setBackgroundColor(color);
    m_previewOnlyGraphicsChange = false;
    return success;
}

bool SceneManager::setPreviewBackgroundGradient(const QString& startColor,
                                                const QString& endColor,
                                                const QString& orientation) {
    m_previewOnlyGraphicsChange = true;
    const bool success = m_graphics
        && m_graphics->setBackgroundGradient(startColor, endColor, orientation);
    m_previewOnlyGraphicsChange = false;
    return success;
}

void SceneManager::clearPreviewScripture() {
    const QVariantMap scripture =
        m_previewScene.value(QStringLiteral("scriptureState")).toMap();
    if (m_previewScene.value(QStringLiteral("hasScripture")).toBool() == false
        && m_previewScene.value(QStringLiteral("scriptureText")).toString().isEmpty()
        && scripture.value(QStringLiteral("text")).toString().isEmpty()) {
        return;
    }
    clearScriptureState(m_previewScene);
    emit previewSceneChanged();
    emit projectStateChanged();
}

bool SceneManager::clearPreviewScreen() {
    if (!m_initialized || !m_graphics) {
        emit errorOccurred(QStringLiteral("Preview graphics are unavailable."));
        return false;
    }

    for (int i = m_graphics->layerCount() - 1; i >= 0; --i) {
        const QVariantMap layer = m_graphics->layerAt(i);
        const QString layerType =
            layer.value(QStringLiteral("layerType")).toString();
        if (layerType == QStringLiteral("ticker")
            || layerType == QStringLiteral("background")
            || isEventTemplateLayer(layer)) {
            continue;
        }
        const QString layerId = layer.value(QStringLiteral("layerId")).toString();
        if (!m_graphics->removeLayer(layerId)
            && !m_graphics->setLayerVisibility(layerId, false)) {
            const QString error = m_graphics->errorMessage();
            emit errorOccurred(error.isEmpty()
                                   ? QStringLiteral("Could not clear the Preview graphics.")
                                   : error);
            return false;
        }
    }

    clearScriptureState(m_previewScene);
    m_previewScene.insert(QStringLiteral("presentationCard"), QVariantMap{});
    m_previewScene.insert(QStringLiteral("timerOverlay"), QVariantMap{});
    m_previewScene.insert(QStringLiteral("blackedOut"), false);
    emit previewSceneChanged();
    emit projectStateChanged();
    return true;
}

bool SceneManager::clearPreviewTemplate() {
    if (!m_initialized || !m_graphics) {
        emit errorOccurred(QStringLiteral("Preview graphics are unavailable."));
        return false;
    }

    for (int i = m_graphics->layerCount() - 1; i >= 0; --i) {
        const QVariantMap layer = m_graphics->layerAt(i);
        if (!isEventTemplateLayer(layer)) {
            continue;
        }
        const QString layerId = layer.value(QStringLiteral("layerId")).toString();
        if (!m_graphics->removeLayer(layerId)
            && !m_graphics->setLayerVisibility(layerId, false)) {
            const QString error = m_graphics->errorMessage();
            emit errorOccurred(error.isEmpty()
                                   ? QStringLiteral("Could not clear the Preview template.")
                                   : error);
            return false;
        }
    }

    emit projectStateChanged();
    return true;
}

bool SceneManager::setPreviewTickerOverlay(const QVariantMap& ticker) {
    const QString text = ticker.value(QStringLiteral("text")).toString().trimmed();
    const QString direction = ticker.value(
        QStringLiteral("direction"), QStringLiteral("Left")).toString();
    const QString textColor = ticker.value(
        QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")).toString();
    const bool transparent = ticker.value(QStringLiteral("transparent")).toBool();
    const QString backgroundColor = ticker.value(
        QStringLiteral("backgroundColor"), QStringLiteral("#B3000000")).toString();
    const int speed = ticker.value(QStringLiteral("speed"), 100).toInt();
    const int fontSize = ticker.value(QStringLiteral("fontSize"), 50).toInt();
    if (text.isEmpty() || text.size() > 500
        || (direction != QStringLiteral("Left")
            && direction != QStringLiteral("Right"))
        || speed < 20 || speed > 1200 || fontSize < 14 || fontSize > 96
        || !QColor(textColor).isValid()
        || (!transparent && !QColor(backgroundColor).isValid())) {
        emit errorOccurred(QStringLiteral(
            "Check ticker text, direction, speed, font size, and colours."));
        return false;
    }

    QVariantMap normalized = AlertTickerTypography::normalize(ticker);
    const double x = qBound(0.0, ticker.value(
        QStringLiteral("x"), 0.0).toDouble(), 0.9);
    normalized.insert(QStringLiteral("visible"), true);
    normalized.insert(QStringLiteral("text"), text);
    normalized.insert(QStringLiteral("direction"), direction);
    normalized.insert(QStringLiteral("speed"), speed);
    normalized.insert(QStringLiteral("fontSize"), fontSize);
    normalized.insert(QStringLiteral("textColor"), textColor);
    normalized.insert(QStringLiteral("backgroundColor"), backgroundColor);
    normalized.insert(QStringLiteral("x"), x);
    normalized.insert(QStringLiteral("y"), qBound(0.0, ticker.value(
        QStringLiteral("y"), 0.88).toDouble(), 0.915));
    normalized.insert(QStringLiteral("width"), qBound(0.1, ticker.value(
        QStringLiteral("width"), 1.0).toDouble(), 1.0 - x));
    normalized.insert(QStringLiteral("entering"), false);
    normalized.insert(QStringLiteral("exiting"), false);
    m_previewScene.insert(QStringLiteral("tickerOverlay"), normalized);
    emit previewSceneChanged();
    emit projectStateChanged();
    return true;
}

void SceneManager::clearPreviewTickerOverlay() {
    if (m_previewScene.value(QStringLiteral("tickerOverlay")).toMap().isEmpty()) {
        return;
    }
    m_previewScene.insert(QStringLiteral("tickerOverlay"), QVariantMap{});
    emit previewSceneChanged();
    emit projectStateChanged();
}

bool SceneManager::clearProgramScripture() {
    if (!m_graphics || !m_composition) {
        emit errorOccurred(QStringLiteral("Scripture dependencies are unavailable."));
        return false;
    }

    bool sceneChanged = false;
    for (int i = m_graphics->layerCount() - 1; i >= 0; --i) {
        const QVariantMap layer = m_graphics->layerAt(i);
        if (layer.value(QStringLiteral("layerType")).toString()
            != QStringLiteral("bibleVerse")) {
            continue;
        }
        const QString layerId = layer.value(QStringLiteral("layerId")).toString();
        if (!m_graphics->removeLayer(layerId)
            && !m_graphics->setLayerVisibility(layerId, false)) {
            const QString error = m_graphics->errorMessage();
            emit errorOccurred(error.isEmpty()
                                   ? QStringLiteral("Could not clear the scripture graphics.")
                                   : error);
            return false;
        }
        sceneChanged = true;
    }

    const QVariantList oldLayers =
        m_programScene.value(QStringLiteral("layers")).toList();
    QVariantList programLayers;
    programLayers.reserve(oldLayers.size());
    for (const QVariant& value : oldLayers) {
        const QVariantMap layer = value.toMap();
        if (layer.value(QStringLiteral("layerType")).toString()
            != QStringLiteral("bibleVerse")) {
            programLayers.append(value);
        }
    }
    if (programLayers.size() != oldLayers.size()) {
        m_programScene.insert(QStringLiteral("layers"), programLayers);
        sceneChanged = true;
    }

    if (m_composition->hasScripture()) {
        m_composition->clearScripture();
        sceneChanged = true;
    }
    if (m_programScene.value(QStringLiteral("compositionMode")).toString()
        == QStringLiteral("Scripture presentation")) {
        m_programScene.insert(QStringLiteral("compositionMode"),
                              QStringLiteral("Camera with graphics"));
        sceneChanged = true;
    }
    clearPreviewScripture();
    if (sceneChanged) {
        emit programSceneChanged();
        emit projectStateChanged();
    }
    return true;
}

QVariantMap SceneManager::exportProjectState() const {
    return {
        {QStringLiteral("version"), 1},
        {QStringLiteral("scenes"), m_scenes},
        {QStringLiteral("transitionTemplates"), m_transitionTemplates},
        {QStringLiteral("previewScene"), stripRuntimeFields(capturePreviewState())},
        {QStringLiteral("graphicsTemplates"), m_graphics->savedTemplates()},
        {QStringLiteral("programScene"), stripRuntimeFields(m_programScene)},
        {QStringLiteral("previousProgramScene"),
         stripRuntimeFields(m_previousProgramScene)},
        {QStringLiteral("previewName"), m_previewName},
        {QStringLiteral("programName"), m_programName},
        {QStringLiteral("programFrozen"), m_programFrozen}
    };
}

bool SceneManager::importProjectState(const QVariantMap& state) {
    if (!m_initialized || state.value(QStringLiteral("version")).toInt() != 1) {
        emit errorOccurred(QStringLiteral("The project contains an unsupported scene version."));
        return false;
    }

    QVariantList importedScenes;
    QString validationError;
    if (!validateSceneCatalog(state.value(QStringLiteral("scenes")).toList(),
                              &importedScenes, &validationError)) {
        emit errorOccurred(validationError);
        return false;
    }
    QVariantList importedTemplates;
    QSet<QString> templateIds;
    for (const QVariant& value : state.value(
             QStringLiteral("transitionTemplates")).toList()) {
        const QVariantMap entry = value.toMap();
        const QString id = entry.value(QStringLiteral("id")).toString();
        const QString name = entry.value(QStringLiteral("name")).toString().trimmed();
        const QString style = entry.value(QStringLiteral("style")).toString();
        const int duration = entry.value(QStringLiteral("durationMs")).toInt();
        if (id.isEmpty() || templateIds.contains(id) || name.isEmpty()
            || !isKnownTransitionStyle(style) || duration < 0 || duration > 10000) {
            emit errorOccurred(QStringLiteral("The project contains an invalid transition template."));
            return false;
        }
        templateIds.insert(id);
        importedTemplates.append(QVariantMap{
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), name.left(100)},
            {QStringLiteral("style"), style},
            {QStringLiteral("durationMs"), duration}
        });
    }

    QVariantMap preview = normalizeScene(
        state.value(QStringLiteral("previewScene")).toMap());
    QVariantMap program = normalizeScene(
        state.value(QStringLiteral("programScene")).toMap());
    if (preview.isEmpty() || program.isEmpty()
        || !preview.contains(QStringLiteral("compositionMode"))
        || !program.contains(QStringLiteral("compositionMode"))) {
        emit errorOccurred(QStringLiteral("The project is missing a Preview or Program composition."));
        return false;
    }
    QVariantMap previous = normalizeScene(
        state.value(QStringLiteral("previousProgramScene")).toMap());

    const QVariantList oldScenes = m_scenes;
    const QVariantList oldTemplates = m_transitionTemplates;
    const QVariantMap oldPreview = m_previewScene;
    const QVariantMap oldProgram = m_programScene;
    const QVariantMap oldPrevious = m_previousProgramScene;
    const QVariantList oldGraphicsTemplates = m_graphics->savedTemplates();
    const QString oldPreviewName = m_previewName;

    m_scenes = importedScenes;
    if (!persistScenes()) {
        m_scenes = oldScenes;
        return false;
    }
    m_transitionTemplates = importedTemplates;
    if (!persistTransitionTemplates()) {
        m_scenes = oldScenes;
        m_transitionTemplates = oldTemplates;
        persistScenes();
        return false;
    }

    if (m_transitions && m_transitions->active()) {
        m_fadeToBlackPending = false;
        m_transitions->cancelTransition();
    }
    m_applyingScene = true;
    bool previewLoaded = true;
    if (m_backgroundPlayback) {
        const QString backgroundId =
            preview.value(QStringLiteral("backgroundMediaId")).toString();
        previewLoaded = backgroundId.isEmpty()
            ? (m_backgroundPlayback->clearPreview(), true)
            : m_backgroundPlayback->loadPreview(backgroundId);
    }
    bool graphicsLoaded = previewLoaded
        && m_graphics->restoreSceneSnapshot(preview);
    if (graphicsLoaded && state.contains(QStringLiteral("graphicsTemplates"))) {
        graphicsLoaded = m_graphics->restoreSavedTemplates(
            state.value(QStringLiteral("graphicsTemplates")).toList());
    }
    const bool programLoaded = graphicsLoaded && applySceneToProgram(program);
    if (!programLoaded) {
        m_graphics->restoreSceneSnapshot(oldPreview);
        m_graphics->restoreSavedTemplates(oldGraphicsTemplates);
        if (m_backgroundPlayback) {
            const QString oldBackgroundId =
                oldPreview.value(QStringLiteral("backgroundMediaId")).toString();
            if (oldBackgroundId.isEmpty()) {
                m_backgroundPlayback->clearPreview();
            } else {
                m_backgroundPlayback->loadPreview(oldBackgroundId);
            }
            applySceneToProgram(oldProgram);
        }
        m_scenes = oldScenes;
        m_transitionTemplates = oldTemplates;
        persistScenes();
        persistTransitionTemplates();
        m_applyingScene = false;
        if (!previewLoaded && m_backgroundPlayback) {
            emit errorOccurred(m_backgroundPlayback->errorMessage());
        } else if (!graphicsLoaded) {
            emit errorOccurred(m_graphics->errorMessage());
        }
        return false;
    }
    m_applyingScene = false;

    m_previewScene = preview;
    m_programScene = program;
    m_previousProgramScene = previous;
    m_previewName = state.value(QStringLiteral("previewName"),
                                QStringLiteral("Preview")).toString();
    m_programName = state.value(QStringLiteral("programName"),
                                QStringLiteral("Program")).toString();
    m_previewScene.insert(QStringLiteral("name"), m_previewName);
    m_programScene.insert(QStringLiteral("name"), m_programName);
    m_programFrozen = state.value(QStringLiteral("programFrozen")).toBool();
    if (m_programFrozen && m_composition) {
        m_programScene.insert(QStringLiteral("cameraFrame"), m_composition->frame());
    }
    emit scenesChanged();
    emit transitionTemplatesChanged();
    emit previewSceneChanged();
    emit programSceneChanged();
    emit previousProgramSceneChanged();
    emit programFrozenChanged();
    return true;
}
