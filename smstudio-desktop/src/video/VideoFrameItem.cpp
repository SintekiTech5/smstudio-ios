#include "VideoFrameItem.h"

#include <QPainter>

#include <algorithm>

VideoFrameItem::VideoFrameItem(QQuickItem* parent)
    : QQuickPaintedItem(parent) {
    setAntialiasing(false);
    setOpaquePainting(false);
}

VideoFrameItem::FillMode VideoFrameItem::fillMode() const {
    return m_fillMode;
}

void VideoFrameItem::setFillMode(FillMode fillMode) {
    if (m_fillMode == fillMode) {
        return;
    }
    m_fillMode = fillMode;
    emit fillModeChanged();
    update();
}

QSize VideoFrameItem::sourceSize() const {
    return m_frame.size();
}

void VideoFrameItem::setFrame(const QImage& frame) {
    if (frame.isNull()) {
        return;
    }
    m_frame = frame;
    emit frameChanged();
    update();
}

void VideoFrameItem::clearFrame() {
    if (m_frame.isNull()) {
        return;
    }
    m_frame = {};
    emit frameChanged();
    update();
}

void VideoFrameItem::paint(QPainter* painter) {
    if (m_frame.isNull() || width() <= 0 || height() <= 0) {
        return;
    }

    const QSizeF sourceSize = m_frame.size();
    const QSizeF targetSize = size();
    const qreal widthScale = targetSize.width() / sourceSize.width();
    const qreal heightScale = targetSize.height() / sourceSize.height();
    const qreal scale = m_fillMode == Fill
        ? std::max(widthScale, heightScale)
        : std::min(widthScale, heightScale);
    const QSizeF scaledSize = sourceSize * scale;
    const QRectF target((targetSize.width() - scaledSize.width()) / 2.0,
                        (targetSize.height() - scaledSize.height()) / 2.0,
                        scaledSize.width(), scaledSize.height());

    painter->save();
    painter->setClipRect(boundingRect());
    painter->setRenderHint(QPainter::SmoothPixmapTransform, true);
    painter->drawImage(target, m_frame);
    painter->restore();
}
