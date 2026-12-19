#pragma once

#include "ISettingsStore.h"

#include <QObject>
#include <QMutex>
#include <QVariantMap>

struct sqlite3;

class SettingsManager final : public QObject, public ISettingsStore {
    Q_OBJECT
    Q_PROPERTY(QString databasePath READ databasePath CONSTANT)

public:
    explicit SettingsManager(QString databasePath, QObject* parent = nullptr);
    ~SettingsManager() override;

    [[nodiscard]] QString moduleId() const override;
    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;

    [[nodiscard]] QString databasePath() const;
    Q_INVOKABLE [[nodiscard]] QVariant value(const QString& key,
                                             const QVariant& fallback = {}) const override;
    Q_INVOKABLE bool setValue(const QString& key, const QVariant& value) override;
    [[nodiscard]] bool exportAll(QVariantMap* values,
                                 QString* errorMessage = nullptr) const;
    bool importAll(const QVariantMap& values,
                   QString* errorMessage = nullptr);

signals:
    void persistenceError(const QString& message);
    void settingChanged(const QString& key, const QVariant& value);

private:
    void close() noexcept;
    void reportPersistenceError(const QString& message) const;

    QString m_databasePath;
    mutable QMutex m_mutex;
    sqlite3* m_database = nullptr;
};
