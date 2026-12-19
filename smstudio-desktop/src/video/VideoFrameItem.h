#pragma once

#include <QImage>
#include <QQuickPaintedItem>

class QPainter;

class VideoFrameItem : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(FillMode fillMode READ fillMode WRITE setFillMode NOTIFY fillModeChanged)
    Q_PROPERTY(QSize sourceSize READ sourceSize NOTIFY frameChanged)

public:
    enum FillMode {
        Fit,
        Fill
    };
    Q_ENUM(FillMode)

    explicit VideoFrameItem(QQuickItem* parent = nullptr);

    [[nodiscard]] FillMode fillMode() const;
    void setFillMode(FillMode fillMode);
    [[nodiscard]] QSize sourceSize() const;

    Q_INVOKABLE void setFrame(const QImage& frame);
    Q_INVOKABLE void clearFrame();
    void paint(QPainter* painter) override;

signals:
    void fillModeChanged();
    void frameChanged();

private:
    QImage m_frame;
    FillMode m_fillMode = Fit;
};
