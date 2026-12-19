#pragma once

#include "IMediaLibrary.h"

#include <QAbstractListModel>
#include <QHash>
#include <QThreadPool>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>

struct sqlite3;
struct sqlite3_stmt;

class MediaLibrary final : public QAbstractListModel, public IMediaLibrary {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool importing READ importing NOTIFY importingChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)
    Q_PROPERTY(QString searchText READ searchText WRITE setSearchText NOTIFY filtersChanged)
    Q_PROPERTY(QString categoryFilter READ categoryFilter WRITE setCategoryFilter NOTIFY filtersChanged)
    Q_PROPERTY(QString folderFilter READ folderFilter WRITE setFolderFilter NOTIFY filtersChanged)
    Q_PROPERTY(bool favoritesOnly READ favoritesOnly WRITE setFavoritesOnly NOTIFY filtersChanged)
    Q_PROPERTY(bool recentOnly READ recentOnly WRITE setRecentOnly NOTIFY filtersChanged)
    Q_PROPERTY(bool visualOnly READ visualOnly WRITE setVisualOnly NOTIFY filtersChanged)
    Q_PROPERTY(QStringList categories READ categories CONSTANT)
    Q_PROPERTY(QStringList folderNames READ folderNames NOTIFY folderNamesChanged)
    Q_PROPERTY(QStringList playlistNames READ playlistNames NOTIFY playlistsChanged)

public:
    explicit MediaLibrary(QString databasePath, QObject* parent = nullptr);
    ~MediaLibrary() override;

    [[nodiscard]] QString moduleId() const override;
    [[nodiscard]] int rowCount(const QModelIndex& parent = {}) const override;
    [[nodiscard]] QVariant data(const QModelIndex& index,
                                int role = Qt::DisplayRole) const override;
    [[nodiscard]] QHash<int, QByteArray> roleNames() const override;
    // Returns the complete imported-media catalog for QML selection controls.
    Q_INVOKABLE [[nodiscard]] QVariantList items() const override;

    [[nodiscard]] int count() const;
    [[nodiscard]] bool importing() const;
    [[nodiscard]] QString statusMessage() const;
    [[nodiscard]] QString searchText() const;
    [[nodiscard]] QString categoryFilter() const;
    [[nodiscard]] QString folderFilter() const;
    [[nodiscard]] bool favoritesOnly() const;
    [[nodiscard]] bool recentOnly() const;
    [[nodiscard]] bool visualOnly() const;
    [[nodiscard]] QStringList categories() const;
    [[nodiscard]] QStringList folderNames() const;
    [[nodiscard]] QStringList playlistNames() const;

    bool initialize(QString* errorMessage);
    void shutdown() noexcept override;
    bool rescan(QString* errorMessage) override;

    Q_INVOKABLE bool importFiles(const QStringList& fileUrls,
                                 const QString& category = QString());
    Q_INVOKABLE QVariantList importFilesWithIds(
        const QStringList& fileUrls, const QString& category = QString());
    Q_INVOKABLE QVariantMap itemById(const QString& mediaId) const;
    Q_INVOKABLE bool renameItem(const QString& mediaId, const QString& displayName);
    Q_INVOKABLE bool removeItem(const QString& mediaId);
    Q_INVOKABLE bool setFavorite(const QString& mediaId, bool favorite);
    Q_INVOKABLE bool setCategory(const QString& mediaId,
                                 const QString& category,
                                 const QString& folder = QString());
    Q_INVOKABLE bool markRecentlyUsed(const QString& mediaId);

    Q_INVOKABLE bool createPlaylist(const QString& name);
    Q_INVOKABLE bool renamePlaylist(const QString& oldName, const QString& newName);
    Q_INVOKABLE bool removePlaylist(const QString& name);
    Q_INVOKABLE bool addToPlaylist(const QString& name, const QString& mediaId);
    Q_INVOKABLE bool removeFromPlaylist(const QString& name, const QString& mediaId);
    Q_INVOKABLE QVariantList playlistItems(const QString& name) const;

    Q_INVOKABLE void setSearchText(const QString& text);
    Q_INVOKABLE void setCategoryFilter(const QString& category);
    Q_INVOKABLE void setFolderFilter(const QString& folder);
    Q_INVOKABLE void setFavoritesOnly(bool enabled);
    Q_INVOKABLE void setRecentOnly(bool enabled);
    Q_INVOKABLE void setVisualOnly(bool enabled);

signals:
    void countChanged();
    void importingChanged();
    void statusMessageChanged();
    void filtersChanged();
    void folderNamesChanged();
    void playlistsChanged();
    void importCompleted(const QString& mediaId, bool success, const QString& message);
    void playlistItemsChanged();
    void catalogChanged();
    void errorOccurred(const QString& message);

private:
    enum MediaRole {
        MediaIdRole = Qt::UserRole + 1,
        DisplayNameRole,
        FileNameRole,
        FilePathRole,
        FileUrlRole,
        CategoryRole,
        FolderRole,
        MediaTypeRole,
        MimeTypeRole,
        DurationMsRole,
        WidthRole,
        HeightRole,
        ThumbnailPathRole,
        ThumbnailUrlRole,
        FavoriteRole,
        ImportedAtRole,
        LastUsedAtRole
    };

    struct ImportedMedia;

    bool reload(QString* errorMessage = nullptr);
    bool execute(const char* sql, QString* errorMessage = nullptr) const;
    bool updateTextValue(const char* sql, const QString& value,
                         const QString& mediaId, QString* errorMessage = nullptr) const;
    void completeImport(const ImportedMedia& media);
    void setStatusMessage(const QString& message);
    void reportError(const QString& message);
    [[nodiscard]] QString defaultCategory(const QString& mediaType) const;
    [[nodiscard]] bool validCategory(const QString& category) const;
    [[nodiscard]] QVariantMap itemFromStatement(sqlite3_stmt* statement) const;

    QString m_databasePath;
    QString m_assetDirectory;
    QString m_thumbnailDirectory;
    sqlite3* m_database = nullptr;
    QThreadPool m_importPool;
    QVector<QVariantMap> m_items;
    QString m_searchText;
    QString m_categoryFilter = QStringLiteral("All");
    QString m_folderFilter;
    QString m_statusMessage;
    int m_pendingImports = 0;
    std::atomic_bool m_acceptImports = true;
    bool m_favoritesOnly = false;
    bool m_recentOnly = false;
    bool m_visualOnly = false;
};
