#pragma once

#include "IDisplayManager.h"

#include <QByteArray>
#include <QHash>
#include <QObject>
#include <QMetaObject>
#include <QStringList>

class QScreen;

class WindowsDisplayManager final : public QObject, public IDisplayManager {
    Q_OBJECT
    Q_PROPERTY(int displayCount READ displayCount NOTIFY displaysChanged)
    Q_PROPERTY(QVariantList displays READ displays NOTIFY displaysChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)

public:
    explicit WindowsDisplayManager(QObject* parent = nullptr);

    [[nodiscard]] QString moduleId() const override;
    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;
    [[nodiscard]] QVariantList enumerateDisplays() const override;
    [[nodiscard]] QVariantList displays() const;
    [[nodiscard]] int displayCount() const;
    [[nodiscard]] QString errorMessage() const;
    [[nodiscard]] QScreen* screenForId(const QString& displayId) const;

    Q_INVOKABLE void refreshDisplays();
    Q_INVOKABLE bool setDisplayMode(const QString& displayId,
                                    int width,
                                    int height,
                                    int refreshRate);
    Q_INVOKABLE void restoreDisplayMode(const QString& displayId);
    void restoreDisplayModes();

signals:
    void displaysChanged();
    void errorMessageChanged();
    void displayError(const QString& message);

private:
    void setErrorMessage(const QString& message);

    QVariantList m_displays;
    QString m_errorMessage;
    QHash<QString, QByteArray> m_originalDisplayModes;
    QList<QMetaObject::Connection> m_screenConnections;
    QMetaObject::Connection m_screenAddedConnection;
    QMetaObject::Connection m_screenRemovedConnection;
};
