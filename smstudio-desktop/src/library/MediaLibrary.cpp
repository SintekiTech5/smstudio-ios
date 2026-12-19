#include "MediaLibrary.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QLoggingCategory>
#include <QMetaObject>
#include <QMimeDatabase>
#include <QPainter>
#include <QPointer>
#include <QUrl>
#include <QUuid>

#include <gst/app/gstappsink.h>
#include <gst/video/video.h>

#include <sqlite3.h>

#include <algorithm>

namespace {
Q_LOGGING_CATEGORY(mediaLibraryLog, "smstudio.library.media")

const QStringList MediaCategories{
    QStringLiteral("Backgrounds"),
    QStringLiteral("Motion backgrounds"),
    QStringLiteral("Logos"),
    QStringLiteral("Church graphics"),
    QStringLiteral("Event banners"),
    QStringLiteral("Announcements"),
    QStringLiteral("Videos"),
    QStringLiteral("Audio"),
    QStringLiteral("Imported media"),
    QStringLiteral("User templates")
};

QString sqliteError(sqlite3* database) {
    return QString::fromUtf8(database ? sqlite3_errmsg(database)
                                      : "SQLite is unavailable.");
}

QString mediaTypeForFile(const QString& path) {
    const QMimeType mime = QMimeDatabase().mimeTypeForFile(
        QFileInfo(path).fileName(), QMimeDatabase::MatchExtension);
    if (mime.name().startsWith(QStringLiteral("image/"))) {
        return QStringLiteral("image");
    }
    if (mime.name().startsWith(QStringLiteral("audio/"))) {
        return QStringLiteral("audio");
    }
    return QStringLiteral("video");
}

QImage genericThumbnail(const QString& label) {
    QImage thumbnail(480, 270, QImage::Format_ARGB32_Premultiplied);
    thumbnail.fill(QColor(QStringLiteral("#151c25")));
    QPainter painter(&thumbnail);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setPen(QColor(QStringLiteral("#55d6be")));
    painter.setFont(QFont(QStringLiteral("Arial"), 28, QFont::DemiBold));
    painter.drawText(thumbnail.rect(), Qt::AlignCenter, label);
    return thumbnail;
}

QImage videoThumbnail(const QString& path, qint64* durationMs) {
    GstElement* player = gst_element_factory_make("playbin", nullptr);
    GstElement* videoSink = gst_element_factory_make("appsink", nullptr);
    GstElement* audioSink = gst_element_factory_make("fakesink", nullptr);
    if (!player || !videoSink || !audioSink) {
        if (player) {
            gst_object_unref(player);
        }
        if (videoSink) {
            gst_object_unref(videoSink);
        }
        if (audioSink) {
            gst_object_unref(audioSink);
        }
        return {};
    }

    GstCaps* caps = gst_caps_from_string("video/x-raw,format=BGRA");
    g_object_set(videoSink, "caps", caps, "sync", FALSE, "max-buffers", 1,
                 "drop", TRUE, nullptr);
    gst_caps_unref(caps);

    const QByteArray uri = QUrl::fromLocalFile(path).toEncoded();
    g_object_set(player, "uri", uri.constData(), "video-sink", videoSink,
                 "audio-sink", audioSink, nullptr);
    gst_object_unref(videoSink);
    gst_object_unref(audioSink);

    QImage thumbnail;
    if (gst_element_set_state(player, GST_STATE_PAUSED) != GST_STATE_CHANGE_FAILURE) {
        gst_element_get_state(player, nullptr, nullptr, 4 * GST_SECOND);
        gint64 duration = GST_CLOCK_TIME_NONE;
        if (durationMs && gst_element_query_duration(
                player, GST_FORMAT_TIME, &duration) && duration > 0) {
            *durationMs = duration / GST_MSECOND;
        }

        GstElement* sink = nullptr;
        g_object_get(player, "video-sink", &sink, nullptr);
        if (sink) {
            GstSample* sample = gst_app_sink_try_pull_preroll(
                GST_APP_SINK(sink), 2 * GST_SECOND);
            if (sample) {
                GstCaps* sampleCaps = gst_sample_get_caps(sample);
                GstVideoInfo info;
                gst_video_info_init(&info);
                GstBuffer* buffer = gst_sample_get_buffer(sample);
                GstVideoFrame frame;
                if (sampleCaps && buffer
                    && gst_video_info_from_caps(&info, sampleCaps)
                    && gst_video_frame_map(&frame, &info, buffer, GST_MAP_READ)) {
                    const QImage view(
                        static_cast<const uchar*>(GST_VIDEO_FRAME_PLANE_DATA(&frame, 0)),
                        GST_VIDEO_INFO_WIDTH(&info),
                        GST_VIDEO_INFO_HEIGHT(&info),
                        GST_VIDEO_FRAME_PLANE_STRIDE(&frame, 0),
                        QImage::Format_ARGB32);
                    thumbnail = view.copy().scaled(
                        QSize(480, 270), Qt::KeepAspectRatio,
                        Qt::SmoothTransformation);
                    gst_video_frame_unmap(&frame);
                }
                gst_sample_unref(sample);
            }
            gst_object_unref(sink);
        }
    }

    gst_element_set_state(player, GST_STATE_NULL);
    gst_object_unref(player);
    return thumbnail;
}
}

struct MediaLibrary::ImportedMedia {
    QString id;
    QString displayName;
    QString fileName;
    QString filePath;
    QString category;
    QString mediaType;
    QString mimeType;
    QString thumbnailPath;
    QString error;
    qint64 durationMs = -1;
    int width = 0;
    int height = 0;
};

MediaLibrary::MediaLibrary(QString databasePath, QObject* parent)
    : QAbstractListModel(parent),
      m_databasePath(std::move(databasePath)),
      m_importPool() {
    m_importPool.setMaxThreadCount(2);
}

MediaLibrary::~MediaLibrary() {
    shutdown();
}

QString MediaLibrary::moduleId() const {
    return QStringLiteral("media-library");
}

int MediaLibrary::rowCount(const QModelIndex& parent) const {
    return parent.isValid() ? 0 : m_items.size();
}

QVariant MediaLibrary::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size()) {
        return {};
    }
    const QByteArray name = roleNames().value(role);
    return name.isEmpty()
        ? QVariant{}
        : m_items.at(index.row()).value(QString::fromLatin1(name));
}

QHash<int, QByteArray> MediaLibrary::roleNames() const {
    static const QHash<int, QByteArray> roles{
        {MediaIdRole, "mediaId"},
        {DisplayNameRole, "displayName"},
        {FileNameRole, "fileName"},
        {FilePathRole, "filePath"},
        {FileUrlRole, "fileUrl"},
        {CategoryRole, "category"},
        {FolderRole, "folder"},
        {MediaTypeRole, "mediaType"},
        {MimeTypeRole, "mimeType"},
        {DurationMsRole, "durationMs"},
        {WidthRole, "width"},
        {HeightRole, "height"},
        {ThumbnailPathRole, "thumbnailPath"},
        {ThumbnailUrlRole, "thumbnailUrl"},
        {FavoriteRole, "favorite"},
        {ImportedAtRole, "importedAt"},
        {LastUsedAtRole, "lastUsedAt"}
    };
    return roles;
}

QVariantList MediaLibrary::items() const {
    QVariantList result;
    if (!m_database) {
        return result;
    }

    const char* query =
        "SELECT media_id, display_name, file_name, file_path, category, folder, "
        "media_type, mime_type, duration_ms, width, height, thumbnail_path, "
        "favorite, imported_at, last_used_at FROM media_assets "
        "ORDER BY display_name COLLATE NOCASE;";
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not read the complete media catalog:" << sqliteError(m_database);
        return result;
    }

    int stepResult = SQLITE_OK;
    while ((stepResult = sqlite3_step(statement)) == SQLITE_ROW) {
        result.append(itemFromStatement(statement));
    }
    sqlite3_finalize(statement);
    if (stepResult != SQLITE_DONE) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not read the complete media catalog:" << sqliteError(m_database);
    }
    return result;
}

int MediaLibrary::count() const {
    return m_items.size();
}

bool MediaLibrary::importing() const {
    return m_pendingImports > 0;
}

QString MediaLibrary::statusMessage() const {
    return m_statusMessage;
}

QString MediaLibrary::searchText() const {
    return m_searchText;
}

QString MediaLibrary::categoryFilter() const {
    return m_categoryFilter;
}

QString MediaLibrary::folderFilter() const {
    return m_folderFilter;
}

bool MediaLibrary::favoritesOnly() const {
    return m_favoritesOnly;
}

bool MediaLibrary::recentOnly() const {
    return m_recentOnly;
}

bool MediaLibrary::visualOnly() const {
    return m_visualOnly;
}

QStringList MediaLibrary::categories() const {
    return MediaCategories;
}

QStringList MediaLibrary::folderNames() const {
    QStringList names;
    if (!m_database) {
        return names;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT DISTINCT folder FROM media_assets "
            "WHERE folder<>'' ORDER BY folder COLLATE NOCASE;",
            -1, &statement, nullptr) != SQLITE_OK) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not read media folders:" << sqliteError(m_database);
        return names;
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        names.append(QString::fromUtf8(
            reinterpret_cast<const char*>(sqlite3_column_text(statement, 0))));
    }
    sqlite3_finalize(statement);
    return names;
}

QStringList MediaLibrary::playlistNames() const {
    QStringList names;
    if (!m_database) {
        return names;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT name FROM media_playlists ORDER BY name COLLATE NOCASE;",
            -1, &statement, nullptr) != SQLITE_OK) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not read media playlists:" << sqliteError(m_database);
        return names;
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        names.append(QString::fromUtf8(
            reinterpret_cast<const char*>(sqlite3_column_text(statement, 0))));
    }
    sqlite3_finalize(statement);
    return names;
}

bool MediaLibrary::initialize(QString* errorMessage) {
    if (m_database) {
        return true;
    }
    m_acceptImports.store(true);
    if (m_databasePath.isEmpty()) {
        const QString message = QStringLiteral("Media library database path is empty.");
        if (errorMessage) {
            *errorMessage = message;
        }
        reportError(message);
        return false;
    }

    const QString dataDirectory = QFileInfo(m_databasePath).absolutePath();
    m_assetDirectory = QDir(dataDirectory).filePath(QStringLiteral("media/assets"));
    m_thumbnailDirectory = QDir(dataDirectory).filePath(QStringLiteral("media/thumbnails"));
    if (!QDir().mkpath(m_assetDirectory) || !QDir().mkpath(m_thumbnailDirectory)) {
        const QString message =
            QStringLiteral("The media library storage directories could not be created.");
        if (errorMessage) {
            *errorMessage = message;
        }
        reportError(message);
        return false;
    }

    const QByteArray encodedPath = QFile::encodeName(m_databasePath);
    if (sqlite3_open_v2(encodedPath.constData(), &m_database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not open media library database: %1")
                                    .arg(sqliteError(m_database));
        if (errorMessage) {
            *errorMessage = message;
        }
        if (m_database) {
            sqlite3_close(m_database);
            m_database = nullptr;
        }
        reportError(message);
        return false;
    }
    sqlite3_busy_timeout(m_database, 5000);

    const char* schema =
        "PRAGMA foreign_keys=ON;"
        "CREATE TABLE IF NOT EXISTS media_assets ("
        "  media_id TEXT PRIMARY KEY NOT NULL,"
        "  display_name TEXT NOT NULL,"
        "  file_name TEXT NOT NULL,"
        "  file_path TEXT NOT NULL UNIQUE,"
        "  category TEXT NOT NULL,"
        "  folder TEXT NOT NULL DEFAULT '',"
        "  media_type TEXT NOT NULL,"
        "  mime_type TEXT NOT NULL,"
        "  duration_ms INTEGER NOT NULL DEFAULT -1,"
        "  width INTEGER NOT NULL DEFAULT 0,"
        "  height INTEGER NOT NULL DEFAULT 0,"
        "  thumbnail_path TEXT NOT NULL,"
        "  favorite INTEGER NOT NULL DEFAULT 0,"
        "  imported_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        "  last_used_at TEXT"
        ");"
        "CREATE INDEX IF NOT EXISTS media_assets_category_idx "
        "ON media_assets(category, display_name COLLATE NOCASE);"
        "CREATE INDEX IF NOT EXISTS media_assets_recent_idx "
        "ON media_assets(last_used_at DESC);"
        "CREATE TABLE IF NOT EXISTS media_playlists ("
        "  name TEXT PRIMARY KEY NOT NULL,"
        "  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP"
        ");"
        "CREATE TABLE IF NOT EXISTS media_playlist_items ("
        "  playlist_name TEXT NOT NULL REFERENCES media_playlists(name) "
        "    ON UPDATE CASCADE ON DELETE CASCADE,"
        "  media_id TEXT NOT NULL REFERENCES media_assets(media_id) "
        "    ON DELETE CASCADE,"
        "  position INTEGER NOT NULL,"
        "  PRIMARY KEY(playlist_name, media_id)"
        ");"
        "CREATE INDEX IF NOT EXISTS media_playlist_order_idx "
        "ON media_playlist_items(playlist_name, position);";
    if (!execute(schema)) {
        const QString message =
            QStringLiteral("Could not initialize media library schema: %1")
                .arg(sqliteError(m_database));
        if (errorMessage) {
            *errorMessage = message;
        }
        sqlite3_close(m_database);
        m_database = nullptr;
        reportError(message);
        return false;
    }
    if (!reload(errorMessage)) {
        shutdown();
        return false;
    }
    setStatusMessage(QStringLiteral("Media library ready."));
    qCInfo(mediaLibraryLog) << "Media library initialized at" << m_databasePath;
    return true;
}

void MediaLibrary::shutdown() noexcept {
    m_acceptImports.store(false);
    m_importPool.clear();
    m_importPool.waitForDone();
    m_pendingImports = 0;
    emit importingChanged();
    if (m_database) {
        sqlite3_close(m_database);
        m_database = nullptr;
    }
}

bool MediaLibrary::rescan(QString* errorMessage) {
    return reload(errorMessage);
}

bool MediaLibrary::importFiles(const QStringList& fileUrls, const QString& category) {
    return !importFilesWithIds(fileUrls, category).isEmpty();
}

QVariantList MediaLibrary::importFilesWithIds(const QStringList& fileUrls,
                                              const QString& category) {
    if (!m_database) {
        reportError(QStringLiteral("The media library is not initialized."));
        return {};
    }
    if (!category.isEmpty() && !validCategory(category)) {
        reportError(QStringLiteral("Choose a supported media category."));
        return {};
    }

    QVariantList acceptedIds;
    for (const QString& fileUrl : fileUrls) {
        const QUrl url(fileUrl);
        const QString sourcePath = url.isLocalFile() ? url.toLocalFile() : fileUrl;
        const QFileInfo sourceInfo(sourcePath);
        if (!sourceInfo.exists() || !sourceInfo.isFile() || !sourceInfo.isReadable()) {
            const QString message = QStringLiteral("Cannot import media file: %1")
                                        .arg(sourcePath);
            reportError(message);
            emit importCompleted({}, false, message);
            continue;
        }

        ImportedMedia media;
        media.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
        media.displayName = sourceInfo.completeBaseName();
        media.fileName = sourceInfo.fileName();
        media.filePath = QDir(m_assetDirectory).filePath(
            media.id + (sourceInfo.suffix().isEmpty()
                ? QString() : QLatin1Char('.') + sourceInfo.suffix().toLower()));
        media.thumbnailPath = QDir(m_thumbnailDirectory)
                                  .filePath(media.id + QStringLiteral(".png"));
        media.mediaType = mediaTypeForFile(sourcePath);
        const QMimeType mime = QMimeDatabase().mimeTypeForFile(
            sourceInfo.fileName(), QMimeDatabase::MatchExtension);
        media.mimeType = mime.name();
        media.category = category.isEmpty()
            ? defaultCategory(media.mediaType) : category;

        ++m_pendingImports;
        acceptedIds.append(media.id);
        if (m_pendingImports == 1) {
            emit importingChanged();
        }
        setStatusMessage(QStringLiteral("Importing %1…").arg(media.fileName));

        const QPointer<MediaLibrary> guard(this);
        m_importPool.start(QRunnable::create(
            [guard, media = std::move(media), sourcePath,
             acceptImports = &m_acceptImports]() mutable {
                if (!QFile::copy(sourcePath, media.filePath)) {
                    media.error = QStringLiteral("The media file could not be copied into the library.");
                } else {
                    if (media.mediaType == QStringLiteral("image")) {
                        QImageReader reader(sourcePath);
                        const QSize originalSize = reader.size();
                        if (!reader.canRead()) {
                            media.error = QStringLiteral("The selected image could not be decoded: %1")
                                              .arg(reader.errorString());
                        } else {
                            media.width = originalSize.width();
                            media.height = originalSize.height();
                            if (originalSize.isValid()) {
                                reader.setScaledSize(originalSize.scaled(
                                    QSize(480, 270), Qt::KeepAspectRatio));
                            }
                            QImage thumbnail = reader.read();
                            if (!thumbnail.isNull()) {
                                thumbnail = thumbnail.scaled(
                                    QSize(480, 270), Qt::KeepAspectRatio,
                                    Qt::SmoothTransformation);
                                if (!thumbnail.save(media.thumbnailPath, "PNG")) {
                                    media.error = QStringLiteral(
                                        "The image was copied, but its thumbnail could not be saved.");
                                }
                            } else {
                                media.error = QStringLiteral("The selected image could not be decoded: %1")
                                                  .arg(reader.errorString());
                            }
                        }
                    } else {
                        QImage thumbnail;
                        if (media.mediaType == QStringLiteral("video")) {
                            thumbnail = videoThumbnail(sourcePath, &media.durationMs);
                        }
                        if (thumbnail.isNull()) {
                            thumbnail = genericThumbnail(
                                media.mediaType == QStringLiteral("audio")
                                    ? QStringLiteral("AUDIO") : QStringLiteral("VIDEO"));
                        }
                        if (!thumbnail.save(media.thumbnailPath, "PNG")) {
                            media.error = QStringLiteral(
                                "The media was copied, but its thumbnail could not be saved.");
                        }
                    }
                }
                if (!guard || !acceptImports->load()) {
                    QFile::remove(media.filePath);
                    QFile::remove(media.thumbnailPath);
                    return;
                }
                QMetaObject::invokeMethod(
                    guard.data(),
                    [guard, media = std::move(media)]() mutable {
                        if (guard) {
                            guard->completeImport(media);
                        }
                    },
                    Qt::QueuedConnection);
            }));
    }
    return acceptedIds;
}

QVariantMap MediaLibrary::itemById(const QString& mediaId) const {
    for (const QVariantMap& item : m_items) {
        if (item.value(QStringLiteral("mediaId")).toString() == mediaId) {
            return item;
        }
    }
    if (!m_database || mediaId.isEmpty()) {
        return {};
    }

    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT media_id, display_name, file_name, file_path, category, folder, "
        "media_type, mime_type, duration_ms, width, height, thumbnail_path, "
        "favorite, imported_at, last_used_at FROM media_assets WHERE media_id=?1;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not look up media entry:" << sqliteError(m_database);
        return {};
    }
    const QByteArray id = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, id.constData(), id.size(), SQLITE_TRANSIENT);
    QVariantMap item;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        item = itemFromStatement(statement);
    }
    sqlite3_finalize(statement);
    return item;
}

bool MediaLibrary::renameItem(const QString& mediaId, const QString& displayName) {
    const QString cleanName = displayName.trimmed();
    if (cleanName.isEmpty() || cleanName.size() > 200) {
        reportError(QStringLiteral("Media names must contain between 1 and 200 characters."));
        return false;
    }
    if (!updateTextValue(
            "UPDATE media_assets SET display_name=?1 WHERE media_id=?2;",
            cleanName, mediaId)) {
        return false;
    }
    return reload();
}

bool MediaLibrary::removeItem(const QString& mediaId) {
    const QVariantMap item = itemById(mediaId);
    if (item.isEmpty()) {
        reportError(QStringLiteral("The selected media entry no longer exists."));
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "DELETE FROM media_assets WHERE media_id=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not remove media entry: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray id = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, id.constData(), id.size(), SQLITE_TRANSIENT);
    const bool removed = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!removed) {
        reportError(QStringLiteral("The media entry could not be removed from the library."));
        return false;
    }

    const QStringList paths{
        item.value(QStringLiteral("filePath")).toString(),
        item.value(QStringLiteral("thumbnailPath")).toString()
    };
    for (const QString& path : paths) {
        if (QFile::exists(path) && !QFile::remove(path)) {
            reportError(QStringLiteral("The library entry was removed, but a stored media file could not be deleted: %1")
                            .arg(path));
        }
    }
    setStatusMessage(QStringLiteral("Media entry removed."));
    emit playlistItemsChanged();
    return reload();
}

bool MediaLibrary::setFavorite(const QString& mediaId, bool favorite) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "UPDATE media_assets SET favorite=?1 WHERE media_id=?2;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not update media favourite: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray id = mediaId.toUtf8();
    sqlite3_bind_int(statement, 1, favorite ? 1 : 0);
    sqlite3_bind_text(statement, 2, id.constData(), id.size(), SQLITE_TRANSIENT);
    const bool updated = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!updated) {
        reportError(QStringLiteral("The selected media entry no longer exists."));
        return false;
    }
    return reload();
}

bool MediaLibrary::setCategory(const QString& mediaId, const QString& category,
                               const QString& folder) {
    if (!validCategory(category) || folder.size() > 200) {
        reportError(QStringLiteral("Choose a supported category and a folder name up to 200 characters."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "UPDATE media_assets SET category=?1, folder=?2 WHERE media_id=?3;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not update media organization: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray categoryBytes = category.toUtf8();
    const QByteArray folderBytes = folder.trimmed().toUtf8();
    const QByteArray id = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, categoryBytes.constData(), categoryBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, folderBytes.constData(), folderBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 3, id.constData(), id.size(), SQLITE_TRANSIENT);
    const bool updated = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!updated) {
        reportError(QStringLiteral("The selected media entry no longer exists."));
        return false;
    }
    return reload();
}

bool MediaLibrary::markRecentlyUsed(const QString& mediaId) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "UPDATE media_assets SET last_used_at=CURRENT_TIMESTAMP WHERE media_id=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not update recent media history: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray id = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, id.constData(), id.size(), SQLITE_TRANSIENT);
    const bool updated = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!updated) {
        reportError(QStringLiteral("The selected media entry no longer exists."));
        return false;
    }
    return reload();
}

bool MediaLibrary::createPlaylist(const QString& name) {
    const QString cleanName = name.trimmed();
    if (!m_database || cleanName.isEmpty() || cleanName.size() > 80) {
        reportError(QStringLiteral("Playlist names must contain between 1 and 80 characters."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "INSERT INTO media_playlists(name) VALUES(?1);", -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not create playlist: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray encodedName = cleanName.toUtf8();
    sqlite3_bind_text(statement, 1, encodedName.constData(), encodedName.size(), SQLITE_TRANSIENT);
    const bool created = sqlite3_step(statement) == SQLITE_DONE;
    const QString message = sqliteError(m_database);
    sqlite3_finalize(statement);
    if (!created) {
        reportError(QStringLiteral("Playlist name already exists or could not be saved: %1")
                        .arg(message));
        return false;
    }
    emit playlistsChanged();
    return true;
}

bool MediaLibrary::renamePlaylist(const QString& oldName, const QString& newName) {
    const QString cleanName = newName.trimmed();
    if (!m_database || cleanName.isEmpty() || cleanName.size() > 80) {
        reportError(QStringLiteral("Playlist names must contain between 1 and 80 characters."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "UPDATE media_playlists SET name=?1 WHERE name=?2;", -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not rename playlist: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray newNameBytes = cleanName.toUtf8();
    const QByteArray oldNameBytes = oldName.toUtf8();
    sqlite3_bind_text(statement, 1, newNameBytes.constData(), newNameBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, oldNameBytes.constData(), oldNameBytes.size(), SQLITE_TRANSIENT);
    const bool renamed = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    const QString error = sqliteError(m_database);
    sqlite3_finalize(statement);
    if (!renamed) {
        reportError(QStringLiteral("Playlist could not be renamed: %1").arg(error));
        return false;
    }
    emit playlistsChanged();
    return true;
}

bool MediaLibrary::removePlaylist(const QString& name) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "DELETE FROM media_playlists WHERE name=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not remove playlist: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray encodedName = name.toUtf8();
    sqlite3_bind_text(statement, 1, encodedName.constData(), encodedName.size(), SQLITE_TRANSIENT);
    const bool removed = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!removed) {
        reportError(QStringLiteral("The selected playlist no longer exists."));
        return false;
    }
    emit playlistsChanged();
    return true;
}

bool MediaLibrary::addToPlaylist(const QString& name, const QString& mediaId) {
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "INSERT INTO media_playlist_items(playlist_name, media_id, position) "
        "SELECT ?1, ?2, COALESCE(MAX(position) + 1, 0) "
        "FROM media_playlist_items WHERE playlist_name=?1;";
    if (!m_database || sqlite3_prepare_v2(m_database, query, -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not add media to playlist: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray playlistBytes = name.toUtf8();
    const QByteArray mediaBytes = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, playlistBytes.constData(), playlistBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, mediaBytes.constData(), mediaBytes.size(), SQLITE_TRANSIENT);
    const bool added = sqlite3_step(statement) == SQLITE_DONE;
    const QString error = sqliteError(m_database);
    sqlite3_finalize(statement);
    if (!added) {
        reportError(QStringLiteral("Media could not be added to the playlist: %1")
                        .arg(error));
        return false;
    }
    emit playlistItemsChanged();
    return true;
}

bool MediaLibrary::removeFromPlaylist(const QString& name, const QString& mediaId) {
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "DELETE FROM media_playlist_items WHERE playlist_name=?1 AND media_id=?2;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not remove media from playlist: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    const QByteArray playlistBytes = name.toUtf8();
    const QByteArray mediaBytes = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, playlistBytes.constData(), playlistBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, mediaBytes.constData(), mediaBytes.size(), SQLITE_TRANSIENT);
    const bool removed = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!removed) {
        reportError(QStringLiteral("The media entry was not in that playlist."));
        return false;
    }
    emit playlistItemsChanged();
    return true;
}

QVariantList MediaLibrary::playlistItems(const QString& name) const {
    QVariantList result;
    if (!m_database) {
        return result;
    }
    const char* query =
        "SELECT a.media_id, a.display_name, a.file_name, a.file_path, a.category, "
        "a.folder, a.media_type, a.mime_type, a.duration_ms, a.width, a.height, "
        "a.thumbnail_path, a.favorite, a.imported_at, a.last_used_at "
        "FROM media_playlist_items p JOIN media_assets a ON a.media_id=p.media_id "
        "WHERE p.playlist_name=?1 ORDER BY p.position;";
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        qCWarning(mediaLibraryLog).noquote()
            << "Could not read playlist items:" << sqliteError(m_database);
        return result;
    }
    const QByteArray encodedName = name.toUtf8();
    sqlite3_bind_text(statement, 1, encodedName.constData(), encodedName.size(), SQLITE_TRANSIENT);
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(itemFromStatement(statement));
    }
    sqlite3_finalize(statement);
    return result;
}

void MediaLibrary::setSearchText(const QString& text) {
    const QString cleanText = text.trimmed();
    if (m_searchText == cleanText) {
        return;
    }
    m_searchText = cleanText;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The media search could not be applied."));
    }
}

void MediaLibrary::setCategoryFilter(const QString& category) {
    if (category != QStringLiteral("All") && !validCategory(category)) {
        reportError(QStringLiteral("Choose a supported media category."));
        return;
    }
    if (m_categoryFilter == category) {
        return;
    }
    m_categoryFilter = category;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The media category filter could not be applied."));
    }
}

void MediaLibrary::setFolderFilter(const QString& folder) {
    const QString cleanFolder = folder.trimmed();
    if (!cleanFolder.isEmpty() && !folderNames().contains(cleanFolder)) {
        reportError(QStringLiteral("The selected media folder does not exist."));
        return;
    }
    if (m_folderFilter == cleanFolder) {
        return;
    }
    m_folderFilter = cleanFolder;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The media folder filter could not be applied."));
    }
}

void MediaLibrary::setFavoritesOnly(bool enabled) {
    if (m_favoritesOnly == enabled) {
        return;
    }
    m_favoritesOnly = enabled;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The favourite media filter could not be applied."));
    }
}

void MediaLibrary::setRecentOnly(bool enabled) {
    if (m_recentOnly == enabled) {
        return;
    }
    m_recentOnly = enabled;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The recent media filter could not be applied."));
    }
}

void MediaLibrary::setVisualOnly(bool enabled) {
    if (m_visualOnly == enabled) {
        return;
    }
    m_visualOnly = enabled;
    emit filtersChanged();
    if (!reload()) {
        reportError(QStringLiteral("The visual media filter could not be applied."));
    }
}

bool MediaLibrary::reload(QString* errorMessage) {
    if (!m_database) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Media library database is not initialized.");
        }
        return false;
    }

    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT media_id, display_name, file_name, file_path, category, folder, "
        "media_type, mime_type, duration_ms, width, height, thumbnail_path, "
        "favorite, imported_at, last_used_at FROM media_assets "
        "WHERE (?1='' OR display_name LIKE ?2 ESCAPE '\\' OR file_name LIKE ?2 ESCAPE '\\') "
        "AND (?3='All' OR category=?3) "
        "AND (?4=0 OR favorite=1) "
        "AND (?5=0 OR last_used_at IS NOT NULL) "
        "AND (?6=0 OR media_type<>'audio') "
        "AND (?7='' OR folder=?7) "
        "ORDER BY CASE WHEN ?5=1 THEN last_used_at END DESC, "
        "display_name COLLATE NOCASE;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not query media library: %1")
                                    .arg(sqliteError(m_database));
        if (errorMessage) {
            *errorMessage = message;
        }
        reportError(message);
        return false;
    }

    QString escapedSearch = m_searchText;
    escapedSearch.replace(QLatin1Char('\\'), QStringLiteral("\\\\"));
    escapedSearch.replace(QLatin1Char('%'), QStringLiteral("\\%"));
    escapedSearch.replace(QLatin1Char('_'), QStringLiteral("\\_"));
    const QByteArray searchBytes = escapedSearch.toUtf8();
    const QByteArray pattern = QByteArrayLiteral("%") + searchBytes + QByteArrayLiteral("%");
    const QByteArray categoryBytes = m_categoryFilter.toUtf8();
    sqlite3_bind_text(statement, 1, searchBytes.constData(), searchBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, pattern.constData(), pattern.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 3, categoryBytes.constData(), categoryBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_int(statement, 4, m_favoritesOnly ? 1 : 0);
    sqlite3_bind_int(statement, 5, m_recentOnly ? 1 : 0);
    sqlite3_bind_int(statement, 6, m_visualOnly ? 1 : 0);
    const QByteArray folderBytes = m_folderFilter.toUtf8();
    sqlite3_bind_text(statement, 7, folderBytes.constData(), folderBytes.size(), SQLITE_TRANSIENT);

    QVector<QVariantMap> loadedItems;
    int result = SQLITE_OK;
    while ((result = sqlite3_step(statement)) == SQLITE_ROW) {
        loadedItems.append(itemFromStatement(statement));
    }
    sqlite3_finalize(statement);
    if (result != SQLITE_DONE) {
        const QString message = QStringLiteral("Could not read media library: %1")
                                    .arg(sqliteError(m_database));
        if (errorMessage) {
            *errorMessage = message;
        }
        reportError(message);
        return false;
    }

    const int oldCount = m_items.size();
    beginResetModel();
    m_items = std::move(loadedItems);
    endResetModel();
    if (oldCount != m_items.size()) {
        emit countChanged();
    }
    emit folderNamesChanged();
    emit catalogChanged();
    return true;
}

bool MediaLibrary::execute(const char* sql, QString* errorMessage) const {
    if (!m_database) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Media library database is not initialized.");
        }
        return false;
    }
    char* rawError = nullptr;
    if (sqlite3_exec(m_database, sql, nullptr, nullptr, &rawError) == SQLITE_OK) {
        return true;
    }
    const QString message = rawError
        ? QString::fromUtf8(rawError) : sqliteError(m_database);
    sqlite3_free(rawError);
    if (errorMessage) {
        *errorMessage = message;
    }
    return false;
}

bool MediaLibrary::updateTextValue(const char* sql, const QString& value,
                                  const QString& mediaId,
                                  QString* errorMessage) const {
    if (!m_database) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Media library database is not initialized.");
        }
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return false;
    }
    const QByteArray valueBytes = value.toUtf8();
    const QByteArray idBytes = mediaId.toUtf8();
    sqlite3_bind_text(statement, 1, valueBytes.constData(), valueBytes.size(), SQLITE_TRANSIENT);
    sqlite3_bind_text(statement, 2, idBytes.constData(), idBytes.size(), SQLITE_TRANSIENT);
    const bool updated = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    if (!updated && errorMessage) {
        *errorMessage = sqliteError(m_database);
    }
    sqlite3_finalize(statement);
    return updated;
}

void MediaLibrary::completeImport(const ImportedMedia& media) {
    if (m_pendingImports > 0) {
        --m_pendingImports;
    }
    emit importingChanged();

    if (!media.error.isEmpty()) {
        QFile::remove(media.filePath);
        QFile::remove(media.thumbnailPath);
        setStatusMessage(media.error);
        emit importCompleted(media.id, false, media.error);
        reportError(media.error);
        return;
    }

    sqlite3_stmt* statement = nullptr;
    const char* query =
        "INSERT INTO media_assets(media_id, display_name, file_name, file_path, "
        "category, media_type, mime_type, duration_ms, width, height, thumbnail_path) "
        "VALUES(?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11);";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not save imported media metadata: %1")
                                    .arg(sqliteError(m_database));
        QFile::remove(media.filePath);
        QFile::remove(media.thumbnailPath);
        setStatusMessage(message);
        emit importCompleted(media.id, false, message);
        reportError(message);
        return;
    }

    const QStringList values{
        media.id, media.displayName, media.fileName, media.filePath,
        media.category, media.mediaType, media.mimeType, media.thumbnailPath
    };
    for (int i = 0; i < 7; ++i) {
        const QByteArray encoded = values.at(i).toUtf8();
        sqlite3_bind_text(statement, i + 1, encoded.constData(), encoded.size(), SQLITE_TRANSIENT);
    }
    sqlite3_bind_int64(statement, 8, media.durationMs);
    sqlite3_bind_int(statement, 9, media.width);
    sqlite3_bind_int(statement, 10, media.height);
    const QByteArray thumbnailPath = values.at(7).toUtf8();
    sqlite3_bind_text(statement, 11, thumbnailPath.constData(),
                      thumbnailPath.size(), SQLITE_TRANSIENT);
    const bool inserted = sqlite3_step(statement) == SQLITE_DONE;
    const QString error = sqliteError(m_database);
    sqlite3_finalize(statement);
    if (!inserted) {
        const QString message = QStringLiteral("Could not save imported media metadata: %1")
                                    .arg(error);
        QFile::remove(media.filePath);
        QFile::remove(media.thumbnailPath);
        setStatusMessage(message);
        emit importCompleted(media.id, false, message);
        reportError(message);
        return;
    }

    if (!reload()) {
        emit importCompleted(media.id, false, m_statusMessage);
        return;
    }
    const QString message = QStringLiteral("Imported %1.")
                                .arg(media.displayName);
    setStatusMessage(message);
    emit importCompleted(media.id, true, message);
}

void MediaLibrary::setStatusMessage(const QString& message) {
    if (m_statusMessage == message) {
        return;
    }
    m_statusMessage = message;
    emit statusMessageChanged();
}

void MediaLibrary::reportError(const QString& message) {
    setStatusMessage(message);
    qCWarning(mediaLibraryLog).noquote() << message;
    emit errorOccurred(message);
}

QString MediaLibrary::defaultCategory(const QString& mediaType) const {
    if (mediaType == QStringLiteral("video")) {
        return QStringLiteral("Motion backgrounds");
    }
    if (mediaType == QStringLiteral("audio")) {
        return QStringLiteral("Audio");
    }
    return QStringLiteral("Imported media");
}

bool MediaLibrary::validCategory(const QString& category) const {
    return MediaCategories.contains(category);
}

QVariantMap MediaLibrary::itemFromStatement(sqlite3_stmt* statement) const {
    auto text = [statement](int column) {
        const auto* value = reinterpret_cast<const char*>(
            sqlite3_column_text(statement, column));
        return value ? QString::fromUtf8(value) : QString();
    };
    const QString filePath = text(3);
    const QString thumbnailPath = text(11);
    return {
        {QStringLiteral("mediaId"), text(0)},
        {QStringLiteral("displayName"), text(1)},
        {QStringLiteral("fileName"), text(2)},
        {QStringLiteral("filePath"), filePath},
        {QStringLiteral("fileUrl"), QUrl::fromLocalFile(filePath).toString()},
        {QStringLiteral("category"), text(4)},
        {QStringLiteral("folder"), text(5)},
        {QStringLiteral("mediaType"), text(6)},
        {QStringLiteral("mimeType"), text(7)},
        {QStringLiteral("durationMs"), sqlite3_column_int64(statement, 8)},
        {QStringLiteral("width"), sqlite3_column_int(statement, 9)},
        {QStringLiteral("height"), sqlite3_column_int(statement, 10)},
        {QStringLiteral("thumbnailPath"), thumbnailPath},
        {QStringLiteral("thumbnailUrl"),
         QUrl::fromLocalFile(thumbnailPath).toString()},
        {QStringLiteral("favorite"), sqlite3_column_int(statement, 12) != 0},
        {QStringLiteral("importedAt"), text(13)},
        {QStringLiteral("lastUsedAt"), text(14)}
    };
}
