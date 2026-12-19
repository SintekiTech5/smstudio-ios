#include "ProjectManager.h"

#include "bible/BibleModule.h"
#include "composition/SceneManager.h"
#include "graphics/GraphicsEngine.h"
#include "library/MediaLibrary.h"
#include "settings/SettingsManager.h"
#include "worship/WorshipPresentationModule.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>

#include <sqlite3.h>

#include <utility>

Q_LOGGING_CATEGORY(projectManagerLog, "smstudio.projects")

namespace {
constexpr int ProjectSchemaVersion = 1;
constexpr qint64 MaximumProjectSize = 128 * 1024 * 1024;
const QStringList ProjectDataTables{
    QStringLiteral("media_assets"), QStringLiteral("media_playlists"),
    QStringLiteral("media_playlist_items"), QStringLiteral("bible_collections"),
    QStringLiteral("bible_collection_passages"), QStringLiteral("bible_favorites"),
    QStringLiteral("bible_recent"), QStringLiteral("worship_announcements"),
    QStringLiteral("worship_announcement_templates"), QStringLiteral("worship_songs"),
    QStringLiteral("worship_playlists")
};

QString sqliteErrorMessage(sqlite3* database) {
    return QString::fromUtf8(database ? sqlite3_errmsg(database)
                                      : "SQLite is unavailable.");
}

bool hasTable(sqlite3* database, const QString& table) {
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(database,
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        return false;
    }
    const QByteArray name = table.toUtf8();
    sqlite3_bind_text(statement, 1, name.constData(), name.size(), SQLITE_TRANSIENT);
    const bool exists = sqlite3_step(statement) == SQLITE_ROW;
    sqlite3_finalize(statement);
    return exists;
}

bool isProjectSetting(const QString& key) {
    static const QStringList prefixes{
        QStringLiteral("display/"), QStringLiteral("graphics/"),
        QStringLiteral("transitions/"), QStringLiteral("projector/"),
        QStringLiteral("composition/"), QStringLiteral("media/"),
        QStringLiteral("bible/"), QStringLiteral("appearance/"),
        QStringLiteral("shortcuts/")
    };
    const QString normalized = key.toLower();
    if (normalized.contains(QStringLiteral("srt"))
        || normalized.contains(QStringLiteral("receiver"))
        || normalized.contains(QStringLiteral("connection"))
        || normalized.contains(QStringLiteral("pairing"))
        || normalized.contains(QStringLiteral("passphrase"))) {
        return false;
    }
    for (const QString& prefix : prefixes) {
        if (normalized.startsWith(prefix)) {
            return true;
        }
    }
    return false;
}

QString safeProjectName(const QString& name) {
    QString result = name.trimmed();
    result.replace(QRegularExpression(QStringLiteral("[<>:\"/\\\\|?*\\x00-\\x1F]")),
                   QStringLiteral("_"));
    while (result.endsWith(QLatin1Char('.')) || result.endsWith(QLatin1Char(' '))) {
        result.chop(1);
    }
    return result.left(100);
}

QString localPath(const QString& path) {
    const QUrl url(path);
    return url.isLocalFile() ? url.toLocalFile() : path;
}
}

ProjectManager::ProjectManager(SettingsManager* settings,
                               SceneManager* scenes,
                               GraphicsEngine* graphics,
                               MediaLibrary* mediaLibrary,
                               BibleModule* bible,
                               WorshipPresentationModule* worship,
                               QString projectsDirectory,
                               QObject* parent)
    : QObject(parent),
      m_settings(settings),
      m_scenes(scenes),
      m_graphics(graphics),
      m_mediaLibrary(mediaLibrary),
      m_bible(bible),
      m_worship(worship),
      m_projectsDirectory(std::move(projectsDirectory)) {
    if (m_projectsDirectory.isEmpty()) {
        m_projectsDirectory = QStandardPaths::writableLocation(
            QStandardPaths::AppDataLocation) + QStringLiteral("/projects");
    }
    m_recoveryPath = QDir(m_projectsDirectory).filePath(
        QStringLiteral("workspace.recovery"));
    m_autosaveTimer.setSingleShot(true);
    m_autosaveTimer.setInterval(700);
    connect(&m_autosaveTimer, &QTimer::timeout, this, [this] {
        QString error;
        const bool saved = m_activeProjectPath.isEmpty()
            ? writeRecovery(&error) : saveProject(&error);
        if (!saved) {
            setErrorMessage(error);
        }
    });
    if (m_scenes) {
        connect(m_scenes, &SceneManager::projectStateChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_scenes, &SceneManager::scenesChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_scenes, &SceneManager::transitionTemplatesChanged,
                this, &ProjectManager::scheduleAutosave);
    }
    if (m_graphics) {
        connect(m_graphics, &GraphicsEngine::layerPropertiesChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_graphics, &GraphicsEngine::layerCountChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_graphics, &GraphicsEngine::compositionModeChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_graphics, &GraphicsEngine::templatesChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_graphics, &GraphicsEngine::historyChanged,
                this, &ProjectManager::scheduleAutosave);
    }
    if (m_mediaLibrary) {
        connect(m_mediaLibrary, &MediaLibrary::catalogChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_mediaLibrary, &MediaLibrary::playlistsChanged,
                this, &ProjectManager::scheduleAutosave);
    }
    if (m_bible) {
        connect(m_bible, &BibleModule::collectionsChanged,
                this, &ProjectManager::scheduleAutosave);
        connect(m_bible, &BibleModule::savedPassagesChanged,
                this, &ProjectManager::scheduleAutosave);
    }
    if (m_worship) {
        connect(m_worship, &WorshipPresentationModule::libraryChanged,
                this, &ProjectManager::scheduleAutosave);
    }
    if (m_settings) {
        connect(m_settings, &SettingsManager::settingChanged,
                this, [this](const QString& key, const QVariant&) {
                    if (isProjectSetting(key)) {
                        scheduleAutosave();
                    }
                });
    }
}

QString ProjectManager::moduleId() const {
    return QStringLiteral("projects");
}

bool ProjectManager::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (!m_settings || !m_scenes || !m_graphics) {
        const QString message = QStringLiteral("Project storage dependencies are unavailable.");
        if (errorMessage) {
            *errorMessage = message;
        }
        setErrorMessage(message);
        return false;
    }
    if (!QDir().mkpath(m_projectsDirectory)) {
        const QString message = QStringLiteral("Could not create the projects directory.");
        if (errorMessage) {
            *errorMessage = message;
        }
        setErrorMessage(message);
        return false;
    }
    m_initialized = true;
    refreshProjects();
    if (QFileInfo::exists(m_recoveryPath)) {
        QString recoveryName;
        QVariantMap recoveryState;
        QString recoveryError;
        m_recoveryAvailable = readProjectFile(m_recoveryPath, &recoveryName,
                                              &recoveryState, &recoveryError);
        if (!m_recoveryAvailable) {
            setErrorMessage(QStringLiteral("A workspace recovery file could not be read: %1")
                                .arg(recoveryError));
        }
        emit recoveryChanged();
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void ProjectManager::shutdown() noexcept {
    m_autosaveTimer.stop();
    if (m_initialized) {
        QString error;
        if (!m_activeProjectPath.isEmpty()) {
            saveProject(&error);
        } else {
            writeRecovery(&error);
        }
        if (!error.isEmpty()) {
            qCWarning(projectManagerLog).noquote() << error;
        }
    }
    m_initialized = false;
}

bool ProjectManager::createProject(const QString& name, QString* errorMessage) {
    const QString cleanName = safeProjectName(name);
    if (cleanName.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Enter a valid project name.");
        }
        return false;
    }
    const QString base = QDir(m_projectsDirectory).filePath(cleanName);
    QString path = base + QStringLiteral(".smproj");
    for (int suffix = 2; QFileInfo::exists(path); ++suffix) {
        path = base + QStringLiteral(" (%1).smproj").arg(suffix);
    }
    if (!saveAsProject(path)) {
        if (errorMessage) {
            *errorMessage = m_errorMessage;
        }
        return false;
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool ProjectManager::openProject(const QString& path, QString* errorMessage) {
    const QString targetPath = QFileInfo(localPath(path)).absoluteFilePath();
    QString currentStateError;
    if (m_activeProjectPath.isEmpty()
        && !writeRecovery(&currentStateError)) {
        if (errorMessage) {
            *errorMessage = currentStateError;
        }
        setErrorMessage(currentStateError);
        return false;
    } else if (targetPath != m_activeProjectPath
               && !saveProject(&currentStateError)) {
        if (errorMessage) {
            *errorMessage = currentStateError;
        }
        setErrorMessage(currentStateError);
        return false;
    }
    QString name;
    QVariantMap state;
    QString error;
    if (!readProjectFile(path, &name, &state, &error)
        || !applyProjectState(state, &error)) {
        if (errorMessage) {
            *errorMessage = error;
        }
        setErrorMessage(error);
        return false;
    }
    m_activeProjectPath = targetPath;
    m_activeProjectName = name;
    refreshProjects();
    emit activeProjectChanged();
    setErrorMessage({});
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool ProjectManager::saveProject(QString* errorMessage) {
    if (m_activeProjectPath.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Save the workspace as a project first.");
        }
        return false;
    }
    QString error;
    const QVariantMap state = captureProjectState(&error);
    if (state.isEmpty() || !writeProjectFile(m_activeProjectPath,
                                             m_activeProjectName,
                                             state, &error)) {
        if (errorMessage) {
            *errorMessage = error;
        }
        setErrorMessage(error);
        return false;
    }
    setErrorMessage({});
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void ProjectManager::closeProject() noexcept {
    if (m_activeProjectPath.isEmpty()
        && m_activeProjectName == QStringLiteral("No project open")) {
        return;
    }
    m_activeProjectPath.clear();
    m_activeProjectName = QStringLiteral("No project open");
    emit activeProjectChanged();
}

QString ProjectManager::activeProjectName() const {
    return m_activeProjectName;
}

QString ProjectManager::activeProjectPath() const {
    return m_activeProjectPath;
}

QStringList ProjectManager::projectPaths() const {
    return m_projectPaths;
}

bool ProjectManager::recoveryAvailable() const {
    return m_recoveryAvailable;
}

QString ProjectManager::errorMessage() const {
    return m_errorMessage;
}

bool ProjectManager::saveAsProject(const QString& pathValue) {
    const QString path = normalizedProjectPath(pathValue);
    if (path.isEmpty()) {
        setErrorMessage(QStringLiteral("Choose a valid project file path."));
        return false;
    }
    QString error;
    const QVariantMap state = captureProjectState(&error);
    const QString name = QFileInfo(path).completeBaseName();
    if (state.isEmpty() || !writeProjectFile(path, name, state, &error)) {
        setErrorMessage(error);
        return false;
    }
    m_activeProjectPath = path;
    m_activeProjectName = name;
    refreshProjects();
    emit activeProjectChanged();
    setErrorMessage({});
    return true;
}

bool ProjectManager::duplicateProject(const QString& path,
                                     const QString& newName) {
    QString sourceName;
    QVariantMap state;
    QString error;
    if (!readProjectFile(path, &sourceName, &state, &error)) {
        setErrorMessage(error);
        return false;
    }
    const QString cleanName = safeProjectName(newName);
    if (cleanName.isEmpty()) {
        setErrorMessage(QStringLiteral("Enter a valid name for the duplicate project."));
        return false;
    }
    const QString target = QDir(m_projectsDirectory).filePath(
        cleanName + QStringLiteral(".smproj"));
    if (QFileInfo::exists(target)) {
        setErrorMessage(QStringLiteral("A project with that name already exists."));
        return false;
    }
    if (!writeProjectFile(target, cleanName, state, &error)) {
        setErrorMessage(error);
        return false;
    }
    refreshProjects();
    setErrorMessage({});
    return true;
}

bool ProjectManager::renameProject(const QString& newName) {
    const QString cleanName = safeProjectName(newName);
    if (m_activeProjectPath.isEmpty() || cleanName.isEmpty()) {
        setErrorMessage(QStringLiteral("Open a project and enter a valid new name."));
        return false;
    }
    const QString target = QDir(m_projectsDirectory).filePath(
        cleanName + QStringLiteral(".smproj"));
    if (QFileInfo::exists(target) && QFileInfo(target).absoluteFilePath()
            != QFileInfo(m_activeProjectPath).absoluteFilePath()) {
        setErrorMessage(QStringLiteral("A project with that name already exists."));
        return false;
    }
    QString error;
    const QVariantMap state = captureProjectState(&error);
    if (state.isEmpty() || !writeProjectFile(target, cleanName, state, &error)) {
        setErrorMessage(error);
        return false;
    }
    if (target != m_activeProjectPath && !QFile::remove(m_activeProjectPath)) {
        QFile::remove(target);
        setErrorMessage(QStringLiteral("The old project file could not be renamed."));
        return false;
    }
    m_activeProjectPath = target;
    m_activeProjectName = cleanName;
    refreshProjects();
    emit activeProjectChanged();
    setErrorMessage({});
    return true;
}

bool ProjectManager::deleteProject(const QString& pathValue) {
    const QString path = QFileInfo(pathValue).absoluteFilePath();
    const QString projectRoot = QDir(m_projectsDirectory).absolutePath()
        + QDir::separator();
    if (!path.startsWith(projectRoot, Qt::CaseInsensitive)
        || !path.endsWith(QStringLiteral(".smproj"), Qt::CaseInsensitive)) {
        setErrorMessage(QStringLiteral("Only projects in the local project library can be deleted."));
        return false;
    }
    if (!QFile::remove(path)) {
        setErrorMessage(QStringLiteral("The selected project file could not be deleted."));
        return false;
    }
    if (path == m_activeProjectPath) {
        closeProject();
    }
    refreshProjects();
    setErrorMessage({});
    return true;
}

bool ProjectManager::recoverProject() {
    QString name;
    QVariantMap state;
    QString error;
    if (!readProjectFile(m_recoveryPath, &name, &state, &error)
        || !applyProjectState(state, &error)) {
        setErrorMessage(error);
        return false;
    }
    m_activeProjectPath.clear();
    m_activeProjectName = QStringLiteral("Recovered workspace");
    emit activeProjectChanged();
    setErrorMessage({});
    return true;
}

bool ProjectManager::backupSettings(const QString& pathValue) {
    const QString path = QFileInfo(localPath(pathValue)).absoluteFilePath();
    QVariantMap values;
    QString error;
    if (!m_settings->exportAll(&values, &error)) {
        setErrorMessage(error);
        return false;
    }
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        setErrorMessage(QStringLiteral("Could not create the settings backup: %1")
                            .arg(file.errorString()));
        return false;
    }
    const QByteArray json = QJsonDocument(QJsonObject{
        {QStringLiteral("schemaVersion"), ProjectSchemaVersion},
        {QStringLiteral("settings"), QJsonObject::fromVariantMap(values)}
    }).toJson(QJsonDocument::Indented);
    if (file.write(json) != json.size() || !file.commit()) {
        setErrorMessage(QStringLiteral("Could not save the settings backup: %1")
                            .arg(file.errorString()));
        return false;
    }
    setErrorMessage({});
    return true;
}

bool ProjectManager::restoreSettings(const QString& pathValue) {
    QFile file(localPath(pathValue));
    if (!file.open(QIODevice::ReadOnly) || file.size() > MaximumProjectSize) {
        setErrorMessage(QStringLiteral("The settings backup could not be opened or is too large."));
        return false;
    }
    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !document.isObject()
        || document.object().value(QStringLiteral("schemaVersion")).toInt()
               != ProjectSchemaVersion
        || !document.object().value(QStringLiteral("settings")).isObject()) {
        setErrorMessage(QStringLiteral("The selected file is not a valid SMSTUDIO settings backup."));
        return false;
    }
    QString error;
    if (!m_settings->importAll(document.object()
                                   .value(QStringLiteral("settings"))
                                   .toObject().toVariantMap(), &error)) {
        setErrorMessage(error);
        return false;
    }
    setErrorMessage({});
    return true;
}

bool ProjectManager::createProjectFromUi(const QString& name) {
    QString error;
    const bool success = createProject(name, &error);
    if (!success) {
        setErrorMessage(error);
    }
    return success;
}

bool ProjectManager::openProjectFromUi(const QString& path) {
    QString error;
    const bool success = openProject(path, &error);
    if (!success) {
        setErrorMessage(error);
    }
    return success;
}

bool ProjectManager::saveProjectFromUi() {
    QString error;
    const bool success = saveProject(&error);
    if (!success) {
        setErrorMessage(error);
    }
    return success;
}

QVariantMap ProjectManager::captureProjectState(QString* errorMessage) const {
    if (!m_scenes || !m_settings) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Project state providers are unavailable.");
        }
        return {};
    }
    QVariantMap settingsValues;
    if (!m_settings->exportAll(&settingsValues, errorMessage)) {
        return {};
    }
    QVariantMap projectSettings;
    for (auto it = settingsValues.cbegin(); it != settingsValues.cend(); ++it) {
        if (isProjectSetting(it.key())) {
            projectSettings.insert(it.key(), it.value());
        }
    }
    const QVariantList libraryData = captureLibraryData(errorMessage);
    if (errorMessage && !errorMessage->isEmpty()) {
        return {};
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return {
        {QStringLiteral("scenes"), m_scenes->exportProjectState()},
        {QStringLiteral("settings"), projectSettings},
        {QStringLiteral("libraryData"), libraryData}
    };
}

QVariantList ProjectManager::captureLibraryData(QString* errorMessage) const {
    const QByteArray path = QFile::encodeName(m_settings->databasePath());
    sqlite3* database = nullptr;
    if (sqlite3_open_v2(path.constData(), &database,
                        SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
                        nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not read project libraries: %1")
                                .arg(sqliteErrorMessage(database));
        }
        if (database) {
            sqlite3_close(database);
        }
        return {};
    }
    sqlite3_busy_timeout(database, 10000);
    QVariantList result;
    for (const QString& table : ProjectDataTables) {
        if (!hasTable(database, table)) {
            continue;
        }
        const QByteArray query = QStringLiteral("SELECT * FROM \"%1\";")
                                     .arg(table).toUtf8();
        sqlite3_stmt* statement = nullptr;
        if (sqlite3_prepare_v2(database, query.constData(), -1,
                               &statement, nullptr) != SQLITE_OK) {
            if (errorMessage) {
                *errorMessage = QStringLiteral("Could not read project library '%1': %2")
                                    .arg(table, sqliteErrorMessage(database));
            }
            sqlite3_close(database);
            return {};
        }
        const int columnCount = sqlite3_column_count(statement);
        QVariantList rows;
        int stepResult = SQLITE_ROW;
        while ((stepResult = sqlite3_step(statement)) == SQLITE_ROW) {
            QVariantMap row;
            for (int column = 0; column < columnCount; ++column) {
                const char* rawName = sqlite3_column_name(statement, column);
                const QString columnName = QString::fromUtf8(rawName ? rawName : "");
                switch (sqlite3_column_type(statement, column)) {
                case SQLITE_INTEGER:
                    row.insert(columnName,
                               QVariant::fromValue<qlonglong>(
                                   sqlite3_column_int64(statement, column)));
                    break;
                case SQLITE_FLOAT:
                    row.insert(columnName, sqlite3_column_double(statement, column));
                    break;
                case SQLITE_TEXT: {
                    const auto* text = reinterpret_cast<const char*>(
                        sqlite3_column_text(statement, column));
                    row.insert(columnName, QString::fromUtf8(
                        text, sqlite3_column_bytes(statement, column)));
                    break;
                }
                case SQLITE_NULL:
                default:
                    row.insert(columnName, QVariant{});
                    break;
                }
            }
            rows.append(row);
        }
        sqlite3_finalize(statement);
        if (stepResult != SQLITE_DONE) {
            if (errorMessage) {
                *errorMessage = QStringLiteral("Could not finish reading project library '%1': %2")
                                    .arg(table, sqliteErrorMessage(database));
            }
            sqlite3_close(database);
            return {};
        }
        result.append(QVariantMap{
            {QStringLiteral("table"), table},
            {QStringLiteral("rows"), rows}
        });
    }
    sqlite3_close(database);
    if (errorMessage) {
        errorMessage->clear();
    }
    return result;
}

bool ProjectManager::restoreLibraryData(const QVariantList& data,
                                        QString* errorMessage) {
    QHash<QString, QVariantList> rowsByTable;
    for (const QVariant& value : data) {
        const QVariantMap entry = value.toMap();
        const QString table = entry.value(QStringLiteral("table")).toString();
        if (!ProjectDataTables.contains(table) || rowsByTable.contains(table)
            || !entry.value(QStringLiteral("rows")).canConvert<QVariantList>()) {
            if (errorMessage) {
                *errorMessage = QStringLiteral("The project contains invalid library data.");
            }
            return false;
        }
        rowsByTable.insert(table, entry.value(QStringLiteral("rows")).toList());
    }
    const QByteArray path = QFile::encodeName(m_settings->databasePath());
    sqlite3* database = nullptr;
    if (sqlite3_open_v2(path.constData(), &database,
                        SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
                        nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not restore project libraries: %1")
                                .arg(sqliteErrorMessage(database));
        }
        if (database) {
            sqlite3_close(database);
        }
        return false;
    }
    sqlite3_busy_timeout(database, 10000);
    char* rawError = nullptr;
    bool success = sqlite3_exec(database,
        "PRAGMA foreign_keys=ON; BEGIN IMMEDIATE;",
        nullptr, nullptr, &rawError) == SQLITE_OK;
    QString failure;
    if (!success) {
        failure = rawError ? QString::fromUtf8(rawError)
                           : sqliteErrorMessage(database);
        sqlite3_free(rawError);
    }
    for (auto it = ProjectDataTables.crbegin();
         success && it != ProjectDataTables.crend(); ++it) {
        if (!rowsByTable.contains(*it)) {
            continue;
        }
        if (!hasTable(database, *it)) {
            success = false;
            failure = QStringLiteral("Project library table '%1' is unavailable.")
                          .arg(*it);
            break;
        }
        const QByteArray query = QStringLiteral("DELETE FROM \"%1\";")
                                     .arg(*it).toUtf8();
        if (sqlite3_exec(database, query.constData(), nullptr, nullptr,
                         &rawError) != SQLITE_OK) {
            success = false;
            failure = rawError ? QString::fromUtf8(rawError)
                               : sqliteErrorMessage(database);
            sqlite3_free(rawError);
            rawError = nullptr;
        }
    }
    for (const QString& table : ProjectDataTables) {
        if (!success || !rowsByTable.contains(table)) {
            continue;
        }
        const QByteArray pragma = QStringLiteral("PRAGMA table_info(\"%1\");")
                                      .arg(table).toUtf8();
        sqlite3_stmt* columnsStatement = nullptr;
        if (sqlite3_prepare_v2(database, pragma.constData(), -1,
                               &columnsStatement, nullptr) != SQLITE_OK) {
            success = false;
            failure = sqliteErrorMessage(database);
            break;
        }
        QStringList columns;
        while (sqlite3_step(columnsStatement) == SQLITE_ROW) {
            const auto* name = reinterpret_cast<const char*>(
                sqlite3_column_text(columnsStatement, 1));
            columns.append(QString::fromUtf8(name ? name : ""));
        }
        sqlite3_finalize(columnsStatement);
        if (columns.isEmpty()) {
            success = false;
            failure = QStringLiteral("Project library table '%1' has no columns.")
                          .arg(table);
            break;
        }
        QStringList quotedColumns;
        QStringList placeholders;
        for (int index = 0; index < columns.size(); ++index) {
            quotedColumns.append(QStringLiteral("\"%1\"").arg(columns.at(index)));
            placeholders.append(QStringLiteral("?%1").arg(index + 1));
        }
        const QByteArray insert = QStringLiteral("INSERT INTO \"%1\" (%2) VALUES (%3);")
            .arg(table, quotedColumns.join(QLatin1Char(',')),
                 placeholders.join(QLatin1Char(','))).toUtf8();
        sqlite3_stmt* insertStatement = nullptr;
        if (sqlite3_prepare_v2(database, insert.constData(), -1,
                               &insertStatement, nullptr) != SQLITE_OK) {
            success = false;
            failure = sqliteErrorMessage(database);
            break;
        }
        for (const QVariant& value : rowsByTable.value(table)) {
            const QVariantMap row = value.toMap();
            if (row.size() != columns.size()) {
                success = false;
                failure = QStringLiteral("Project data for '%1' has an invalid row.")
                              .arg(table);
                break;
            }
            sqlite3_reset(insertStatement);
            sqlite3_clear_bindings(insertStatement);
            for (int index = 0; index < columns.size(); ++index) {
                const QVariant field = row.value(columns.at(index));
                const int parameter = index + 1;
                if (!field.isValid() || field.isNull()) {
                    sqlite3_bind_null(insertStatement, parameter);
                } else if (field.metaType().id() == QMetaType::Bool
                           || field.metaType().id() == QMetaType::Int
                           || field.metaType().id() == QMetaType::UInt
                           || field.metaType().id() == QMetaType::LongLong
                           || field.metaType().id() == QMetaType::ULongLong) {
                    sqlite3_bind_int64(insertStatement, parameter,
                                       field.toLongLong());
                } else if (field.metaType().id() == QMetaType::Double) {
                    sqlite3_bind_double(insertStatement, parameter,
                                         field.toDouble());
                } else {
                    const QByteArray text = field.toString().toUtf8();
                    sqlite3_bind_text(insertStatement, parameter,
                                      text.constData(), text.size(),
                                      SQLITE_TRANSIENT);
                }
            }
            if (success && sqlite3_step(insertStatement) != SQLITE_DONE) {
                success = false;
                failure = sqliteErrorMessage(database);
            }
        }
        sqlite3_finalize(insertStatement);
    }
    if (success) {
        success = sqlite3_exec(database, "COMMIT;", nullptr, nullptr,
                               &rawError) == SQLITE_OK;
        if (!success) {
            failure = rawError ? QString::fromUtf8(rawError)
                               : sqliteErrorMessage(database);
            sqlite3_free(rawError);
        }
    }
    if (!success) {
        sqlite3_exec(database, "ROLLBACK;", nullptr, nullptr, nullptr);
    }
    sqlite3_close(database);
    if (!success && errorMessage) {
        *errorMessage = QStringLiteral("Project library restoration failed: %1")
                            .arg(failure);
    } else if (errorMessage) {
        errorMessage->clear();
    }
    return success;
}

bool ProjectManager::applyProjectState(const QVariantMap& state,
                                      QString* errorMessage) {
    if (!state.value(QStringLiteral("scenes")).canConvert<QVariantMap>()
        || !state.value(QStringLiteral("settings")).canConvert<QVariantMap>()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The project file is missing required data.");
        }
        return false;
    }
    const QVariantMap projectSettings = state.value(
        QStringLiteral("settings")).toMap();
    for (auto it = projectSettings.cbegin(); it != projectSettings.cend(); ++it) {
        if (!isProjectSetting(it.key())) {
            if (errorMessage) {
                *errorMessage = QStringLiteral(
                    "The project contains a setting that must not be restored: %1")
                                    .arg(it.key());
            }
            return false;
        }
    }
    QVariantMap previousSettings;
    QString error;
    if (!m_settings->exportAll(&previousSettings, &error)) {
        if (errorMessage) {
            *errorMessage = error;
        }
        return false;
    }
    QVariantList previousLibraryData;
    const bool hasLibraryData = state.contains(QStringLiteral("libraryData"));
    if (hasLibraryData) {
        previousLibraryData = captureLibraryData(&error);
        if (!error.isEmpty()) {
            if (errorMessage) {
                *errorMessage = error;
            }
            return false;
        }
        if (!state.value(QStringLiteral("libraryData")).canConvert<QVariantList>()
            || !restoreLibraryData(state.value(
                    QStringLiteral("libraryData")).toList(), &error)) {
            if (errorMessage) {
                *errorMessage = error.isEmpty()
                    ? QStringLiteral("The project's media, Bible, or presentation library data is invalid.")
                    : error;
            }
            return false;
        }
        if (m_mediaLibrary && !m_mediaLibrary->rescan(&error)) {
            QString rollbackError;
            restoreLibraryData(previousLibraryData, &rollbackError);
            if (!rollbackError.isEmpty()) {
                qCWarning(projectManagerLog).noquote()
                    << "Could not roll back media library after rescan failure:"
                    << rollbackError;
            }
            if (errorMessage) {
                *errorMessage = error;
            }
            return false;
        }
    }
    m_applyingProject = true;
    for (auto it = projectSettings.cbegin(); it != projectSettings.cend(); ++it) {
        if (!m_settings->setValue(it.key(), it.value())) {
            error = QStringLiteral("Could not restore project setting '%1'.").arg(it.key());
            break;
        }
    }
    if (error.isEmpty()
        && !m_scenes->importProjectState(state.value(
                QStringLiteral("scenes")).toMap())) {
        error = QStringLiteral("The project's scenes or graphics could not be restored.");
    }
    if (!error.isEmpty()) {
        if (hasLibraryData) {
            QString rollbackError;
            if (!restoreLibraryData(previousLibraryData, &rollbackError)) {
                qCWarning(projectManagerLog).noquote()
                    << "Could not roll back project library data:" << rollbackError;
            }
            QString rescanError;
            if (m_mediaLibrary && !m_mediaLibrary->rescan(&rescanError)) {
                qCWarning(projectManagerLog).noquote()
                    << "Could not reload media after project rollback:" << rescanError;
            }
        }
        for (auto it = projectSettings.cbegin(); it != projectSettings.cend(); ++it) {
            if (previousSettings.contains(it.key())) {
                m_settings->setValue(it.key(), previousSettings.value(it.key()));
            }
        }
        m_applyingProject = false;
        if (errorMessage) {
            *errorMessage = error;
        }
        return false;
    }
    m_applyingProject = false;
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool ProjectManager::writeProjectFile(const QString& path, const QString& name,
                                      const QVariantMap& state,
                                      QString* errorMessage) const {
    const QFileInfo target(path);
    if (!QDir().mkpath(target.absolutePath())) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not create the project folder.");
        }
        return false;
    }
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not write project file: %1")
                                .arg(file.errorString());
        }
        return false;
    }
    const QByteArray json = QJsonDocument(QJsonObject{
        {QStringLiteral("schemaVersion"), ProjectSchemaVersion},
        {QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces)},
        {QStringLiteral("name"), safeProjectName(name)},
        {QStringLiteral("state"), QJsonObject::fromVariantMap(state)}
    }).toJson(QJsonDocument::Indented);
    if (json.size() > MaximumProjectSize || file.write(json) != json.size()
        || !file.commit()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Could not save project file: %1")
                                .arg(file.errorString());
        }
        return false;
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool ProjectManager::readProjectFile(const QString& path, QString* name,
                                     QVariantMap* state,
                                     QString* errorMessage) const {
    QFile file(localPath(path));
    if (!file.open(QIODevice::ReadOnly) || file.size() <= 0
        || file.size() > MaximumProjectSize) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The project file could not be opened or is too large.");
        }
        return false;
    }
    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &parseError);
    const QJsonObject root = document.object();
    if (parseError.error != QJsonParseError::NoError || !document.isObject()
        || root.value(QStringLiteral("schemaVersion")).toInt() != ProjectSchemaVersion
        || root.value(QStringLiteral("name")).toString().trimmed().isEmpty()
        || !root.value(QStringLiteral("state")).isObject()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The selected file is not a valid SMSTUDIO project.");
        }
        return false;
    }
    if (name) {
        *name = root.value(QStringLiteral("name")).toString();
    }
    if (state) {
        *state = root.value(QStringLiteral("state")).toObject().toVariantMap();
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

bool ProjectManager::writeRecovery(QString* errorMessage) {
    QString error;
    const QVariantMap state = captureProjectState(&error);
    if (state.isEmpty()
        || !writeProjectFile(m_recoveryPath, QStringLiteral("Recovery"),
                             state, &error)) {
        if (errorMessage) {
            *errorMessage = error;
        }
        return false;
    }
    if (!m_recoveryAvailable) {
        m_recoveryAvailable = true;
        emit recoveryChanged();
    }
    if (errorMessage) {
        errorMessage->clear();
    }
    return true;
}

void ProjectManager::scheduleAutosave() {
    if (m_initialized && !m_applyingProject) {
        m_autosaveTimer.start();
    }
}

void ProjectManager::refreshProjects() {
    QDir directory(m_projectsDirectory);
    QStringList paths;
    for (const QString& fileName : directory.entryList(
             {QStringLiteral("*.smproj")}, QDir::Files, QDir::Name)) {
        paths.append(directory.absoluteFilePath(fileName));
    }
    if (m_projectPaths != paths) {
        m_projectPaths = paths;
        emit projectsChanged();
    }
}

void ProjectManager::setErrorMessage(const QString& message) {
    if (m_errorMessage == message) {
        return;
    }
    m_errorMessage = message;
    emit errorMessageChanged();
    if (!message.isEmpty()) {
        emit errorOccurred(message);
    }
}

QString ProjectManager::normalizedProjectPath(const QString& pathValue) const {
    QString path = localPath(pathValue).trimmed();
    if (path.isEmpty()) {
        return {};
    }
    if (!path.endsWith(QStringLiteral(".smproj"), Qt::CaseInsensitive)) {
        path += QStringLiteral(".smproj");
    }
    return QFileInfo(path).absoluteFilePath();
}
