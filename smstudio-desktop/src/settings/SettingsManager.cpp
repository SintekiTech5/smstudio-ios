#include "SettingsManager.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QJSValue>
#include <QKeySequence>
#include <QLoggingCategory>
#include <QMutexLocker>
#include <QPair>
#include <QStandardPaths>

#include <sqlite3.h>

#include <utility>

Q_LOGGING_CATEGORY(settingsManagerLog, "smstudio.settings")

namespace {
const QPair<QString, QString> EmergencyShortcutDefaults[] = {
    {QStringLiteral("shortcuts/emergencyLive"), QStringLiteral("Ctrl+Alt+Shift+1")},
    {QStringLiteral("shortcuts/emergencyAlert"), QStringLiteral("Ctrl+Alt+Shift+2")},
    {QStringLiteral("shortcuts/emergencyBlack"), QStringLiteral("Ctrl+Alt+Shift+3")},
    {QStringLiteral("shortcuts/emergencyBackground"), QStringLiteral("Ctrl+Alt+Shift+4")},
    {QStringLiteral("shortcuts/emergencyRestore"), QStringLiteral("Ctrl+Alt+Shift+5")}
};

QString sqliteError(sqlite3* database) {
    return QString::fromUtf8(database ? sqlite3_errmsg(database) : "SQLite is unavailable.");
}
}

SettingsManager::SettingsManager(QString databasePath, QObject* parent)
    : QObject(parent),
      m_databasePath(std::move(databasePath)) {}

SettingsManager::~SettingsManager() {
    close();
}

QString SettingsManager::moduleId() const {
    return QStringLiteral("settings");
}

bool SettingsManager::initialize(QString* errorMessage) {
    QMutexLocker lock(&m_mutex);
    if (m_database) {
        return true;
    }

    if (m_databasePath.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Settings database path is empty.");
        }
        return false;
    }
    if (!QDir().mkpath(QFileInfo(m_databasePath).absolutePath())) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not create the settings directory.");
        }
        return false;
    }

    const QByteArray path = QFile::encodeName(m_databasePath);
    const int openResult = sqlite3_open_v2(
        path.constData(),
        &m_database,
        SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
        nullptr);
    if (openResult != SQLITE_OK) {
        const QString message = sqliteError(m_database);
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not open settings database: %1").arg(message);
        }
        if (m_database) {
            sqlite3_close(m_database);
            m_database = nullptr;
        }
        return false;
    }

    char* rawError = nullptr;
    const char* schema =
        "PRAGMA journal_mode=WAL;"
        "PRAGMA foreign_keys=ON;"
        "CREATE TABLE IF NOT EXISTS settings ("
        "  key TEXT PRIMARY KEY NOT NULL,"
        "  value_json TEXT NOT NULL,"
        "  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP"
        ");";
    const int schemaResult = sqlite3_exec(m_database, schema, nullptr, nullptr, &rawError);
    if (schemaResult != SQLITE_OK) {
        const QString message = rawError
            ? QString::fromUtf8(rawError)
            : sqliteError(m_database);
        sqlite3_free(rawError);
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not initialize settings database: %1")
                                .arg(message);
        }
        sqlite3_close(m_database);
        m_database = nullptr;
        return false;
    }

    qCInfo(settingsManagerLog) << "SQLite settings store initialized at" << m_databasePath;
    return true;
}

void SettingsManager::shutdown() noexcept {
    close();
}

QString SettingsManager::databasePath() const {
    return m_databasePath;
}

QVariant SettingsManager::value(const QString& key, const QVariant& fallback) const {
    if (key.isEmpty()) {
        reportPersistenceError(QStringLiteral("A settings key cannot be empty."));
        return fallback;
    }

    QMutexLocker lock(&m_mutex);
    if (!m_database) {
        reportPersistenceError(QStringLiteral("Settings were read before the database initialized."));
        return fallback;
    }

    sqlite3_stmt* statement = nullptr;
    const char* query = "SELECT value_json FROM settings WHERE key = ?1;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        reportPersistenceError(QStringLiteral("Could not prepare settings lookup: %1")
                                  .arg(sqliteError(m_database)));
        return fallback;
    }
    const QByteArray encodedKey = key.toUtf8();
    sqlite3_bind_text(statement, 1, encodedKey.constData(), encodedKey.size(), SQLITE_TRANSIENT);
    const int result = sqlite3_step(statement);
    if (result == SQLITE_DONE) {
        sqlite3_finalize(statement);
        return fallback;
    }
    if (result != SQLITE_ROW) {
        const QString message = sqliteError(m_database);
        sqlite3_finalize(statement);
        reportPersistenceError(QStringLiteral("Could not read setting: %1").arg(message));
        return fallback;
    }

    const auto* rawValue = reinterpret_cast<const char*>(sqlite3_column_text(statement, 0));
    const int rawSize = sqlite3_column_bytes(statement, 0);
    const QByteArray json(rawValue, rawSize);
    sqlite3_finalize(statement);

    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(json, &parseError);
    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
        reportPersistenceError(QStringLiteral("Stored setting '%1' contains invalid JSON.").arg(key));
        return fallback;
    }
    return document.object().value(QStringLiteral("value")).toVariant();
}

bool SettingsManager::setValue(const QString& key, const QVariant& value) {
    if (key.isEmpty()) {
        reportPersistenceError(QStringLiteral("A settings key cannot be empty."));
        return false;
    }

    if (key.startsWith(QStringLiteral("shortcuts/emergency"))) {
        const QString sequenceText = value.toString().trimmed();
        if (!sequenceText.isEmpty()) {
            const QKeySequence sequence =
                QKeySequence::fromString(sequenceText, QKeySequence::PortableText);
            if (sequence.isEmpty()
                || sequence.toString(QKeySequence::PortableText)
                       .compare(sequenceText, Qt::CaseInsensitive) != 0) {
                reportPersistenceError(QStringLiteral(
                    "Enter a valid keyboard shortcut sequence or leave it blank to disable."));
                return false;
            }
            for (const auto& shortcut : EmergencyShortcutDefaults) {
                if (shortcut.first == key) {
                    continue;
                }
                const QKeySequence otherSequence = QKeySequence::fromString(
                    this->value(shortcut.first, shortcut.second).toString(),
                    QKeySequence::PortableText);
                if (!otherSequence.isEmpty() && otherSequence == sequence) {
                    reportPersistenceError(QStringLiteral(
                        "That keyboard shortcut is already assigned to another emergency action."));
                    return false;
                }
            }
        }
    }

    QVariant jsonCompatibleValue = value;
    if (value.metaType() == QMetaType::fromType<QJSValue>()) {
        const QJSValue scriptValue = value.value<QJSValue>();
        if (scriptValue.isUndefined() || scriptValue.isCallable()
            || scriptValue.isQObject()) {
            reportPersistenceError(QStringLiteral("Settings values must be JSON-compatible."));
            return false;
        }
        jsonCompatibleValue = scriptValue.toVariant();
    }

    const QByteArray json = QJsonDocument(QJsonObject{
        {QStringLiteral("value"), QJsonValue::fromVariant(jsonCompatibleValue)}
    }).toJson(QJsonDocument::Compact);

    QMutexLocker lock(&m_mutex);
    if (!m_database) {
        reportPersistenceError(QStringLiteral("Settings were written before the database initialized."));
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    const char* query =
        "INSERT INTO settings (key, value_json, updated_at) "
        "VALUES (?1, ?2, CURRENT_TIMESTAMP) "
        "ON CONFLICT(key) DO UPDATE SET "
        "value_json = excluded.value_json, updated_at = CURRENT_TIMESTAMP;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        reportPersistenceError(QStringLiteral("Could not prepare settings update: %1")
                                  .arg(sqliteError(m_database)));
        return false;
    }

    const QByteArray encodedKey = key.toUtf8();
    sqlite3_bind_text(statement, 1, encodedKey.constData(), encodedKey.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, json.constData(), json.size(), SQLITE_TRANSIENT);
    const int result = sqlite3_step(statement);
    sqlite3_finalize(statement);
    if (result != SQLITE_DONE) {
        reportPersistenceError(QStringLiteral("Could not persist setting '%1': %2")
                                  .arg(key, sqliteError(m_database)));
        return false;
    }
    emit settingChanged(key, value);
    return true;
}

bool SettingsManager::exportAll(QVariantMap* values, QString* errorMessage) const {
    if (!values) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("A settings export destination is required.");
        }
        return false;
    }
    QVariantMap exported;
    QMutexLocker lock(&m_mutex);
    if (!m_database) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Settings are unavailable for backup.");
        }
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, "SELECT key,value_json FROM settings;",
                           -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not read settings for backup: %1")
                                .arg(sqliteError(m_database));
        }
        return false;
    }
    int result = SQLITE_ROW;
    while ((result = sqlite3_step(statement)) == SQLITE_ROW) {
        const auto* keyText = reinterpret_cast<const char*>(
            sqlite3_column_text(statement, 0));
        const auto* jsonText = reinterpret_cast<const char*>(
            sqlite3_column_text(statement, 1));
        const int jsonSize = sqlite3_column_bytes(statement, 1);
        const QByteArray json(jsonText, jsonSize);
        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(json, &parseError);
        if (!keyText || !document.isObject()
            || parseError.error != QJsonParseError::NoError
            || !document.object().contains(QStringLiteral("value"))) {
            sqlite3_finalize(statement);
            if (errorMessage) {
                *errorMessage = QStringLiteral("A stored setting could not be exported.");
            }
            return false;
        }
        exported.insert(QString::fromUtf8(keyText),
                        document.object().value(QStringLiteral("value")).toVariant());
    }
    sqlite3_finalize(statement);
    if (result != SQLITE_DONE) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not finish settings backup: %1")
                                .arg(sqliteError(m_database));
        }
        return false;
    }
    *values = exported;
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool SettingsManager::importAll(const QVariantMap& values, QString* errorMessage) {
    QMutexLocker lock(&m_mutex);
    if (!m_database) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Settings are unavailable for restoration.");
        }
        return false;
    }
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        if (it.key().trimmed().isEmpty()) {
            if (errorMessage) {
                *errorMessage = QStringLiteral("A settings backup contains an empty key.");
            }
            return false;
        }
    }
    char* rawError = nullptr;
    if (sqlite3_exec(m_database, "BEGIN IMMEDIATE; DELETE FROM settings;",
                     nullptr, nullptr, &rawError) != SQLITE_OK) {
        const QString message = rawError ? QString::fromUtf8(rawError)
                                         : sqliteError(m_database);
        sqlite3_free(rawError);
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not begin settings restoration: %1")
                                .arg(message);
        }
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    const char* query =
        "INSERT INTO settings (key,value_json) VALUES (?1,?2);";
    bool success = sqlite3_prepare_v2(m_database, query, -1,
                                      &statement, nullptr) == SQLITE_OK;
    QString failure;
    if (!success) {
        failure = sqliteError(m_database);
    }
    for (auto it = values.cbegin(); success && it != values.cend(); ++it) {
        const QByteArray key = it.key().toUtf8();
        const QByteArray json = QJsonDocument(QJsonObject{
            {QStringLiteral("value"), QJsonValue::fromVariant(it.value())}
        }).toJson(QJsonDocument::Compact);
        sqlite3_reset(statement);
        sqlite3_clear_bindings(statement);
        sqlite3_bind_text(statement, 1, key.constData(), key.size(), SQLITE_TRANSIENT);
        sqlite3_bind_text(statement, 2, json.constData(), json.size(), SQLITE_TRANSIENT);
        if (sqlite3_step(statement) != SQLITE_DONE) {
            success = false;
            failure = sqliteError(m_database);
        }
    }
    if (statement) {
        sqlite3_finalize(statement);
    }
    if (success) {
        success = sqlite3_exec(m_database, "COMMIT;", nullptr, nullptr,
                               &rawError) == SQLITE_OK;
        if (!success) {
            failure = rawError ? QString::fromUtf8(rawError) : sqliteError(m_database);
            sqlite3_free(rawError);
        }
    }
    if (!success) {
        sqlite3_exec(m_database, "ROLLBACK;", nullptr, nullptr, nullptr);
        if (errorMessage) {
            *errorMessage = QStringLiteral("Settings restoration failed: %1")
                                .arg(failure);
        }
        return false;
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        emit settingChanged(it.key(), it.value());
    }
    return true;
}

void SettingsManager::close() noexcept {
    QMutexLocker lock(&m_mutex);
    if (m_database) {
        sqlite3_close(m_database);
        m_database = nullptr;
    }
}

void SettingsManager::reportPersistenceError(const QString& message) const {
    qCWarning(settingsManagerLog).noquote() << message;
    emit const_cast<SettingsManager*>(this)->persistenceError(message);
}
