#pragma once

#include <QObject>
#include <QPointer>
#include <QStringList>

#include <QHash>

class ProgramComposition;
class GraphicsEngine;
class PresentationOutputWindow;
class QScreen;
class SceneManager;
class WindowsDisplayManager;

class PresentationManager final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode NOTIFY configurationChanged)
    Q_PROPERTY(QStringList selectedDisplayIds READ selectedDisplayIds
               NOTIFY configurationChanged)
    Q_PROPERTY(QString fillMode READ fillMode NOTIFY configurationChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(int activeOutputCount READ activeOutputCount NOTIFY statusChanged)

public:
    explicit PresentationManager(WindowsDisplayManager* displayManager,
                                 ProgramComposition* composition,
                                 GraphicsEngine* graphics,
                                 SceneManager* scenes = nullptr,
                                 QObject* parent = nullptr);
    ~PresentationManager() override;

    [[nodiscard]] QString mode() const;
    [[nodiscard]] QStringList selectedDisplayIds() const;
    [[nodiscard]] QString fillMode() const;
    [[nodiscard]] QString status() const;
    [[nodiscard]] int activeOutputCount() const;

    void setControlScreen(QScreen* screen);
    Q_INVOKABLE void setMode(const QString& mode);
    Q_INVOKABLE void setSelectedDisplayIds(const QStringList& displayIds);
    Q_INVOKABLE void setFillMode(const QString& fillMode);
    Q_INVOKABLE void shutdown();

signals:
    void configurationChanged();
    void statusChanged();

private:
    void synchronizeOutputs();
    void closeOutputs();

    WindowsDisplayManager* m_displayManager = nullptr;
    ProgramComposition* m_composition = nullptr;
    GraphicsEngine* m_graphics = nullptr;
    SceneManager* m_scenes = nullptr;
    QPointer<QScreen> m_controlScreen;
    QHash<QString, PresentationOutputWindow*> m_windows;
    QString m_mode = QStringLiteral("Disabled");
    QStringList m_selectedDisplayIds;
    QString m_fillMode = QStringLiteral("Fit");
    QString m_status = QStringLiteral("Output disabled");
};
