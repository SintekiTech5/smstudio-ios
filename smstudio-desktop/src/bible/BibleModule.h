#pragma once

#include "IBibleModule.h"

#include <QAbstractListModel>
#include <QHash>
#include <QStringList>
#include <QThreadPool>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>

struct sqlite3;
struct sqlite3_stmt;

class BibleModule final : public QAbstractListModel, public IBibleModule {
    Q_OBJECT
    Q_PROPERTY(QVariantList translations READ translations NOTIFY translationsChanged)
    Q_PROPERTY(QStringList localDefaultFiles READ localDefaultFiles CONSTANT)
    Q_PROPERTY(QString selectedTranslationId READ selectedTranslationId
               NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedTranslationName READ selectedTranslationName
               NOTIFY selectionChanged)
    Q_PROPERTY(QString testamentFilter READ testamentFilter WRITE setTestamentFilter
               NOTIFY selectionChanged)
    Q_PROPERTY(QVariantList books READ books NOTIFY selectionChanged)
    Q_PROPERTY(int selectedBookOrder READ selectedBookOrder NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedBookName READ selectedBookName NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedTestament READ selectedTestament NOTIFY selectionChanged)
    Q_PROPERTY(QVariantList chapters READ chapters NOTIFY selectionChanged)
    Q_PROPERTY(int selectedChapter READ selectedChapter NOTIFY selectionChanged)
    Q_PROPERTY(int verseCount READ verseCount NOTIFY verseCountChanged)
    Q_PROPERTY(int resultCount READ resultCount NOTIFY resultCountChanged)
    Q_PROPERTY(int selectedStartVerse READ selectedStartVerse NOTIFY passageChanged)
    Q_PROPERTY(int selectedEndVerse READ selectedEndVerse NOTIFY passageChanged)
    Q_PROPERTY(QString preparedText READ preparedText NOTIFY passageChanged)
    Q_PROPERTY(QString preparedReference READ preparedReference NOTIFY passageChanged)
    Q_PROPERTY(QString searchError READ searchError NOTIFY searchErrorChanged)
    Q_PROPERTY(bool importing READ importing NOTIFY importingChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusMessageChanged)
    Q_PROPERTY(QStringList collections READ collections NOTIFY collectionsChanged)
    Q_PROPERTY(QVariantList favorites READ favorites NOTIFY savedPassagesChanged)
    Q_PROPERTY(QVariantList recent READ recent NOTIFY savedPassagesChanged)

public:
    explicit BibleModule(QString databasePath, QObject* parent = nullptr);
    ~BibleModule() override;

    [[nodiscard]] QString moduleId() const override;
    [[nodiscard]] int rowCount(const QModelIndex& parent = {}) const override;
    [[nodiscard]] QVariant data(const QModelIndex& index,
                                int role = Qt::DisplayRole) const override;
    [[nodiscard]] QHash<int, QByteArray> roleNames() const override;

    [[nodiscard]] QVariantList translations() const;
    [[nodiscard]] QStringList localDefaultFiles() const;
    [[nodiscard]] QString selectedTranslationId() const;
    [[nodiscard]] QString selectedTranslationName() const;
    [[nodiscard]] QString testamentFilter() const;
    [[nodiscard]] QVariantList books() const;
    [[nodiscard]] int selectedBookOrder() const;
    [[nodiscard]] QString selectedBookName() const;
    [[nodiscard]] QString selectedTestament() const;
    [[nodiscard]] QVariantList chapters() const;
    [[nodiscard]] int selectedChapter() const;
    [[nodiscard]] int verseCount() const;
    [[nodiscard]] int resultCount() const;
    [[nodiscard]] int selectedStartVerse() const;
    [[nodiscard]] int selectedEndVerse() const;
    [[nodiscard]] QString preparedText() const;
    [[nodiscard]] QString preparedReference() const;
    [[nodiscard]] QString searchError() const;
    [[nodiscard]] bool importing() const;
    [[nodiscard]] QString statusMessage() const;
    [[nodiscard]] QStringList collections() const;
    [[nodiscard]] QVariantList favorites() const;
    [[nodiscard]] QVariantList recent() const;

    bool initialize(QString* errorMessage) override;
    void shutdown() noexcept override;
    [[nodiscard]] QVariantList search(const QString& query,
                                      QString* errorMessage) const override;

    // Starts importing packaged local versions not already installed; false means scheduling failed.
    [[nodiscard]] bool importMissingLocalTranslations();
    Q_INVOKABLE bool importTranslation(const QString& fileUrl);
    Q_INVOKABLE bool importLocalTranslations(const QStringList& fileUrls,
                                             bool permissionConfirmed);
    Q_INVOKABLE QVariantList booksForTestament(const QString& testament) const;
    Q_INVOKABLE QVariantList findBooks(const QString& query) const;
    Q_INVOKABLE void selectTranslation(const QString& translationId);
    Q_INVOKABLE void selectBook(int bookOrder);
    Q_INVOKABLE void selectChapter(int chapter);
    Q_INVOKABLE bool searchText(const QString& query);
    Q_INVOKABLE bool searchReference(const QString& reference);
    Q_INVOKABLE bool selectSearchResult(int row);
    Q_INVOKABLE bool preparePassage(int firstVerse, int lastVerse);
    Q_INVOKABLE bool openPassage(const QString& translationId, int bookOrder,
                                 int chapter, int firstVerse, int lastVerse);
    Q_INVOKABLE bool moveVerse(int direction);
    Q_INVOKABLE bool movePassage(int direction);
    Q_INVOKABLE void clearPreparedPassage();
    Q_INVOKABLE bool toggleFavorite();
    Q_INVOKABLE bool createCollection(const QString& name);
    Q_INVOKABLE bool removeCollection(const QString& name);
    Q_INVOKABLE bool addPreparedToCollection(const QString& name);
    Q_INVOKABLE QVariantList collectionItems(const QString& name) const;
    Q_INVOKABLE bool markRecentlyUsed();
    Q_INVOKABLE QVariantList visualBackgrounds() const;

    void setTestamentFilter(const QString& testament);

signals:
    void translationsChanged();
    void selectionChanged();
    void verseCountChanged();
    void resultCountChanged();
    void passageChanged();
    void searchErrorChanged();
    void importingChanged();
    void statusMessageChanged();
    void collectionsChanged();
    void savedPassagesChanged();
    void errorOccurred(const QString& message);

private:
    enum VerseRole {
        TranslationIdRole = Qt::UserRole + 1,
        BookOrderRole,
        BookNameRole,
        TestamentRole,
        ChapterRole,
        VerseRoleNumber,
        TextRole,
        ReferenceRole
    };

    bool reloadTranslations(QString* errorMessage = nullptr);
    bool reloadBooks(QString* errorMessage = nullptr);
    bool loadChapter(QString* errorMessage = nullptr);
    bool setRows(QVector<QVariantMap> rows);
    bool setSearchRows(QVector<QVariantMap> rows);
    bool queryPassage(int firstVerse, int lastVerse,
                      QString* text, QString* reference,
                      QString* errorMessage = nullptr) const;
    bool validateTranslationId(const QString& translationId) const;
    void finishImport(const QString& translationId, const QString& error);
    void finishLocalImports(const QStringList& translationIds,
                            const QStringList& errors);
    void setSearchError(const QString& message);
    void setStatusMessage(const QString& message);
    void reportError(const QString& message);
    [[nodiscard]] QVariantList passagesFromQuery(const char* query,
                                                  int limit = 100) const;
    [[nodiscard]] QVariantMap rowFromStatement(sqlite3_stmt* statement) const;

    QString m_databasePath;
    sqlite3* m_database = nullptr;
    QThreadPool m_importPool;
    QVector<QVariantMap> m_rows;
    QVariantList m_translations;
    QStringList m_collections;
    QString m_selectedTranslationId;
    QString m_selectedTranslationName;
    QString m_testamentFilter = QStringLiteral("All");
    QString m_selectedBookName;
    QString m_selectedTestament;
    QString m_preparedText;
    QString m_preparedReference;
    QString m_searchError;
    QString m_statusMessage;
    int m_selectedBookOrder = 0;
    int m_selectedChapter = 0;
    int m_verseCount = 0;
    int m_resultCount = 0;
    int m_selectedStartVerse = 0;
    int m_selectedEndVerse = 0;
    bool m_importing = false;
    bool m_searchMode = false;
    std::atomic_bool m_acceptImports = true;
};
