#include "WorshipPresentationModule.h"

#include "composition/AlertTickerTypography.h"
#include "composition/ProgramComposition.h"
#include "graphics/GraphicsEngine.h"

#include <QColor>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrl>
#include <QUuid>

#include <sqlite3.h>

#include <algorithm>

static void initializeDefaultSongResource() {
    Q_INIT_RESOURCE(default_song_library);
}

namespace {
QString columnText(sqlite3_stmt* statement, int column) {
    const auto* value = sqlite3_column_text(statement, column);
    return value ? QString::fromUtf8(
                       reinterpret_cast<const char*>(value),
                       sqlite3_column_bytes(statement, column))
                 : QString();
}

bool bindText(sqlite3_stmt* statement, int index, const QString& value) {
    const QByteArray utf8 = value.toUtf8();
    return sqlite3_bind_text(statement, index, utf8.constData(), utf8.size(),
                             SQLITE_TRANSIENT) == SQLITE_OK;
}

QVariantMap mapFromJson(const QString& json) {
    const QJsonDocument document = QJsonDocument::fromJson(json.toUtf8());
    return document.isObject() ? document.object().toVariantMap() : QVariantMap{};
}

QVariantList listFromJson(const QString& json) {
    const QJsonDocument document = QJsonDocument::fromJson(json.toUtf8());
    return document.isArray() ? document.array().toVariantList() : QVariantList{};
}

QString jsonForMap(const QVariantMap& map) {
    return QString::fromUtf8(
        QJsonDocument(QJsonObject::fromVariantMap(map))
            .toJson(QJsonDocument::Compact));
}

QString jsonForList(const QVariantList& list) {
    return QString::fromUtf8(
        QJsonDocument(QJsonArray::fromVariantList(list))
            .toJson(QJsonDocument::Compact));
}

QVariantMap templateValue(const QString& name, const QString& background,
                          const QString& foreground, int fontSize,
                          bool fullScreen) {
    return {
        {QStringLiteral("name"), name},
        {QStringLiteral("backgroundColor"), background},
        {QStringLiteral("textColor"), foreground},
        {QStringLiteral("fontFamily"), QStringLiteral("Segoe UI")},
        {QStringLiteral("fontSize"), fontSize},
        {QStringLiteral("fullScreen"), fullScreen},
        {QStringLiteral("alignment"), QStringLiteral("Center")}
    };
}
}

WorshipPresentationModule::WorshipPresentationModule(
    QString databasePath, ProgramComposition* composition,
    GraphicsEngine* graphics, QObject* parent)
    : QObject(parent),
      m_databasePath(std::move(databasePath)),
      m_composition(composition),
      m_graphics(graphics) {
    m_playlistTimer.setSingleShot(true);
    connect(&m_playlistTimer, &QTimer::timeout,
            this, &WorshipPresentationModule::advancePlaylist);
    m_scheduleTimer.setInterval(1000);
    connect(&m_scheduleTimer, &QTimer::timeout,
            this, &WorshipPresentationModule::checkScheduledAnnouncements);
    m_scheduledDisplayTimer.setSingleShot(true);
    connect(&m_scheduledDisplayTimer, &QTimer::timeout,
            this, &WorshipPresentationModule::displayNextScheduledAnnouncement);
    m_clockTimer.setInterval(250);
    connect(&m_clockTimer, &QTimer::timeout,
            this, &WorshipPresentationModule::updateTimerDisplay);
    m_tickerEntryTimer.setSingleShot(true);
    connect(&m_tickerEntryTimer, &QTimer::timeout, this, [this] {
        m_activeTicker.insert(QStringLiteral("entering"), false);
        m_composition->setTickerOverlay(m_activeTicker);
    });
    m_tickerExitTimer.setSingleShot(true);
    connect(&m_tickerExitTimer, &QTimer::timeout, this, [this] {
        m_activeTicker.clear();
        m_composition->clearTickerOverlay();
        emit tickerChanged();
    });
}

WorshipPresentationModule::~WorshipPresentationModule() {
    shutdown();
}

QVariantList WorshipPresentationModule::announcements() const {
    QVariantList result = queryRows(
        "SELECT id,title,body,style_json,scheduled_at FROM worship_announcements "
        "ORDER BY title COLLATE NOCASE;");
    for (QVariant& value : result) {
        QVariantMap row = value.toMap();
        row.insert(QStringLiteral("style"),
                   mapFromJson(row.take(QStringLiteral("style_json")).toString()));
        value = row;
    }
    return result;
}

QVariantList WorshipPresentationModule::announcementTemplates() const {
    QVariantList result = queryRows(
        "SELECT name,title,body,style_json FROM worship_announcement_templates "
        "ORDER BY name COLLATE NOCASE;");
    for (QVariant& value : result) {
        QVariantMap row = value.toMap();
        row.insert(QStringLiteral("style"),
                   mapFromJson(row.take(QStringLiteral("style_json")).toString()));
        value = row;
    }
    return result;
}

QVariantList WorshipPresentationModule::songs() const {
    QVariantList result = queryRows(
        "SELECT id,title,slides_json,style_json FROM worship_songs "
        "ORDER BY title COLLATE NOCASE;");
    for (QVariant& value : result) {
        QVariantMap row = value.toMap();
        row.insert(QStringLiteral("slides"),
                   listFromJson(row.take(QStringLiteral("slides_json")).toString()));
        row.insert(QStringLiteral("style"),
                   mapFromJson(row.take(QStringLiteral("style_json")).toString()));
        value = row;
    }
    return result;
}

QVariantList WorshipPresentationModule::playlists() const {
    QVariantList result = queryRows(
        "SELECT id,name,kind,items_json FROM worship_playlists "
        "ORDER BY name COLLATE NOCASE;");
    for (QVariant& value : result) {
        QVariantMap row = value.toMap();
        row.insert(QStringLiteral("items"),
                   listFromJson(row.take(QStringLiteral("items_json")).toString()));
        value = row;
    }
    return result;
}

QVariantList WorshipPresentationModule::eventTemplates() const {
    return {
        templateValue(QStringLiteral("Sunday services"), QStringLiteral("#182B3B"),
                      QStringLiteral("#FFFFFFFF"), 54, true),
        templateValue(QStringLiteral("Worship sessions"), QStringLiteral("#172B2A"),
                      QStringLiteral("#FFF7E8"), 58, true),
        templateValue(QStringLiteral("Conferences"), QStringLiteral("#24213C"),
                      QStringLiteral("#FFFFFFFF"), 48, true),
        templateValue(QStringLiteral("Special programmes"), QStringLiteral("#35241F"),
                      QStringLiteral("#FFFFFFFF"), 52, true),
        templateValue(QStringLiteral("Sermons"), QStringLiteral("#182331"),
                      QStringLiteral("#FFFFFFFF"), 48, false),
        templateValue(QStringLiteral("Prayer sessions"), QStringLiteral("#172238"),
                      QStringLiteral("#F3F4FF"), 54, true),
        templateValue(QStringLiteral("Announcements"), QStringLiteral("#1D2935"),
                      QStringLiteral("#FFFFFFFF"), 48, false),
        templateValue(QStringLiteral("Offering and giving information"),
                      QStringLiteral("#18332B"), QStringLiteral("#FFFFFFFF"), 46, false)
    };
}

QString WorshipPresentationModule::activeEventTemplate() const {
    return m_activeEventTemplate;
}

QString WorshipPresentationModule::selectedSongId() const {
    return m_selectedSongId;
}

QString WorshipPresentationModule::selectedSongTitle() const {
    return m_selectedSongTitle;
}

QString WorshipPresentationModule::lyricSlideText() const {
    if (m_lyricSlideIndex < 0 || m_lyricSlideIndex >= m_selectedSlides.size()) {
        return {};
    }
    return m_selectedSlides.at(m_lyricSlideIndex).toMap()
        .value(QStringLiteral("text")).toString();
}

QString WorshipPresentationModule::lyricSlideLabel() const {
    if (m_lyricSlideIndex < 0 || m_lyricSlideIndex >= m_selectedSlides.size()) {
        return {};
    }
    return m_selectedSlides.at(m_lyricSlideIndex).toMap()
        .value(QStringLiteral("label")).toString();
}

int WorshipPresentationModule::lyricSlideIndex() const {
    return m_lyricSlideIndex;
}

int WorshipPresentationModule::lyricSlideCount() const {
    return m_selectedSlides.size();
}

bool WorshipPresentationModule::tickerPaused() const {
    return m_activeTicker.value(QStringLiteral("paused")).toBool();
}

QVariantMap WorshipPresentationModule::lastTickerDraft() const {
    return m_lastTickerDraft;
}

QVariantList WorshipPresentationModule::tickerPresets() const {
    QVariantList result = queryRows(
        "SELECT id,name,options_json FROM worship_ticker_presets "
        "ORDER BY name COLLATE NOCASE;");
    for (QVariant& value : result) {
        QVariantMap row = value.toMap();
        row.insert(QStringLiteral("options"),
                   mapFromJson(row.take(QStringLiteral("options_json")).toString()));
        value = row;
    }
    return result;
}

bool WorshipPresentationModule::timerRunning() const {
    return m_timerActive;
}

bool WorshipPresentationModule::timerPaused() const {
    return m_timerIsPaused;
}

QString WorshipPresentationModule::timerDisplay() const {
    return m_timerOverlay.value(QStringLiteral("text")).toString();
}

QString WorshipPresentationModule::statusMessage() const {
    return m_statusMessage;
}

bool WorshipPresentationModule::initialize(QString* errorMessage) {
    if (m_initialized) {
        return true;
    }
    if (m_databasePath.isEmpty() || !m_composition || !m_graphics) {
        const QString message = QStringLiteral(
            "Worship presentation requires a database, composition, and graphics engine.");
        if (errorMessage) {
            *errorMessage = message;
        }
        setError(message);
        return false;
    }
    const QByteArray path = QFile::encodeName(m_databasePath);
    if (sqlite3_open_v2(path.constData(), &m_database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not open worship database: %1")
                                    .arg(m_database ? sqlite3_errmsg(m_database)
                                                    : "SQLite is unavailable.");
        if (errorMessage) {
            *errorMessage = message;
        }
        if (m_database) {
            sqlite3_close(m_database);
            m_database = nullptr;
        }
        setError(message);
        return false;
    }
    sqlite3_busy_timeout(m_database, 10000);
    const char* schema =
        "PRAGMA foreign_keys=ON;"
        "CREATE TABLE IF NOT EXISTS worship_announcements("
        "id TEXT PRIMARY KEY,title TEXT NOT NULL,body TEXT NOT NULL,"
        "style_json TEXT NOT NULL DEFAULT '{}',scheduled_at TEXT,"
        "schedule_fired INTEGER NOT NULL DEFAULT 0);"
        "CREATE TABLE IF NOT EXISTS worship_announcement_templates("
        "name TEXT PRIMARY KEY,title TEXT NOT NULL,body TEXT NOT NULL,"
        "style_json TEXT NOT NULL);"
        "CREATE TABLE IF NOT EXISTS worship_songs("
        "id TEXT PRIMARY KEY,title TEXT NOT NULL,slides_json TEXT NOT NULL,"
        "style_json TEXT NOT NULL DEFAULT '{}');"
        "CREATE TABLE IF NOT EXISTS worship_playlists("
        "id TEXT PRIMARY KEY,name TEXT NOT NULL,kind TEXT NOT NULL,"
        "items_json TEXT NOT NULL DEFAULT '[]',UNIQUE(name,kind));"
        "CREATE TABLE IF NOT EXISTS worship_ticker_draft("
        "draft_id INTEGER PRIMARY KEY CHECK(draft_id=1),"
        "options_json TEXT NOT NULL);"
        "CREATE TABLE IF NOT EXISTS worship_ticker_presets("
        "id TEXT PRIMARY KEY,name TEXT NOT NULL COLLATE NOCASE UNIQUE,"
        "options_json TEXT NOT NULL);"
        "CREATE TABLE IF NOT EXISTS worship_library_meta("
        "key TEXT PRIMARY KEY,value TEXT NOT NULL);";
    QString sqlError;
    if (!execute(schema, &sqlError)) {
        if (errorMessage) {
            *errorMessage = sqlError;
        }
        sqlite3_close(m_database);
        m_database = nullptr;
        setError(sqlError);
        return false;
    }
    if (!seedDefaultSongs(&sqlError)) {
        if (errorMessage) {
            *errorMessage = sqlError;
        }
        sqlite3_close(m_database);
        m_database = nullptr;
        setError(sqlError);
        return false;
    }
    sqlite3_stmt* draftStatement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT options_json FROM worship_ticker_draft WHERE draft_id=1;",
            -1, &draftStatement, nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not load the saved ticker: %1")
                                    .arg(sqlite3_errmsg(m_database));
        if (errorMessage) {
            *errorMessage = message;
        }
        sqlite3_close(m_database);
        m_database = nullptr;
        setError(message);
        return false;
    }
    m_lastTickerDraft.clear();
    if (sqlite3_step(draftStatement) == SQLITE_ROW) {
        m_lastTickerDraft = mapFromJson(columnText(draftStatement, 0));
    }
    sqlite3_finalize(draftStatement);
    m_initialized = true;
    m_scheduleTimer.start();
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Worship presentation library ready."));
    return true;
}

void WorshipPresentationModule::shutdown() noexcept {
    m_scheduleTimer.stop();
    m_scheduledDisplayTimer.stop();
    m_playlistTimer.stop();
    m_clockTimer.stop();
    m_tickerEntryTimer.stop();
    m_tickerExitTimer.stop();
    if (m_database) {
        sqlite3_close(m_database);
        m_database = nullptr;
    }
    m_initialized = false;
}

bool WorshipPresentationModule::seedDefaultSongs(QString* errorMessage) {
    initializeDefaultSongResource();
    if (!execute("BEGIN IMMEDIATE;", errorMessage)) {
        return false;
    }

    const auto fail = [this, errorMessage](const QString& message) {
        execute("ROLLBACK;", nullptr);
        if (errorMessage) {
            *errorMessage = message;
        }
        setError(message);
        return false;
    };

    sqlite3_stmt* markerStatement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT value FROM worship_library_meta "
            "WHERE key='default_song_library_v2';",
            -1, &markerStatement, nullptr) != SQLITE_OK) {
        return fail(QStringLiteral("Could not check the default song library state: %1")
                        .arg(sqlite3_errmsg(m_database)));
    }
    const bool alreadySeeded = sqlite3_step(markerStatement) == SQLITE_ROW;
    sqlite3_finalize(markerStatement);
    if (alreadySeeded) {
        return execute("COMMIT;", errorMessage);
    }

    QFile libraryFile(QStringLiteral(":/smstudio/default_songs.json"));
    if (!libraryFile.open(QIODevice::ReadOnly)) {
        return fail(QStringLiteral("Could not open the bundled default song library."));
    }
    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(
        libraryFile.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
        return fail(QStringLiteral("The bundled default song library is invalid: %1")
                        .arg(parseError.errorString()));
    }
    const QJsonArray songs = document.object()
                                 .value(QStringLiteral("songs")).toArray();
    if (songs.isEmpty()) {
        return fail(QStringLiteral("The bundled default song library contains no songs."));
    }

    if (!execute("DELETE FROM worship_songs "
                 "WHERE id LIKE 'default-song-%' OR id LIKE 'source-song-%';",
                 errorMessage)) {
        const QString message = errorMessage ? *errorMessage
                                             : QStringLiteral("Could not replace the bundled song library.");
        return fail(message);
    }

    sqlite3_stmt* insertStatement = nullptr;
    const char* insertSql =
        "INSERT OR IGNORE INTO worship_songs(id,title,slides_json,style_json) "
        "VALUES(?1,?2,?3,?4);";
    if (sqlite3_prepare_v2(m_database, insertSql, -1,
                           &insertStatement, nullptr) != SQLITE_OK) {
        return fail(QStringLiteral("Could not prepare default song import: %1")
                        .arg(sqlite3_errmsg(m_database)));
    }
    for (const QJsonValue& value : songs) {
        const QJsonObject song = value.toObject();
        const QString id = song.value(QStringLiteral("id")).toString();
        const QString title = song.value(QStringLiteral("title")).toString().trimmed();
        const QJsonArray slides = song.value(QStringLiteral("slides")).toArray();
        if (id.isEmpty() || title.isEmpty() || slides.isEmpty()) {
            sqlite3_finalize(insertStatement);
            return fail(QStringLiteral("The bundled song library contains an incomplete song."));
        }
        for (const QJsonValue& slideValue : slides) {
            const QString text = slideValue.toObject()
                                     .value(QStringLiteral("text")).toString().trimmed();
            if (text.isEmpty() || text.size() > 2048) {
                sqlite3_finalize(insertStatement);
                return fail(QStringLiteral(
                    "A bundled song slide is empty or exceeds the 2,048 character limit."));
            }
        }

        sqlite3_reset(insertStatement);
        sqlite3_clear_bindings(insertStatement);
        bindText(insertStatement, 1, id);
        bindText(insertStatement, 2, title);
        bindText(insertStatement, 3,
                 jsonForList(slides.toVariantList()));
        bindText(insertStatement, 4,
                 jsonForMap(song.value(QStringLiteral("style")).toObject()
                                .toVariantMap()));
        if (sqlite3_step(insertStatement) != SQLITE_DONE) {
            const QString message = QStringLiteral("Could not import default song '%1': %2")
                                        .arg(title, sqlite3_errmsg(m_database));
            sqlite3_finalize(insertStatement);
            return fail(message);
        }
    }
    sqlite3_finalize(insertStatement);

    if (!execute("INSERT INTO worship_library_meta(key,value) "
                 "VALUES('default_song_library_v2','1');",
                 errorMessage)) {
        const QString message = errorMessage ? *errorMessage
                                             : QStringLiteral("Could not save default song library state.");
        return fail(message);
    }
    return execute("COMMIT;", errorMessage);
}

QString WorshipPresentationModule::saveAnnouncement(
    const QString& id, const QString& title, const QString& body,
    const QVariantMap& style) {
    const QString cleanTitle = title.trimmed();
    const QString cleanBody = body.trimmed();
    if (!m_database || cleanTitle.isEmpty() || cleanTitle.size() > 200
        || cleanBody.isEmpty() || cleanBody.size() > 12000) {
        setError(QStringLiteral("Enter an announcement title and text (up to 12,000 characters)."));
        return {};
    }
    const QString itemId = id.trimmed().isEmpty()
        ? QUuid::createUuid().toString(QUuid::WithoutBraces) : id.trimmed();
    const QVariantMap savedStyle = style.isEmpty() ? activeTemplateStyle() : style;
    sqlite3_stmt* statement = nullptr;
    const char* sql =
        "INSERT INTO worship_announcements(id,title,body,style_json) "
        "VALUES(?1,?2,?3,?4) ON CONFLICT(id) DO UPDATE SET "
        "title=excluded.title,body=excluded.body,style_json=excluded.style_json;";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save announcement: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return {};
    }
    bindText(statement, 1, itemId);
    bindText(statement, 2, cleanTitle);
    bindText(statement, 3, cleanBody);
    bindText(statement, 4, jsonForMap(savedStyle));
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not save announcement: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return {};
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Announcement saved."));
    return itemId;
}

bool WorshipPresentationModule::removeAnnouncement(const QString& id) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database
        || sqlite3_prepare_v2(m_database,
            "DELETE FROM worship_announcements WHERE id=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not remove announcement."));
        return false;
    }
    bindText(statement, 1, id);
    const bool success = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) > 0;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("The selected announcement no longer exists."));
        return false;
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Announcement removed."));
    return true;
}

bool WorshipPresentationModule::setAnnouncementSchedule(
    const QString& id, const QString& isoDateTime) {
    QVariantMap announcement = announcementById(id);
    if (announcement.isEmpty()) {
        setError(QStringLiteral("Select a saved announcement before scheduling it."));
        return false;
    }
    QString scheduleValue;
    if (!isoDateTime.trimmed().isEmpty()) {
        QDateTime schedule = QDateTime::fromString(isoDateTime.trimmed(),
                                                   Qt::ISODateWithMs);
        if (!schedule.isValid()) {
            schedule = QDateTime::fromString(isoDateTime.trimmed(), Qt::ISODate);
        }
        if (!schedule.isValid()) {
            setError(QStringLiteral("Enter a valid ISO date and time."));
            return false;
        }
        scheduleValue = schedule.toUTC().toString(Qt::ISODateWithMs);
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "UPDATE worship_announcements SET scheduled_at=?1,schedule_fired=0 "
            "WHERE id=?2;", -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not schedule announcement: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    if (scheduleValue.isEmpty()) {
        sqlite3_bind_null(statement, 1);
    } else {
        bindText(statement, 1, scheduleValue);
    }
    bindText(statement, 2, id);
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not schedule announcement: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    emit libraryChanged();
    setStatusMessage(scheduleValue.isEmpty()
        ? QStringLiteral("Announcement schedule cleared.")
        : QStringLiteral("Announcement scheduled."));
    checkScheduledAnnouncements();
    return true;
}

bool WorshipPresentationModule::showAnnouncement(const QString& id) {
    const QVariantMap announcement = announcementById(id);
    if (announcement.isEmpty()) {
        setError(QStringLiteral("The selected announcement could not be found."));
        return false;
    }
    m_activeAnnouncementId = id;
    m_songOnProgram = false;
    showCard(QStringLiteral("announcement"),
             announcement.value(QStringLiteral("title")).toString(),
             announcement.value(QStringLiteral("body")).toString(),
             announcement.value(QStringLiteral("style")).toMap());
    setStatusMessage(QStringLiteral("Announcement is on Program."));
    return true;
}

QString WorshipPresentationModule::saveSong(
    const QString& id, const QString& title, const QString& lyrics,
    const QVariantMap& style) {
    const QString cleanTitle = title.trimmed();
    const QVariantList slides = parseSlides(lyrics);
    if (!m_database || cleanTitle.isEmpty() || cleanTitle.size() > 200
        || slides.isEmpty()) {
        setError(QStringLiteral(
            "Enter a song title and lyric slides separated by blank lines."));
        return {};
    }
    const QString itemId = id.trimmed().isEmpty()
        ? QUuid::createUuid().toString(QUuid::WithoutBraces) : id.trimmed();
    sqlite3_stmt* statement = nullptr;
    const char* sql =
        "INSERT INTO worship_songs(id,title,slides_json,style_json) "
        "VALUES(?1,?2,?3,?4) ON CONFLICT(id) DO UPDATE SET "
        "title=excluded.title,slides_json=excluded.slides_json,"
        "style_json=excluded.style_json;";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save song: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return {};
    }
    bindText(statement, 1, itemId);
    bindText(statement, 2, cleanTitle);
    bindText(statement, 3, jsonForList(slides));
    bindText(statement, 4, jsonForMap(style.isEmpty() ? activeTemplateStyle() : style));
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not save song: %1").arg(sqlite3_errmsg(m_database)));
        return {};
    }
    emit libraryChanged();
    selectSong(itemId);
    setStatusMessage(QStringLiteral("Song saved."));
    return itemId;
}

bool WorshipPresentationModule::saveSongStyle(const QString& id,
                                               const QVariantMap& style) {
    bool fontSizeOk = false;
    const int fontSize = style.value(QStringLiteral("fontSize")).toInt(&fontSizeOk);
    const QString itemId = id.trimmed();
    if (!m_database || itemId.isEmpty() || !fontSizeOk
        || fontSize < 20 || fontSize > 100) {
        setError(QStringLiteral("Choose a song and a font size from 20 to 100."));
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "UPDATE worship_songs SET style_json=?1 WHERE id=?2;",
            -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save song settings: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    bindText(statement, 1, jsonForMap(style));
    bindText(statement, 2, itemId);
    const int result = sqlite3_step(statement);
    const int changedRows = result == SQLITE_DONE
        ? sqlite3_changes(m_database) : 0;
    const QString databaseError = QString::fromUtf8(sqlite3_errmsg(m_database));
    sqlite3_finalize(statement);
    if (result != SQLITE_DONE) {
        setError(QStringLiteral("Could not save song settings: %1")
                     .arg(databaseError));
        return false;
    }
    if (changedRows == 0) {
        setError(QStringLiteral("The selected song could not be updated."));
        return false;
    }

    emit libraryChanged();
    if (m_selectedSongId == itemId && m_songOnProgram) {
        displayCurrentSongSlide();
    }
    setStatusMessage(QStringLiteral("Song settings saved."));
    return true;
}

bool WorshipPresentationModule::removeSong(const QString& id) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database
        || sqlite3_prepare_v2(m_database,
            "DELETE FROM worship_songs WHERE id=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not remove song."));
        return false;
    }
    bindText(statement, 1, id);
    const bool success = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) > 0;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("The selected song no longer exists."));
        return false;
    }
    if (m_selectedSongId == id) {
        m_selectedSongId.clear();
        m_selectedSongTitle.clear();
        m_selectedSlides.clear();
        m_lyricSlideIndex = 0;
        emit lyricsChanged();
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Song removed."));
    return true;
}

QString WorshipPresentationModule::importLyrics(const QString& fileUrl) {
    const QUrl url(fileUrl);
    const QString path = url.isLocalFile() ? url.toLocalFile() : fileUrl;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        setError(QStringLiteral("Could not read lyric file: %1").arg(file.errorString()));
        return {};
    }
    if (file.size() > 1024 * 1024) {
        setError(QStringLiteral("Lyric files must be no larger than 1 MB."));
        return {};
    }
    const QByteArray contents = file.readAll();
    if (file.error() != QFileDevice::NoError) {
        setError(QStringLiteral("Could not read lyric file: %1").arg(file.errorString()));
        return {};
    }
    setStatusMessage(QStringLiteral("Lyrics imported. Separate slides with blank lines."));
    return QString::fromUtf8(contents);
}

bool WorshipPresentationModule::exportSong(const QString& id,
                                           const QString& fileUrl) {
    const QVariantMap song = songById(id);
    if (song.isEmpty()) {
        setError(QStringLiteral("Select a saved song before exporting."));
        return false;
    }
    const QUrl url(fileUrl);
    const QString path = url.isLocalFile() ? url.toLocalFile() : fileUrl;
    if (path.isEmpty()) {
        setError(QStringLiteral("Choose a destination for the song export."));
        return false;
    }
    QStringList sections;
    const QVariantList slides = song.value(QStringLiteral("slides")).toList();
    for (const QVariant& value : slides) {
        const QVariantMap slide = value.toMap();
        const QString label = slide.value(QStringLiteral("label")).toString();
        const QString text = slide.value(QStringLiteral("text")).toString().trimmed();
        if (text.isEmpty()) {
            continue;
        }
        const bool hasCustomLabel = !label.isEmpty()
            && !QRegularExpression(QStringLiteral("^Slide\\s+\\d+$"),
                                   QRegularExpression::CaseInsensitiveOption)
                    .match(label).hasMatch();
        sections.append(hasCustomLabel ? label + QLatin1Char('\n') + text : text);
    }
    if (sections.isEmpty()) {
        setError(QStringLiteral("The selected song has no lyrics to export."));
        return false;
    }

    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text)) {
        setError(QStringLiteral("Could not export lyrics: %1").arg(file.errorString()));
        return false;
    }
    const QByteArray contents = sections.join(QStringLiteral("\n\n")).toUtf8();
    if (file.write(contents) != contents.size() || !file.commit()) {
        setError(QStringLiteral("Could not export lyrics: %1").arg(file.errorString()));
        return false;
    }
    setStatusMessage(QStringLiteral("Song lyrics exported."));
    return true;
}

bool WorshipPresentationModule::selectSong(const QString& id) {
    const QVariantMap song = songById(id);
    if (song.isEmpty()) {
        setError(QStringLiteral("The selected song could not be found."));
        return false;
    }
    m_selectedSongId = id;
    m_selectedSongTitle = song.value(QStringLiteral("title")).toString();
    m_selectedSlides = song.value(QStringLiteral("slides")).toList();
    m_lyricSlideIndex = 0;
    m_songOnProgram = false;
    emit lyricsChanged();
    setStatusMessage(QStringLiteral("Song ready: %1").arg(m_selectedSongTitle));
    return true;
}

bool WorshipPresentationModule::takeSong() {
    if (m_selectedSongId.isEmpty() || m_selectedSlides.isEmpty()) {
        setError(QStringLiteral("Select a saved song before sending lyrics to Program."));
        return false;
    }
    m_songOnProgram = true;
    displayCurrentSongSlide();
    setStatusMessage(QStringLiteral("Lyrics are on Program."));
    return true;
}

bool WorshipPresentationModule::moveLyricSlide(int direction) {
    if (direction != -1 && direction != 1) {
        setError(QStringLiteral("Lyric slide direction must be -1 or 1."));
        return false;
    }
    const int nextIndex = m_lyricSlideIndex + direction;
    if (nextIndex < 0 || nextIndex >= m_selectedSlides.size()) {
        setStatusMessage(QStringLiteral("No more lyric slides in this song."));
        return false;
    }
    m_lyricSlideIndex = nextIndex;
    emit lyricsChanged();
    if (m_songOnProgram) {
        displayCurrentSongSlide();
    }
    return true;
}

bool WorshipPresentationModule::createPlaylist(const QString& name,
                                                const QString& kind) {
    const QString cleanName = name.trimmed();
    if (!m_database || cleanName.isEmpty() || cleanName.size() > 100
        || (kind != QStringLiteral("announcements")
            && kind != QStringLiteral("songs"))) {
        setError(QStringLiteral("Enter a playlist name and choose announcements or songs."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "INSERT INTO worship_playlists(id,name,kind,items_json) "
            "VALUES(?1,?2,?3,'[]');", -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not create playlist: %1").arg(sqlite3_errmsg(m_database)));
        return false;
    }
    bindText(statement, 1, QUuid::createUuid().toString(QUuid::WithoutBraces));
    bindText(statement, 2, cleanName);
    bindText(statement, 3, kind);
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Playlist name already exists for this type."));
        return false;
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Playlist created."));
    return true;
}

bool WorshipPresentationModule::removePlaylist(const QString& id) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database
        || sqlite3_prepare_v2(m_database,
            "DELETE FROM worship_playlists WHERE id=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not remove playlist."));
        return false;
    }
    bindText(statement, 1, id);
    const bool success = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) > 0;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("The selected playlist no longer exists."));
        return false;
    }
    if (id == m_activePlaylistId) {
        stopPlaylist();
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Playlist removed."));
    return true;
}

bool WorshipPresentationModule::addToPlaylist(const QString& playlistId,
                                               const QString& itemId) {
    const QVariantMap playlist = playlistById(playlistId);
    if (playlist.isEmpty()) {
        setError(QStringLiteral("Select a saved playlist."));
        return false;
    }
    const QString kind = playlist.value(QStringLiteral("kind")).toString();
    const QVariantMap item = kind == QStringLiteral("songs")
        ? songById(itemId) : announcementById(itemId);
    if (item.isEmpty()) {
        setError(QStringLiteral("The selected item does not match this playlist."));
        return false;
    }
    QVariantList items = playlist.value(QStringLiteral("items")).toList();
    if (std::any_of(items.cbegin(), items.cend(), [&itemId](const QVariant& value) {
            return value.toString() == itemId;
        })) {
        setError(QStringLiteral("This item is already in the playlist."));
        return false;
    }
    items.append(itemId);
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "UPDATE worship_playlists SET items_json=?1 WHERE id=?2;",
            -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not update playlist: %1").arg(sqlite3_errmsg(m_database)));
        return false;
    }
    bindText(statement, 1, jsonForList(items));
    bindText(statement, 2, playlistId);
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not update playlist: %1").arg(sqlite3_errmsg(m_database)));
        return false;
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Item added to playlist."));
    return true;
}

QVariantList WorshipPresentationModule::playlistItems(const QString& playlistId) const {
    const QVariantMap playlist = playlistById(playlistId);
    QVariantList result;
    const QString kind = playlist.value(QStringLiteral("kind")).toString();
    for (const QVariant& value : playlist.value(QStringLiteral("items")).toList()) {
        const QString id = value.toString();
        QVariantMap item = kind == QStringLiteral("songs")
            ? songById(id) : announcementById(id);
        if (!item.isEmpty()) {
            result.append(item);
        }
    }
    return result;
}

bool WorshipPresentationModule::playPlaylist(const QString& playlistId,
                                              int itemDurationSeconds) {
    const QVariantMap playlist = playlistById(playlistId);
    const QVariantList items = playlist.value(QStringLiteral("items")).toList();
    if (playlist.isEmpty() || items.isEmpty()) {
        setError(QStringLiteral("Select a non-empty playlist before playing."));
        return false;
    }
    if (itemDurationSeconds < 3 || itemDurationSeconds > 600) {
        setError(QStringLiteral("Playlist item duration must be between 3 and 600 seconds."));
        return false;
    }
    m_playlistTimer.stop();
    m_activePlaylistId = playlistId;
    m_activePlaylistKind = playlist.value(QStringLiteral("kind")).toString();
    m_activePlaylistItems.clear();
    for (const QVariant& item : items) {
        m_activePlaylistItems.append(item.toString());
    }
    m_playlistItemIndex = -1;
    m_playlistDurationMs = itemDurationSeconds * 1000;
    advancePlaylist();
    return !m_activePlaylistId.isEmpty();
}

void WorshipPresentationModule::stopPlaylist() {
    m_playlistTimer.stop();
    m_activePlaylistId.clear();
    m_activePlaylistKind.clear();
    m_activePlaylistItems.clear();
    m_playlistItemIndex = -1;
    setStatusMessage(QStringLiteral("Playlist stopped."));
    displayNextScheduledAnnouncement();
}

bool WorshipPresentationModule::saveAnnouncementTemplate(
    const QString& name, const QString& title, const QString& body,
    const QVariantMap& style) {
    const QString cleanName = name.trimmed();
    if (!m_database || cleanName.isEmpty() || cleanName.size() > 100
        || title.trimmed().isEmpty() || body.trimmed().isEmpty()) {
        setError(QStringLiteral("Enter a template name, title, and announcement text."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    const char* sql =
        "INSERT INTO worship_announcement_templates(name,title,body,style_json) "
        "VALUES(?1,?2,?3,?4) ON CONFLICT(name) DO UPDATE SET "
        "title=excluded.title,body=excluded.body,style_json=excluded.style_json;";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save announcement template."));
        return false;
    }
    bindText(statement, 1, cleanName);
    bindText(statement, 2, title.trimmed());
    bindText(statement, 3, body.trimmed());
    bindText(statement, 4, jsonForMap(style));
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not save announcement template."));
        return false;
    }
    emit libraryChanged();
    setStatusMessage(QStringLiteral("Announcement template saved."));
    return true;
}

QVariantMap WorshipPresentationModule::announcementTemplate(
    const QString& name) const {
    if (!m_database) {
        return {};
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT name,title,body,style_json "
            "FROM worship_announcement_templates WHERE name=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        return {};
    }
    bindText(statement, 1, name);
    QVariantMap result;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        result = {
            {QStringLiteral("name"), columnText(statement, 0)},
            {QStringLiteral("title"), columnText(statement, 1)},
            {QStringLiteral("body"), columnText(statement, 2)},
            {QStringLiteral("style"), mapFromJson(columnText(statement, 3))}
        };
    }
    sqlite3_finalize(statement);
    return result;
}

bool WorshipPresentationModule::applyEventTemplate(const QString& name) {
    const QVariantMap style = templateByName(name);
    if (style.isEmpty()) {
        setError(QStringLiteral("Select an available event template."));
        return false;
    }
    m_activeEventTemplate = name;
    emit activeEventTemplateChanged();
    setStatusMessage(QStringLiteral("Event template selected: %1").arg(name));
    return true;
}

QVariantMap WorshipPresentationModule::activeTemplateStyle() const {
    return templateByName(m_activeEventTemplate);
}

bool WorshipPresentationModule::startTicker(const QVariantMap& options) {
    const QString text = options.value(QStringLiteral("text")).toString().trimmed();
    const QString direction = options.value(QStringLiteral("direction"),
                                              QStringLiteral("Left")).toString();
    const int speed = options.value(QStringLiteral("speed"), 100).toInt();
    const int fontSize = options.value(QStringLiteral("fontSize"), 50).toInt();
    const QString foreground = options.value(QStringLiteral("textColor"),
                                               QStringLiteral("#FFFFFFFF")).toString();
    const bool emergency = options.value(QStringLiteral("emergency")).toBool();
    const bool transparent = !emergency
        && options.value(QStringLiteral("transparent")).toBool();
    const QString background = emergency
        ? QStringLiteral("#FFD9363E")
        : options.value(QStringLiteral("backgroundColor"),
                        QStringLiteral("#B3000000")).toString();
    const QString entrance = options.value(QStringLiteral("entranceAnimation"),
                                             QStringLiteral("Fade")).toString();
    const QString exit = options.value(QStringLiteral("exitAnimation"),
                                         QStringLiteral("Fade")).toString();
    if (text.isEmpty() || text.size() > 500
        || (direction != QStringLiteral("Left") && direction != QStringLiteral("Right"))
        || speed < 20 || speed > 1200 || fontSize < 14 || fontSize > 96
        || !QColor(foreground).isValid()
        || (!transparent
            && !QColor(background).isValid())
        || (entrance != QStringLiteral("None") && entrance != QStringLiteral("Fade")
            && entrance != QStringLiteral("Slide"))
        || (exit != QStringLiteral("None") && exit != QStringLiteral("Fade")
            && exit != QStringLiteral("Slide"))) {
        setError(QStringLiteral("Check ticker text, direction, speed, colours, and animations."));
        return false;
    }
    const double tickerX = qBound(0.0, options.value(
        QStringLiteral("x"), 0.0).toDouble(), 0.9);
    const double tickerWidth = qBound(0.1, options.value(
        QStringLiteral("width"), 1.0).toDouble(), 1.0 - tickerX);
    const QVariantMap typography = AlertTickerTypography::normalize(options);
    m_activeTicker = {
        {QStringLiteral("visible"), true},
        {QStringLiteral("entering"), entrance != QStringLiteral("None")},
        {QStringLiteral("exiting"), false},
        {QStringLiteral("paused"), false},
        {QStringLiteral("text"), text},
        {QStringLiteral("direction"), direction},
        {QStringLiteral("speed"), speed},
        {QStringLiteral("fontFamily"), options.value(
             QStringLiteral("fontFamily"), QStringLiteral("Arial")).toString()},
        {QStringLiteral("fontSize"), fontSize},
        {QStringLiteral("fontWeight"), typography.value(
             QStringLiteral("fontWeight"))},
        {QStringLiteral("textColor"), foreground},
        {QStringLiteral("textOpacity"), typography.value(
             QStringLiteral("textOpacity"))},
        {QStringLiteral("textAlignment"), typography.value(
             QStringLiteral("textAlignment"))},
        {QStringLiteral("textTransform"), typography.value(
             QStringLiteral("textTransform"))},
        {QStringLiteral("textDecoration"), typography.value(
             QStringLiteral("textDecoration"))},
        {QStringLiteral("lineHeight"), typography.value(
             QStringLiteral("lineHeight"))},
        {QStringLiteral("letterSpacing"), typography.value(
             QStringLiteral("letterSpacing"))},
        {QStringLiteral("verticalAlignment"), typography.value(
             QStringLiteral("verticalAlignment"))},
        {QStringLiteral("textWrapping"), typography.value(
             QStringLiteral("textWrapping"))},
        {QStringLiteral("textOverflow"), typography.value(
             QStringLiteral("textOverflow"))},
        {QStringLiteral("textDirection"), typography.value(
             QStringLiteral("textDirection"))},
        {QStringLiteral("backgroundColor"), background},
        {QStringLiteral("transparent"), transparent},
        {QStringLiteral("y"), qBound(0.0, options.value(
             QStringLiteral("y"), 0.88).toDouble(), 0.915)},
        {QStringLiteral("x"), tickerX},
        {QStringLiteral("width"), tickerWidth},
        {QStringLiteral("entranceAnimation"), entrance},
        {QStringLiteral("exitAnimation"), exit},
        {QStringLiteral("animationDurationMs"), qBound(0, options.value(
             QStringLiteral("animationDurationMs"), 350).toInt(), 5000)},
        {QStringLiteral("emergency"), emergency}
    };
    m_activeTicker = AlertTickerTypography::normalize(m_activeTicker);
    m_tickerEntryTimer.stop();
    m_tickerExitTimer.stop();
    m_composition->setTickerOverlay(m_activeTicker);
    if (entrance != QStringLiteral("None")) {
        m_tickerEntryTimer.start(m_activeTicker.value(
            QStringLiteral("animationDurationMs")).toInt());
    }
    emit tickerChanged();
    setStatusMessage(emergency
        ? QStringLiteral("Emergency alert ticker is on Program.")
        : QStringLiteral("Alert ticker is on Program."));
    return true;
}

bool WorshipPresentationModule::saveTickerDraft(const QVariantMap& options) {
    const QString text = options.value(QStringLiteral("text")).toString().trimmed();
    if (!m_database || text.isEmpty() || text.size() > 500) {
        setError(QStringLiteral("Enter ticker text with no more than 500 characters."));
        return false;
    }
    QVariantMap draft = options;
    draft.insert(QStringLiteral("text"), text);
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "INSERT INTO worship_ticker_draft(draft_id,options_json) VALUES(1,?1) "
            "ON CONFLICT(draft_id) DO UPDATE SET options_json=excluded.options_json;",
            -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save the ticker: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    bindText(statement, 1, jsonForMap(draft));
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("Could not save the ticker: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    m_lastTickerDraft = draft;
    emit tickerDraftChanged();
    return true;
}

QString WorshipPresentationModule::saveTickerPreset(
    const QString& id, const QString& name, const QVariantMap& options) {
    const QString cleanName = name.trimmed();
    const QString text = options.value(QStringLiteral("text")).toString().trimmed();
    if (!m_database || cleanName.isEmpty() || cleanName.size() > 70
        || text.isEmpty() || text.size() > 500) {
        setError(QStringLiteral(
            "Enter an alert name (up to 70 characters) and alert text (up to 500 characters)."));
        return {};
    }

    const QString presetId = id.trimmed().isEmpty()
        ? QUuid::createUuid().toString(QUuid::WithoutBraces) : id.trimmed();
    QVariantMap savedOptions = options;
    savedOptions.insert(QStringLiteral("text"), text);
    sqlite3_stmt* statement = nullptr;
    const char* sql =
        "INSERT INTO worship_ticker_presets(id,name,options_json) "
        "VALUES(?1,?2,?3) ON CONFLICT(id) DO UPDATE SET "
        "name=excluded.name,options_json=excluded.options_json;";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not save alert: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return {};
    }
    bindText(statement, 1, presetId);
    bindText(statement, 2, cleanName);
    bindText(statement, 3, jsonForMap(savedOptions));
    const bool success = sqlite3_step(statement) == SQLITE_DONE;
    const QString databaseError = success
        ? QString() : QString::fromUtf8(sqlite3_errmsg(m_database));
    sqlite3_finalize(statement);
    if (!success) {
        setError(databaseError.contains(QStringLiteral("UNIQUE constraint failed"))
                     ? QStringLiteral("A saved alert with this name already exists.")
                     : QStringLiteral("Could not save alert: %1").arg(databaseError));
        return {};
    }
    emit tickerPresetsChanged();
    setStatusMessage(QStringLiteral("Alert saved for reuse."));
    return presetId;
}

bool WorshipPresentationModule::removeTickerPreset(const QString& id) {
    if (!m_database || id.trimmed().isEmpty()) {
        setError(QStringLiteral("Select a saved alert to delete."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "DELETE FROM worship_ticker_presets WHERE id=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not delete alert: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return false;
    }
    bindText(statement, 1, id.trimmed());
    const bool success = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) > 0;
    sqlite3_finalize(statement);
    if (!success) {
        setError(QStringLiteral("The saved alert could not be found or deleted."));
        return false;
    }
    emit tickerPresetsChanged();
    setStatusMessage(QStringLiteral("Saved alert deleted."));
    return true;
}

void WorshipPresentationModule::pauseTicker(bool paused) {
    if (m_activeTicker.isEmpty()) {
        setStatusMessage(QStringLiteral("No active ticker to pause."));
        return;
    }
    m_activeTicker.insert(QStringLiteral("paused"), paused);
    m_composition->setTickerOverlay(m_activeTicker);
    emit tickerChanged();
    setStatusMessage(paused ? QStringLiteral("Ticker paused.")
                            : QStringLiteral("Ticker resumed."));
}

void WorshipPresentationModule::stopTicker() {
    m_tickerEntryTimer.stop();
    if (!m_activeTicker.isEmpty()
        && m_activeTicker.value(QStringLiteral("exitAnimation")).toString()
            != QStringLiteral("None")) {
        m_activeTicker.insert(QStringLiteral("entering"), false);
        m_activeTicker.insert(QStringLiteral("exiting"), true);
        m_activeTicker.insert(QStringLiteral("paused"), true);
        m_composition->setTickerOverlay(m_activeTicker);
        m_tickerExitTimer.start(m_activeTicker.value(
            QStringLiteral("animationDurationMs")).toInt());
        setStatusMessage(QStringLiteral("Ticker exit transition started."));
        return;
    }
    m_activeTicker.clear();
    m_composition->clearTickerOverlay();
    emit tickerChanged();
    setStatusMessage(QStringLiteral("Ticker stopped."));
}

bool WorshipPresentationModule::startTimer(const QString& mode,
                                             int durationSeconds,
                                             const QVariantMap& style) {
    if (mode != QStringLiteral("countdown")
        && mode != QStringLiteral("count-up")
        && mode != QStringLiteral("stopwatch")) {
        setError(QStringLiteral("Choose countdown, count-up, or stopwatch mode."));
        return false;
    }
    if (mode == QStringLiteral("countdown")
        && (durationSeconds < 1 || durationSeconds > 604800)) {
        setError(QStringLiteral("Countdown duration must be between 1 second and 7 days."));
        return false;
    }
    const QString foreground = style.value(QStringLiteral("textColor"),
                                             QStringLiteral("#FFFFFFFF")).toString();
    const QString background = style.value(QStringLiteral("backgroundColor"),
                                             QStringLiteral("#B3000000")).toString();
    const QString alertAnimation = style.value(QStringLiteral("alertAnimation"),
                                                 QStringLiteral("Blink")).toString();
    if (!QColor(foreground).isValid() || !QColor(background).isValid()
        || (alertAnimation != QStringLiteral("Blink")
            && alertAnimation != QStringLiteral("None"))) {
        setError(QStringLiteral("Choose valid timer text and background colours."));
        return false;
    }
    m_clockTimer.stop();
    m_timerMode = mode;
    m_timerDurationSeconds = qMax(0, durationSeconds);
    m_elapsedBeforeStartMs = 0;
    m_elapsedTimer.start();
    m_timerStyle = style;
    m_timerStyle.insert(QStringLiteral("fontFamily"), style.value(
        QStringLiteral("fontFamily"), QStringLiteral("Arial")).toString());
    m_timerStyle.insert(QStringLiteral("alertAnimation"), alertAnimation);
    m_timerActive = true;
    m_timerIsPaused = false;
    m_lastDisplayedTimerSecond = -1;
    updateTimerDisplay();
    if (m_timerActive) {
        m_clockTimer.start();
    }
    emit timerChanged();
    setStatusMessage(QStringLiteral("Timer started."));
    return true;
}

void WorshipPresentationModule::pauseTimer() {
    if (!m_timerActive) {
        setStatusMessage(QStringLiteral("No running timer to pause."));
        return;
    }
    m_elapsedBeforeStartMs += m_elapsedTimer.elapsed();
    m_elapsedTimer.invalidate();
    m_timerActive = false;
    m_timerIsPaused = true;
    m_clockTimer.stop();
    updateTimerDisplay();
    emit timerChanged();
    setStatusMessage(QStringLiteral("Timer paused."));
}

void WorshipPresentationModule::resumeTimer() {
    if (!m_timerIsPaused) {
        setStatusMessage(QStringLiteral("No paused timer to resume."));
        return;
    }
    m_elapsedTimer.start();
    m_timerActive = true;
    m_timerIsPaused = false;
    m_clockTimer.start();
    updateTimerDisplay();
    emit timerChanged();
    setStatusMessage(QStringLiteral("Timer resumed."));
}

void WorshipPresentationModule::stopTimer() {
    m_clockTimer.stop();
    m_timerActive = false;
    m_timerIsPaused = false;
    m_elapsedBeforeStartMs = 0;
    m_timerMode.clear();
    m_timerOverlay.clear();
    m_composition->clearTimerOverlay();
    emit timerChanged();
    setStatusMessage(QStringLiteral("Timer stopped."));
}

bool WorshipPresentationModule::quickAction(const QString& action) {
    if (action == QStringLiteral("black")) {
        capturePreviousProgram();
        m_composition->setBlackedOut(true);
        setStatusMessage(QStringLiteral("Program output blacked out."));
        return true;
    }
    if (action == QStringLiteral("restore")) {
        if (!m_hasPreviousProgram) {
            setError(QStringLiteral("There is no blacked-out programme to restore."));
            return false;
        }
        restoreProgramState();
        setStatusMessage(QStringLiteral("Previous programme restored."));
        return true;
    }
    if (action == QStringLiteral("camera")) {
        m_composition->clearPresentationCard();
        m_composition->clearTickerOverlay();
        m_composition->clearTimerOverlay();
        m_composition->clearScripture();
        m_songOnProgram = false;
        m_graphics->setCompositionMode(QStringLiteral("Camera only"));
        setStatusMessage(QStringLiteral("Camera is on Program."));
        return true;
    }
    if (action == QStringLiteral("live")) {
        capturePreviousProgram();
        m_composition->clearPresentationCard();
        m_composition->clearTickerOverlay();
        m_composition->clearTimerOverlay();
        m_composition->clearScripture();
        m_composition->setBlackedOut(false);
        m_songOnProgram = false;
        m_graphics->setCompositionMode(QStringLiteral("Camera only"));
        setStatusMessage(QStringLiteral("Live camera is on Program."));
        return true;
    }
    if (action == QStringLiteral("background")) {
        m_composition->clearPresentationCard();
        m_composition->clearScripture();
        m_songOnProgram = false;
        m_graphics->setCompositionMode(QStringLiteral("Full-screen background"));
        setStatusMessage(QStringLiteral("Background is on Program."));
        return true;
    }
    if (action == QStringLiteral("scripture")) {
        if (!m_composition->hasScripture()) {
            setError(QStringLiteral("Prepare and take a scripture passage first."));
            return false;
        }
        m_composition->clearPresentationCard();
        m_songOnProgram = false;
        m_graphics->setCompositionMode(QStringLiteral("Scripture presentation"));
        setStatusMessage(QStringLiteral("Scripture is on Program."));
        return true;
    }
    if (action == QStringLiteral("announcement")) {
        if (m_activeAnnouncementId.isEmpty()) {
            setError(QStringLiteral("Take an announcement before using this quick action."));
            return false;
        }
        return showAnnouncement(m_activeAnnouncementId);
    }
    if (action == QStringLiteral("ticker")) {
        if (m_activeTicker.isEmpty()) {
            setError(QStringLiteral("Create a ticker before showing it."));
            return false;
        }
        m_composition->setTickerOverlay(m_activeTicker);
        m_graphics->setCompositionMode(QStringLiteral("Camera with graphics"));
        setStatusMessage(QStringLiteral("Ticker is on Program."));
        return true;
    }
    if (action == QStringLiteral("countdown")) {
        if (m_timerOverlay.isEmpty()) {
            setError(QStringLiteral("Start a countdown or timer first."));
            return false;
        }
        m_composition->setTimerOverlay(m_timerOverlay);
        m_graphics->setCompositionMode(QStringLiteral("Camera with graphics"));
        setStatusMessage(QStringLiteral("Timer is on Program."));
        return true;
    }
    setError(QStringLiteral("Unknown quick action: %1").arg(action));
    return false;
}

bool WorshipPresentationModule::showEmergencyAnnouncement(
    const QString& title, const QString& body) {
    const QString cleanTitle = title.trimmed();
    const QString cleanBody = body.trimmed();
    if (cleanTitle.isEmpty() || cleanBody.isEmpty()
        || cleanTitle.size() > 100 || cleanBody.size() > 1000) {
        setError(QStringLiteral(
            "Configure an emergency announcement title and message (up to 100 and 1000 characters)."));
        return false;
    }

    capturePreviousProgram();
    m_composition->setBlackedOut(false);
    m_composition->clearTickerOverlay();
    m_composition->clearTimerOverlay();
    m_songOnProgram = false;
    showCard(QStringLiteral("announcement"), cleanTitle, cleanBody, {
        {QStringLiteral("fullScreen"), true},
        {QStringLiteral("backgroundColor"), QStringLiteral("#FFB32632")},
        {QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")},
        {QStringLiteral("fontSize"), 56},
        {QStringLiteral("alignment"), QStringLiteral("Center")}
    });
    setStatusMessage(QStringLiteral("Emergency announcement is on Program."));
    return true;
}

bool WorshipPresentationModule::beginEmergencyOverride() {
    capturePreviousProgram();
    m_composition->setBlackedOut(true);
    setStatusMessage(QStringLiteral("Program is black while the fallback background loads."));
    return true;
}

QVariantList WorshipPresentationModule::queryRows(const char* sql) const {
    QVariantList result;
    if (!m_database) {
        return result;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        return result;
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(rowMap(statement));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantMap WorshipPresentationModule::announcementById(const QString& id) const {
    if (!m_database) {
        return {};
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT id,title,body,style_json,scheduled_at "
            "FROM worship_announcements WHERE id=?1;", -1, &statement, nullptr)
        != SQLITE_OK) {
        return {};
    }
    bindText(statement, 1, id);
    QVariantMap result;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        result = rowMap(statement);
        result.insert(QStringLiteral("style"),
                      mapFromJson(result.take(QStringLiteral("style_json")).toString()));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantMap WorshipPresentationModule::songById(const QString& id) const {
    if (!m_database) {
        return {};
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT id,title,slides_json,style_json FROM worship_songs WHERE id=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        return {};
    }
    bindText(statement, 1, id);
    QVariantMap result;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        result = rowMap(statement);
        result.insert(QStringLiteral("slides"),
                      listFromJson(result.take(QStringLiteral("slides_json")).toString()));
        result.insert(QStringLiteral("style"),
                      mapFromJson(result.take(QStringLiteral("style_json")).toString()));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantMap WorshipPresentationModule::playlistById(const QString& id) const {
    if (!m_database) {
        return {};
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT id,name,kind,items_json FROM worship_playlists WHERE id=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        return {};
    }
    bindText(statement, 1, id);
    QVariantMap result;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        result = rowMap(statement);
        result.insert(QStringLiteral("items"),
                      listFromJson(result.take(QStringLiteral("items_json")).toString()));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantMap WorshipPresentationModule::rowMap(sqlite3_stmt* statement) const {
    QVariantMap result;
    const int columns = sqlite3_column_count(statement);
    for (int i = 0; i < columns; ++i) {
        const QString name = QString::fromUtf8(sqlite3_column_name(statement, i));
        if (sqlite3_column_type(statement, i) == SQLITE_INTEGER) {
            result.insert(name, sqlite3_column_int64(statement, i));
        } else if (sqlite3_column_type(statement, i) == SQLITE_NULL) {
            result.insert(name, QVariant{});
        } else {
            result.insert(name, columnText(statement, i));
        }
    }
    return result;
}

QVariantList WorshipPresentationModule::parseSlides(const QString& lyrics) const {
    const QString cleanLyrics = lyrics.trimmed();
    if (cleanLyrics.isEmpty() || cleanLyrics.size() > 12000) {
        return {};
    }
    const QStringList sections = cleanLyrics.split(
        QRegularExpression(QStringLiteral("\\n\\s*\\n")),
        Qt::SkipEmptyParts);
    if (sections.size() > 200) {
        return {};
    }
    QVariantList slides;
    int number = 1;
    for (const QString& section : sections) {
        QString text = section.trimmed();
        QString label = QStringLiteral("Slide %1").arg(number);
        const int lineBreak = text.indexOf(QLatin1Char('\n'));
        const QString firstLine = (lineBreak < 0 ? text : text.left(lineBreak)).trimmed();
        static const QRegularExpression sectionHeader(
            QStringLiteral("^(verse\\s*\\d*|chorus|bridge|pre-chorus|intro|outro)\\s*:?$"),
            QRegularExpression::CaseInsensitiveOption);
        if (sectionHeader.match(firstLine).hasMatch()) {
            label = firstLine;
            text = lineBreak < 0 ? QString() : text.mid(lineBreak + 1).trimmed();
        }
        if (!text.isEmpty()) {
            slides.append(QVariantMap{
                {QStringLiteral("label"), label},
                {QStringLiteral("text"), text}
            });
            ++number;
        }
    }
    return slides;
}

QVariantMap WorshipPresentationModule::templateByName(const QString& name) const {
    for (const QVariant& value : eventTemplates()) {
        const QVariantMap item = value.toMap();
        if (item.value(QStringLiteral("name")).toString() == name) {
            return item;
        }
    }
    return {};
}

QString WorshipPresentationModule::makeTimerText(qint64 seconds) const {
    seconds = qMax<qint64>(0, seconds);
    const qint64 hours = seconds / 3600;
    const qint64 minutes = (seconds % 3600) / 60;
    const qint64 remainder = seconds % 60;
    return QStringLiteral("%1:%2:%3")
        .arg(hours, 2, 10, QLatin1Char('0'))
        .arg(minutes, 2, 10, QLatin1Char('0'))
        .arg(remainder, 2, 10, QLatin1Char('0'));
}

bool WorshipPresentationModule::execute(const char* sql,
                                          QString* errorMessage) const {
    char* rawError = nullptr;
    if (m_database && sqlite3_exec(m_database, sql, nullptr, nullptr,
                                   &rawError) == SQLITE_OK) {
        sqlite3_free(rawError);
        return true;
    }
    const QString message = rawError
        ? QString::fromUtf8(rawError)
        : (m_database ? QString::fromUtf8(sqlite3_errmsg(m_database))
                      : QStringLiteral("Worship database is unavailable."));
    sqlite3_free(rawError);
    if (errorMessage) {
        *errorMessage = message;
    }
    return false;
}

void WorshipPresentationModule::setStatusMessage(const QString& message) {
    if (m_statusMessage == message) {
        return;
    }
    m_statusMessage = message;
    emit statusMessageChanged();
}

void WorshipPresentationModule::setError(const QString& message) {
    setStatusMessage(message);
    emit errorOccurred(message);
}

void WorshipPresentationModule::displayCurrentSongSlide() {
    if (lyricSlideText().isEmpty()) {
        return;
    }
    m_composition->clearScripture();
    const QVariantMap song = songById(m_selectedSongId);
    const QVariantMap style = song.value(QStringLiteral("style")).toMap();
    QVariantMap card = style.isEmpty() ? activeTemplateStyle() : style;
    card.insert(QStringLiteral("kind"), QStringLiteral("lyrics"));
    card.insert(QStringLiteral("title"), m_selectedSongTitle);
    card.insert(QStringLiteral("section"), lyricSlideLabel());
    card.insert(QStringLiteral("body"), lyricSlideText());
    m_composition->setPresentationCard(card);
    const QString mode = card.value(QStringLiteral("backgroundMode")).toBool()
        ? QStringLiteral("Full-screen background")
        : card.value(QStringLiteral("fullScreen"), false).toBool()
            ? QStringLiteral("Full-screen announcement")
            : QStringLiteral("Camera with graphics");
    m_graphics->setCompositionMode(mode);
}

void WorshipPresentationModule::advancePlaylist() {
    if (m_activePlaylistId.isEmpty()) {
        return;
    }
    if (m_activePlaylistKind == QStringLiteral("songs")
        && m_playlistItemIndex >= 0
        && m_playlistItemIndex < m_activePlaylistItems.size()
        && m_selectedSongId == m_activePlaylistItems.at(m_playlistItemIndex)
        && m_songOnProgram
        && !m_selectedSlides.isEmpty()
        && m_lyricSlideIndex + 1 < m_selectedSlides.size()) {
        moveLyricSlide(1);
        m_playlistTimer.start(m_playlistDurationMs);
        return;
    }
    ++m_playlistItemIndex;
    if (m_playlistItemIndex >= m_activePlaylistItems.size()) {
        finishPlaylist();
        return;
    }
    const QString itemId = m_activePlaylistItems.at(m_playlistItemIndex);
    if (m_activePlaylistKind == QStringLiteral("announcements")) {
        if (!showAnnouncement(itemId)) {
            advancePlaylist();
            return;
        }
    } else if (!selectSong(itemId) || !takeSong()) {
        advancePlaylist();
        return;
    }
    m_playlistTimer.start(m_playlistDurationMs);
}

void WorshipPresentationModule::finishPlaylist() {
    m_playlistTimer.stop();
    m_activePlaylistId.clear();
    m_activePlaylistKind.clear();
    m_activePlaylistItems.clear();
    m_playlistItemIndex = 0;
    setStatusMessage(QStringLiteral("Playlist finished."));
    displayNextScheduledAnnouncement();
}

void WorshipPresentationModule::checkScheduledAnnouncements() {
    if (!m_database) {
        return;
    }
    const QString now = QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs);
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT id FROM worship_announcements WHERE scheduled_at IS NOT NULL "
            "AND schedule_fired=0 AND scheduled_at<=?1 ORDER BY scheduled_at,id;",
            -1, &statement, nullptr) != SQLITE_OK) {
        setError(QStringLiteral("Could not check scheduled announcements: %1")
                     .arg(sqlite3_errmsg(m_database)));
        return;
    }
    bindText(statement, 1, now);
    QStringList due;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        due.append(columnText(statement, 0));
    }
    sqlite3_finalize(statement);
    for (const QString& id : due) {
        sqlite3_stmt* update = nullptr;
        if (sqlite3_prepare_v2(m_database,
                "UPDATE worship_announcements SET schedule_fired=1 WHERE id=?1;",
                -1, &update, nullptr) != SQLITE_OK) {
            setError(QStringLiteral("Could not mark scheduled announcement as sent."));
            return;
        }
        bindText(update, 1, id);
        const bool updated = sqlite3_step(update) == SQLITE_DONE;
        sqlite3_finalize(update);
        if (updated) {
            m_scheduledQueue.append(id);
        }
    }
    displayNextScheduledAnnouncement();
}

void WorshipPresentationModule::displayNextScheduledAnnouncement() {
    if (!m_activePlaylistId.isEmpty() || m_scheduledQueue.isEmpty()
        || m_scheduledDisplayTimer.isActive()) {
        return;
    }
    const QString id = m_scheduledQueue.takeFirst();
    if (showAnnouncement(id)) {
        m_scheduledDisplayTimer.start(12000);
    } else {
        displayNextScheduledAnnouncement();
    }
}

void WorshipPresentationModule::updateTimerDisplay() {
    if (m_timerMode.isEmpty()) {
        return;
    }
    qint64 elapsed = m_elapsedBeforeStartMs;
    if (m_timerActive && m_elapsedTimer.isValid()) {
        elapsed += m_elapsedTimer.elapsed();
    }
    const qint64 elapsedSeconds = elapsed / 1000;
    const qint64 displaySeconds = m_timerMode == QStringLiteral("countdown")
        ? qMax<qint64>(0, m_timerDurationSeconds - elapsedSeconds)
        : elapsedSeconds;
    if (displaySeconds != m_lastDisplayedTimerSecond) {
        m_lastDisplayedTimerSecond = displaySeconds;
        m_timerOverlay = m_timerStyle;
        m_timerOverlay.insert(QStringLiteral("text"), makeTimerText(displaySeconds));
        m_timerOverlay.insert(QStringLiteral("mode"), m_timerMode);
        m_timerOverlay.insert(QStringLiteral("completed"), false);
        m_composition->setTimerOverlay(m_timerOverlay);
        emit timerChanged();
    }
    if (m_timerMode == QStringLiteral("countdown")
        && displaySeconds == 0 && m_timerActive) {
        m_timerActive = false;
        m_timerIsPaused = false;
        m_clockTimer.stop();
        m_timerOverlay.insert(QStringLiteral("completed"), true);
        m_composition->setTimerOverlay(m_timerOverlay);
        setStatusMessage(QStringLiteral("Countdown complete."));
        emit timerChanged();
    }
}

void WorshipPresentationModule::showCard(const QString& kind,
                                          const QString& title,
                                          const QString& body,
                                          const QVariantMap& style) {
    m_composition->clearScripture();
    QVariantMap card = style.isEmpty() ? activeTemplateStyle() : style;
    card.insert(QStringLiteral("kind"), kind);
    card.insert(QStringLiteral("title"), title);
    card.insert(QStringLiteral("body"), body);
    card.insert(QStringLiteral("fullScreen"),
                card.value(QStringLiteral("fullScreen"), false).toBool());
    m_composition->setPresentationCard(card);
    const QString mode = card.value(QStringLiteral("backgroundMode")).toBool()
        ? QStringLiteral("Full-screen background")
        : card.value(QStringLiteral("fullScreen")).toBool()
            ? QStringLiteral("Full-screen announcement")
            : QStringLiteral("Camera with graphics");
    m_graphics->setCompositionMode(mode);
}

void WorshipPresentationModule::capturePreviousProgram() {
    if (m_hasPreviousProgram) {
        return;
    }
    m_previousCard = m_composition->presentationCard();
    m_previousTicker = m_composition->tickerOverlay();
    m_previousTimer = m_composition->timerOverlay();
    m_previousScripture = m_composition->scriptureState();
    m_previousCompositionMode = m_graphics->compositionMode();
    m_hasPreviousProgram = true;
}

void WorshipPresentationModule::restoreProgramState() {
    if (m_previousCard.isEmpty()) {
        m_composition->clearPresentationCard();
    } else {
        m_composition->setPresentationCard(m_previousCard);
    }
    if (m_previousTicker.isEmpty()) {
        m_composition->clearTickerOverlay();
    } else {
        m_composition->setTickerOverlay(m_previousTicker);
    }
    if (m_previousTimer.isEmpty()) {
        m_composition->clearTimerOverlay();
    } else {
        m_composition->setTimerOverlay(m_previousTimer);
    }
    if (m_previousScripture.isEmpty()) {
        m_composition->clearScripture();
    } else {
        m_composition->setScripture(m_previousScripture);
    }
    m_graphics->setCompositionMode(m_previousCompositionMode);
    m_composition->setBlackedOut(false);
    m_previousCard.clear();
    m_previousTicker.clear();
    m_previousTimer.clear();
    m_previousScripture.clear();
    m_previousCompositionMode.clear();
    m_hasPreviousProgram = false;
}
