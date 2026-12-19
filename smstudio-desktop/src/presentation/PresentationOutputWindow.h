#pragma once

#include <QQuickView>

class ProgramComposition;
class GraphicsEngine;
class SceneManager;
class QScreen;

class PresentationOutputWindow final : public QQuickView {
    Q_OBJECT

public:
    explicit PresentationOutputWindow(ProgramComposition* composition,
                                      GraphicsEngine* graphics,
                                      SceneManager* scenes);

    [[nodiscard]] bool isReady() const;
    void showOnScreen(QScreen* screen, bool fullScreen);
    void setFillMode(const QString& mode);
};
