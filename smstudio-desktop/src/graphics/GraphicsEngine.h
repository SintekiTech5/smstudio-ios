#pragma once

#include "IGraphicsEngine.h"

#include <QAbstractListModel>
#include <QHash>
#include <QImage>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>
#include <QVector>

class SettingsManager;

class GraphicsEngine final : public QAbstractListModel, public IGraphicsEngine {
    Q_OBJECT
    Q_PROPERTY(QString compositionMode READ compositionMode NOTIFY compositionModeChanged)
    Q_PROPERTY(QString backgroundColor READ backgroundColor NOTIFY compositionModeChanged)
    Q_PROPERTY(QVariantMap backgroundGradient READ backgroundGradient NOTIFY compositionModeChanged)
    Q_PROPERTY(int layerCount READ layerCount NOTIFY layerCountChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY historyChanged)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY historyChanged)
    Q_PROPERTY(QStringList templateNames READ templateNames NOTIFY templatesChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)
    Q_PROPERTY(quint64 cacheGeneration READ cacheGeneration NOTIFY cacheCleared)

public:
    explicit GraphicsEngine(SettingsManager* settings, QObject* parent = nullptr);

    [[nodiscard]] QString moduleId() const override;
    [[nodiscard]] int rowCount(const QModelIndex& parent = {}) const override;
    [[nodiscard]] QVariant data(const QModelIndex& index,
                                int role = Qt::DisplayRole) const override;
    [[nodiscard]] QHash<int, QByteArray> roleNames() const override;

    [[nodiscard]] QString compositionMode() const;
    [[nodiscard]] QString backgroundColor() const;
    [[nodiscard]] QVariantMap backgroundGradient() const;
    [[nodiscard]] int layerCount() const;
    [[nodiscard]] bool canUndo() const;
    [[nodiscard]] bool canRedo() const;
    [[nodiscard]] QStringList templateNames() const;
    [[nodiscard]] QString errorMessage() const;
    [[nodiscard]] quint64 cacheGeneration() const;
    [[nodiscard]] QImage renderOverlay(const QSize& canvasSize) const override;

    bool initialize(QString* errorMessage);
    void shutdown() noexcept;

    Q_INVOKABLE QVariantMap layerAt(int index) const;
    Q_INVOKABLE QVariantMap layerById(const QString& layerId) const;
    Q_INVOKABLE QVariantMap sceneSnapshot() const;
    Q_INVOKABLE bool restoreSceneSnapshot(const QVariantMap& snapshot);
    Q_INVOKABLE QVariantList savedTemplates() const;
    Q_INVOKABLE bool restoreSavedTemplates(const QVariantList& templates);
    Q_INVOKABLE QVariantMap addLayer(const QString& layerType);
    Q_INVOKABLE QVariantMap addImageLayer(const QString& sourceUrl);
    Q_INVOKABLE QVariantMap imageContentBounds(const QString& sourceUrl,
                                               bool trimWhitespace = false) const;
    Q_INVOKABLE bool setImageCrop(const QString& layerId, double x, double y,
                                  double width, double height);
    Q_INVOKABLE bool setLayerProperty(const QString& layerId,
                                      const QString& property,
                                      const QVariant& value);
    Q_INVOKABLE bool setLayerVisibility(const QString& layerId, bool visible);
    Q_INVOKABLE bool setLayerLocked(const QString& layerId, bool locked);
    Q_INVOKABLE bool removeLayer(const QString& layerId);
    Q_INVOKABLE bool moveLayer(int fromIndex, int toIndex);
    Q_INVOKABLE QVariantMap applyTemplate(const QString& name);
    Q_INVOKABLE bool saveTemplate(const QString& name, const QString& layerId);
    Q_INVOKABLE bool undo();
    Q_INVOKABLE bool redo();
    Q_INVOKABLE bool setCompositionMode(const QString& mode);
    Q_INVOKABLE bool setBackgroundColor(const QString& color);
    Q_INVOKABLE bool setBackgroundGradient(const QString& startColor,
                                            const QString& endColor,
                                            const QString& orientation);
    Q_INVOKABLE void clearRenderCache();

signals:
    void layerCountChanged();
    void compositionModeChanged();
    void historyChanged();
    void templatesChanged();
    void layerPropertiesChanged(const QString& layerId);
    void errorMessageChanged();
    void errorOccurred(const QString& message);
    void cacheCleared();

private:
    enum LayerRole {
        LayerIdRole = Qt::UserRole + 1,
        LayerNameRole,
        LayerTypeRole,
        ContentRole,
        SubtitleRole,
        ImageSourceRole,
        ShapeTypeRole,
        ImageWidthRole,
        ImageHeightRole,
        CropXRole,
        CropYRole,
        CropWidthRole,
        CropHeightRole,
        AspectLockedRole,
        GroupIdRole,
        ActiveAfterRole,
        ActiveDurationRole,
        AnimationRepeatRole,
        AnimationStartAtRole,
        XRole,
        YRole,
        WidthRole,
        HeightRole,
        RotationRole,
        OpacityRole,
        VisibleRole,
        LockedRole,
        FontFamilyRole,
        FontSizeRole,
        FontWeightRole,
        FontItalicRole,
        UnderlineRole,
        LineSpacingRole,
        TextColorRole,
        BackgroundColorRole,
        BorderColorRole,
        BorderWidthRole,
        OutlineEnabledRole,
        ShadowColorRole,
        ShadowBlurRole,
        ShadowXRole,
        ShadowYRole,
        AlignmentRole,
        EntranceAnimationRole,
        EntranceSlideDirectionRole,
        ExitAnimationRole,
        AnimationDurationRole,
        TickerSpeedRole,
        CountdownSecondsRole,
        CountdownEndsAtRole,
        TemplateBehaviorRole,
        BehaviorValueRole
    };

    struct Snapshot {
        QVector<QVariantMap> layers;
        QString mode;
        QString backgroundColor;
        QVariantMap backgroundGradient;
    };

    void saveSnapshot();
    void restoreSnapshot(const Snapshot& snapshot);
    void schedulePersistence();
    void persist();
    void updateCountdowns();
    void setErrorMessage(const QString& message);
    [[nodiscard]] int indexOfLayer(const QString& layerId) const;
    [[nodiscard]] QVariantMap makeLayer(const QString& layerType) const;
    [[nodiscard]] QVariantMap builtInTemplate(const QString& name) const;
    [[nodiscard]] QVariantMap normalizeLayer(const QVariantMap& layer) const;
    [[nodiscard]] Snapshot snapshot() const;

    SettingsManager* m_settings = nullptr;
    QVector<QVariantMap> m_layers;
    QVector<Snapshot> m_undoStack;
    QVector<Snapshot> m_redoStack;
    QVariantList m_savedTemplates;
    QString m_compositionMode = QStringLiteral("Camera with graphics");
    QString m_backgroundColor = QStringLiteral("#080b10");
    QVariantMap m_backgroundGradient;
    QString m_errorMessage;
    mutable QHash<QString, QImage> m_imageCache;
    QTimer m_persistenceTimer;
    QTimer m_countdownTimer;
    quint64 m_cacheGeneration = 0;
    bool m_initialized = false;
};
