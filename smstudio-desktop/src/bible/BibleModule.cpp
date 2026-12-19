#include "BibleModule.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QMetaObject>
#include <QPointer>
#include <QRegularExpression>
#include <QSet>
#include <QUrl>
#include <QUuid>

#include <sqlite3.h>

#include <algorithm>
#include <climits>

namespace {
Q_LOGGING_CATEGORY(bibleLog, "smstudio.bible")

QString sqliteError(sqlite3* database) {
    return QString::fromUtf8(database ? sqlite3_errmsg(database)
                                      : "SQLite is unavailable.");
}

bool executeSql(sqlite3* database, const char* sql, QString* errorMessage) {
    char* rawError = nullptr;
    if (sqlite3_exec(database, sql, nullptr, nullptr, &rawError) == SQLITE_OK) {
        return true;
    }
    if (errorMessage) {
        *errorMessage = rawError ? QString::fromUtf8(rawError)
                                 : sqliteError(database);
    }
    sqlite3_free(rawError);
    return false;
}

QByteArray utf8(const QString& value) {
    return value.toUtf8();
}

bool bindText(sqlite3_stmt* statement, int index, const QString& value) {
    const QByteArray bytes = utf8(value);
    return sqlite3_bind_text(statement, index, bytes.constData(), bytes.size(),
                             SQLITE_TRANSIENT) == SQLITE_OK;
}

QString normalizedBookName(const QString& value) {
    const QString folded = value.normalized(QString::NormalizationForm_KD)
                               .toCaseFolded();
    QString normalized;
    normalized.reserve(folded.size());
    for (const QChar character : folded) {
        if (character.isLetterOrNumber()) {
            normalized.append(character);
        }
    }
    return normalized;
}

bool isSubsequence(const QString& query, const QString& candidate) {
    qsizetype queryIndex = 0;
    for (const QChar character : candidate) {
        if (queryIndex < query.size() && query.at(queryIndex) == character) {
            ++queryIndex;
        }
    }
    return queryIndex == query.size();
}

int editDistance(const QString& left, const QString& right) {
    QVector<int> previous(right.size() + 1);
    QVector<int> current(right.size() + 1);
    for (qsizetype j = 0; j <= right.size(); ++j) {
        previous[j] = static_cast<int>(j);
    }
    for (qsizetype i = 1; i <= left.size(); ++i) {
        current[0] = static_cast<int>(i);
        for (qsizetype j = 1; j <= right.size(); ++j) {
            const int substitutionCost =
                left.at(i - 1) == right.at(j - 1) ? 0 : 1;
            current[j] = std::min({
                previous[j] + 1,
                current[j - 1] + 1,
                previous[j - 1] + substitutionCost
            });
        }
        std::swap(previous, current);
    }
    return previous.last();
}

int bookMatchScore(const QString& query, const QString& name,
                   const QString& abbreviation) {
    const QString normalizedName = normalizedBookName(name);
    const QString normalizedAbbreviation = normalizedBookName(abbreviation);
    if (query == normalizedName || query == normalizedAbbreviation) {
        return 0;
    }
    if (normalizedName.startsWith(query)) {
        return 1;
    }
    if (normalizedAbbreviation.startsWith(query)) {
        return 2;
    }
    if (normalizedName.contains(query)) {
        return 3;
    }
    if (normalizedAbbreviation.contains(query)) {
        return 4;
    }
    if (query.size() >= 2
        && (isSubsequence(query, normalizedName)
            || isSubsequence(query, normalizedAbbreviation))) {
        return 5;
    }
    if (query.size() >= 3) {
        const int distance = std::min(editDistance(query, normalizedName),
                                      editDistance(query, normalizedAbbreviation));
        if (distance <= 1) {
            return 6 + distance;
        }
    }
    return -1;
}

struct ImportedBook {
    QString name;
    QString abbreviation;
    QString testament;
    QVector<QStringList> chapters;
};

struct ImportedTranslation {
    QString id;
    QString name;
    QString language;
    QString license;
    QString licenseUrl;
    QString copyrightNotice;
    QVector<ImportedBook> books;
};

struct LocalTranslationIdentity {
    QString id;
    QString name;
    QString language;
};

LocalTranslationIdentity localTranslationIdentity(const QString& sourcePath) {
    QString baseName = QFileInfo(sourcePath).completeBaseName();
    QString language = QStringLiteral("en");
    const qsizetype separator = baseName.indexOf(QLatin1Char('_'));
    if (separator > 0) {
        const QString candidateLanguage = baseName.left(separator).toLower();
        if (QRegularExpression(QStringLiteral("^[a-z]{2,3}$"))
                .match(candidateLanguage).hasMatch()) {
            language = candidateLanguage;
            baseName = baseName.mid(separator + 1);
        }
    }

    const QString versionName = baseName.trimmed().toUpper();
    QString id = QStringLiteral("LOCAL-") + versionName;
    id.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9._-]")),
               QStringLiteral("-"));
    id = id.left(48);
    if (versionName.isEmpty() || id == QStringLiteral("LOCAL-"))
        return {};
    return {id, versionName, language};
}

bool parseTranslation(const QByteArray& json, const QString& sourcePath,
                      bool allowLocalArray, ImportedTranslation* translation,
                      QString* errorMessage) {
    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(json, &parseError);
    const bool localArray = document.isArray() && allowLocalArray;
    if (parseError.error != QJsonParseError::NoError
        || (!document.isObject() && !localArray)) {
        *errorMessage = document.isArray() && !allowLocalArray
            ? QStringLiteral(
                "This local JSON format requires permission-confirmed import.")
            : QStringLiteral("The Bible dataset is not valid JSON: %1")
                  .arg(parseError.errorString());
        return false;
    }
    const QJsonObject root = document.object();
    const QJsonObject metadata = root.value(QStringLiteral("translation")).toObject();
    QJsonArray inputBooks;
    if (localArray) {
        inputBooks = document.array();
        if (inputBooks.size() != 66) {
            *errorMessage = QStringLiteral(
                "Local Bible JSON arrays must contain all 66 books in canonical order.");
            return false;
        }

        const LocalTranslationIdentity identity = localTranslationIdentity(sourcePath);
        if (identity.id.isEmpty()) {
            *errorMessage = QStringLiteral(
                "The local Bible JSON needs a filename that identifies its version.");
            return false;
        }
        translation->id = identity.id;
        translation->name = identity.name;
        translation->language = identity.language;
        translation->license = QStringLiteral(
            "User-confirmed local use; license metadata not supplied");
        translation->licenseUrl.clear();
        translation->copyrightNotice = QStringLiteral(
            "Imported locally after operator permission confirmation; "
            "licensing was not independently verified.");
    } else {
        const QString id = metadata.value(QStringLiteral("id")).toString().trimmed();
        const QString idPattern = QStringLiteral("^[A-Za-z0-9._-]{1,48}$");
        const QString licenseUrl =
            metadata.value(QStringLiteral("licenseUrl")).toString().trimmed();
        const QUrl parsedLicenseUrl(licenseUrl);
        if (root.value(QStringLiteral("schemaVersion")).toInt() != 1
            || !QRegularExpression(idPattern).match(id).hasMatch()
            || metadata.value(QStringLiteral("name")).toString().trimmed().isEmpty()
            || metadata.value(QStringLiteral("language")).toString().trimmed().isEmpty()
            || metadata.value(QStringLiteral("license")).toString().trimmed().isEmpty()
            || metadata.value(QStringLiteral("copyrightNotice")).toString().trimmed().isEmpty()
            || !parsedLicenseUrl.isValid()
            || (parsedLicenseUrl.scheme() != QStringLiteral("https")
                && parsedLicenseUrl.scheme() != QStringLiteral("http"))) {
            *errorMessage = QStringLiteral(
                "The dataset must include schemaVersion 1 and complete translation, language, "
                "license, license URL, and copyright-notice metadata.");
            return false;
        }
        inputBooks = root.value(QStringLiteral("books")).toArray();
        translation->id = id;
        translation->name = metadata.value(QStringLiteral("name")).toString().trimmed();
        translation->language =
            metadata.value(QStringLiteral("language")).toString().trimmed();
        translation->license =
            metadata.value(QStringLiteral("license")).toString().trimmed();
        translation->licenseUrl = licenseUrl;
        translation->copyrightNotice =
            metadata.value(QStringLiteral("copyrightNotice")).toString().trimmed();
    }

    if (inputBooks.isEmpty() || inputBooks.size() > 100) {
        *errorMessage = QStringLiteral("The dataset must contain between 1 and 100 books.");
        return false;
    }
    QSet<QString> bookNames;
    for (int bookIndex = 0; bookIndex < inputBooks.size(); ++bookIndex) {
        const QJsonObject object = inputBooks.at(bookIndex).toObject();
        ImportedBook book;
        book.name = object.value(QStringLiteral("name")).toString().trimmed();
        book.abbreviation =
            object.value(QStringLiteral("abbreviation")).toString().trimmed();
        if (book.abbreviation.isEmpty() && localArray) {
            book.abbreviation = object.value(QStringLiteral("abbrev")).toString().trimmed();
        }
        const QString testament =
            object.value(QStringLiteral("testament")).toString().trimmed().toLower();
        if (testament == QStringLiteral("ot")
            || testament == QStringLiteral("old")
            || testament == QStringLiteral("old testament")) {
            book.testament = QStringLiteral("Old Testament");
        } else if (testament == QStringLiteral("nt")
                   || testament == QStringLiteral("new")
                   || testament == QStringLiteral("new testament")) {
            book.testament = QStringLiteral("New Testament");
        } else if (localArray) {
            book.testament = bookIndex < 39
                ? QStringLiteral("Old Testament")
                : QStringLiteral("New Testament");
        }
        const QJsonArray chapters = object.value(QStringLiteral("chapters")).toArray();
        const QString key = book.name.toCaseFolded();
        if (book.name.isEmpty() || book.abbreviation.isEmpty()
            || book.testament.isEmpty() || bookNames.contains(key)
            || chapters.isEmpty() || chapters.size() > 200) {
            *errorMessage = QStringLiteral(
                "Each book must have a unique name, abbreviation, testament, and chapters.");
            return false;
        }
        bookNames.insert(key);
        for (const QJsonValue& chapterValue : chapters) {
            const QJsonArray verses = chapterValue.toArray();
            if (verses.isEmpty() || verses.size() > 300) {
                *errorMessage = QStringLiteral(
                    "Every chapter must contain between 1 and 300 verse strings.");
                return false;
            }
            QStringList chapter;
            for (const QJsonValue& verseValue : verses) {
                const QString text = verseValue.isString()
                    ? verseValue.toString().trimmed()
                    : verseValue.toObject().value(QStringLiteral("text"))
                          .toString().trimmed();
                if (text.isEmpty()) {
                    *errorMessage = QStringLiteral(
                        "Verse text cannot be empty; provide verses in canonical order.");
                    return false;
                }
                chapter.append(text);
            }
            book.chapters.append(std::move(chapter));
        }
        translation->books.append(std::move(book));
    }

    return true;
}

bool saveTranslation(const QString& databasePath, const QString& filePath,
                     QString* translationId, QString* errorMessage,
                     bool allowLocalArray = false) {
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        *errorMessage = QStringLiteral("Could not read the selected Bible dataset: %1")
                            .arg(file.errorString());
        return false;
    }
    ImportedTranslation translation;
    if (!parseTranslation(file.readAll(), filePath, allowLocalArray,
                          &translation, errorMessage)) {
        return false;
    }

    const QByteArray encodedPath = QFile::encodeName(databasePath);
    sqlite3* database = nullptr;
    if (sqlite3_open_v2(encodedPath.constData(), &database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nullptr) != SQLITE_OK) {
        *errorMessage = QStringLiteral("Could not open the Bible database: %1")
                            .arg(sqliteError(database));
        if (database) {
            sqlite3_close(database);
        }
        return false;
    }
    sqlite3_busy_timeout(database, 10000);
    QString sqlError;
    if (!executeSql(database, "PRAGMA foreign_keys=ON; BEGIN IMMEDIATE;",
                    &sqlError)) {
        *errorMessage = QStringLiteral("Could not begin Bible import: %1").arg(sqlError);
        sqlite3_close(database);
        return false;
    }

    const QByteArray id = utf8(translation.id);
    sqlite3_stmt* statement = nullptr;
    const char* statements[] = {
        "DELETE FROM bible_translations WHERE translation_id=?1;",
        "INSERT INTO bible_translations(translation_id,name,language,license,"
        "license_url,copyright_notice) VALUES(?1,?2,?3,?4,?5,?6);",
        "INSERT INTO bible_books(translation_id,book_order,name,abbreviation,"
        "testament,chapter_count) VALUES(?1,?2,?3,?4,?5,?6);",
        "INSERT INTO bible_verses(translation_id,book_order,chapter,verse,text) "
        "VALUES(?1,?2,?3,?4,?5);"
    };
    bool success = true;
    for (int i = 0; i < 2 && success; ++i) {
        if (sqlite3_prepare_v2(database, statements[i], -1, &statement, nullptr)
            != SQLITE_OK) {
            sqlError = sqliteError(database);
            success = false;
            break;
        }
        bindText(statement, 1, translation.id);
        if (i == 1) {
            bindText(statement, 2, translation.name);
            bindText(statement, 3, translation.language);
            bindText(statement, 4, translation.license);
            bindText(statement, 5, translation.licenseUrl);
            bindText(statement, 6, translation.copyrightNotice);
        }
        if (sqlite3_step(statement) != SQLITE_DONE) {
            sqlError = sqliteError(database);
            success = false;
        }
        sqlite3_finalize(statement);
        statement = nullptr;
    }

    if (success && sqlite3_prepare_v2(database, statements[2], -1, &statement,
                                      nullptr) != SQLITE_OK) {
        sqlError = sqliteError(database);
        success = false;
    }
    if (success) {
        for (int bookIndex = 0;
             bookIndex < translation.books.size() && success; ++bookIndex) {
            const ImportedBook& book = translation.books.at(bookIndex);
            bindText(statement, 1, translation.id);
            sqlite3_bind_int(statement, 2, bookIndex + 1);
            bindText(statement, 3, book.name);
            bindText(statement, 4, book.abbreviation);
            bindText(statement, 5, book.testament);
            sqlite3_bind_int(statement, 6, book.chapters.size());
            if (sqlite3_step(statement) != SQLITE_DONE) {
                sqlError = sqliteError(database);
                success = false;
            }
            sqlite3_reset(statement);
            sqlite3_clear_bindings(statement);
            if (!success) {
                break;
            }
        }
        sqlite3_finalize(statement);
        statement = nullptr;
    }

    if (success && sqlite3_prepare_v2(database, statements[3], -1, &statement,
                                      nullptr) != SQLITE_OK) {
        sqlError = sqliteError(database);
        success = false;
    }
    if (success) {
        for (int bookIndex = 0;
             bookIndex < translation.books.size() && success; ++bookIndex) {
            const ImportedBook& book = translation.books.at(bookIndex);
            for (int chapterIndex = 0;
                 chapterIndex < book.chapters.size() && success; ++chapterIndex) {
                const QStringList& verses = book.chapters.at(chapterIndex);
                for (int verseIndex = 0; verseIndex < verses.size(); ++verseIndex) {
                    bindText(statement, 1, translation.id);
                    sqlite3_bind_int(statement, 2, bookIndex + 1);
                    sqlite3_bind_int(statement, 3, chapterIndex + 1);
                    sqlite3_bind_int(statement, 4, verseIndex + 1);
                    bindText(statement, 5, verses.at(verseIndex));
                    if (sqlite3_step(statement) != SQLITE_DONE) {
                        sqlError = sqliteError(database);
                        success = false;
                        break;
                    }
                    sqlite3_reset(statement);
                    sqlite3_clear_bindings(statement);
                }
            }
        }
        sqlite3_finalize(statement);
    }

    if (success) {
        success = executeSql(database, "COMMIT;", &sqlError);
    } else {
        executeSql(database, "ROLLBACK;", nullptr);
    }
    if (!success) {
        *errorMessage = QStringLiteral("Bible dataset import failed: %1").arg(sqlError);
    } else {
        *translationId = translation.id;
    }
    sqlite3_close(database);
    return success;
}

QString escapedLikePattern(QString value) {
    value.replace(QLatin1Char('\\'), QStringLiteral("\\\\"));
    value.replace(QLatin1Char('%'), QStringLiteral("\\%"));
    value.replace(QLatin1Char('_'), QStringLiteral("\\_"));
    return QStringLiteral("%") + value + QStringLiteral("%");
}

QString referenceString(const QString& book, int chapter, int firstVerse,
                        int lastVerse) {
    QString reference = QStringLiteral("%1 %2").arg(book).arg(chapter);
    if (firstVerse > 0) {
        reference += QStringLiteral(":%1").arg(firstVerse);
        if (lastVerse > firstVerse) {
            reference += QStringLiteral("-%1").arg(lastVerse);
        }
    }
    return reference;
}
}

BibleModule::BibleModule(QString databasePath, QObject* parent)
    : QAbstractListModel(parent),
      m_databasePath(std::move(databasePath)) {
    m_importPool.setMaxThreadCount(1);
}

BibleModule::~BibleModule() {
    shutdown();
}

QString BibleModule::moduleId() const {
    return QStringLiteral("bible");
}

int BibleModule::rowCount(const QModelIndex& parent) const {
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant BibleModule::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_rows.size()) {
        return {};
    }
    const QByteArray name = roleNames().value(role);
    return name.isEmpty()
        ? QVariant{} : m_rows.at(index.row()).value(QString::fromLatin1(name));
}

QHash<int, QByteArray> BibleModule::roleNames() const {
    static const QHash<int, QByteArray> roles{
        {TranslationIdRole, "translationId"},
        {BookOrderRole, "bookOrder"},
        {BookNameRole, "bookName"},
        {TestamentRole, "testament"},
        {ChapterRole, "chapter"},
        {VerseRoleNumber, "verse"},
        {TextRole, "text"},
        {ReferenceRole, "reference"}
    };
    return roles;
}

QVariantList BibleModule::translations() const {
    return m_translations;
}

QStringList BibleModule::localDefaultFiles() const {
    QStringList roots{
        QCoreApplication::applicationDirPath(),
        QDir::currentPath()
    };
    roots.removeDuplicates();
    for (const QString& root : roots) {
        QDir directory(root);
        for (int level = 0; level < 6; ++level) {
            const QDir bibleDirectory(directory.filePath(QStringLiteral("BIBLE")));
            if (bibleDirectory.exists()) {
                QStringList files;
                const QFileInfoList entries = bibleDirectory.entryInfoList(
                    {QStringLiteral("*.json")},
                    QDir::Files | QDir::Readable,
                    QDir::Name | QDir::IgnoreCase);
                for (const QFileInfo& entry : entries) {
                    files.append(entry.absoluteFilePath());
                }
                if (!files.isEmpty()) {
                    return files;
                }
            }
            if (!directory.cdUp()) {
                break;
            }
        }
    }
    return {};
}

bool BibleModule::importMissingLocalTranslations() {
    if (!m_database || m_importing) {
        reportError(QStringLiteral("Default Bible versions cannot be imported right now."));
        return false;
    }

    const QStringList defaults = localDefaultFiles();
    if (defaults.isEmpty()) {
        reportError(QStringLiteral("No local default Bible JSON files were found."));
        return false;
    }

    QStringList knownIds;
    for (const QVariant& translation : m_translations) {
        knownIds.append(translation.toMap().value(QStringLiteral("id")).toString());
    }

    QStringList missingFiles;
    for (const QString& path : defaults) {
        const LocalTranslationIdentity identity = localTranslationIdentity(path);
        if (identity.id.isEmpty()) {
            reportError(QStringLiteral(
                "A default Bible JSON filename does not identify its version."));
            return false;
        }
        if (knownIds.contains(identity.id))
            continue;
        knownIds.append(identity.id);
        missingFiles.append(path);
    }
    if (missingFiles.isEmpty()) {
        setStatusMessage(QStringLiteral("Default Bible versions are already loaded."));
        return true;
    }
    return importLocalTranslations(missingFiles, true);
}

QString BibleModule::selectedTranslationId() const {
    return m_selectedTranslationId;
}

QString BibleModule::selectedTranslationName() const {
    return m_selectedTranslationName;
}

QString BibleModule::testamentFilter() const {
    return m_testamentFilter;
}

QVariantList BibleModule::books() const {
    return booksForTestament(m_testamentFilter);
}

int BibleModule::selectedBookOrder() const {
    return m_selectedBookOrder;
}

QString BibleModule::selectedBookName() const {
    return m_selectedBookName;
}

QString BibleModule::selectedTestament() const {
    return m_selectedTestament;
}

QVariantList BibleModule::chapters() const {
    QVariantList result;
    if (!m_database || m_selectedTranslationId.isEmpty() || m_selectedBookOrder < 1) {
        return result;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT chapter_count FROM bible_books WHERE translation_id=?1 "
            "AND book_order=?2;", -1, &statement, nullptr) != SQLITE_OK) {
        return result;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    if (sqlite3_step(statement) == SQLITE_ROW) {
        const int count = sqlite3_column_int(statement, 0);
        for (int chapter = 1; chapter <= count; ++chapter) {
            result.append(chapter);
        }
    }
    sqlite3_finalize(statement);
    return result;
}

int BibleModule::selectedChapter() const {
    return m_selectedChapter;
}

int BibleModule::verseCount() const {
    return m_verseCount;
}

int BibleModule::resultCount() const {
    return m_resultCount;
}

int BibleModule::selectedStartVerse() const {
    return m_selectedStartVerse;
}

int BibleModule::selectedEndVerse() const {
    return m_selectedEndVerse;
}

QString BibleModule::preparedText() const {
    return m_preparedText;
}

QString BibleModule::preparedReference() const {
    return m_preparedReference;
}

QString BibleModule::searchError() const {
    return m_searchError;
}

bool BibleModule::importing() const {
    return m_importing;
}

QString BibleModule::statusMessage() const {
    return m_statusMessage;
}

QStringList BibleModule::collections() const {
    return m_collections;
}

QVariantList BibleModule::favorites() const {
    return passagesFromQuery(
        "SELECT f.translation_id,f.book_order,b.name,b.testament,f.chapter,"
        "f.start_verse AS verse,f.end_verse,group_concat(v.text,' ') AS text "
        "FROM bible_favorites f JOIN bible_books b ON b.translation_id=f.translation_id "
        "AND b.book_order=f.book_order JOIN bible_verses v "
        "ON v.translation_id=f.translation_id AND v.book_order=f.book_order "
        "AND v.chapter=f.chapter AND v.verse BETWEEN f.start_verse AND f.end_verse "
        "GROUP BY f.translation_id,f.book_order,b.name,b.testament,f.chapter,"
        "f.start_verse,f.end_verse ORDER BY f.created_at DESC LIMIT ?1;");
}

QVariantList BibleModule::recent() const {
    return passagesFromQuery(
        "SELECT r.translation_id,r.book_order,b.name,b.testament,r.chapter,"
        "r.start_verse AS verse,r.end_verse,group_concat(v.text,' ') AS text "
        "FROM bible_recent r JOIN bible_books b ON b.translation_id=r.translation_id "
        "AND b.book_order=r.book_order JOIN bible_verses v "
        "ON v.translation_id=r.translation_id AND v.book_order=r.book_order "
        "AND v.chapter=r.chapter AND v.verse BETWEEN r.start_verse AND r.end_verse "
        "GROUP BY r.translation_id,r.book_order,b.name,b.testament,r.chapter,"
        "r.start_verse,r.end_verse ORDER BY r.last_used_at DESC LIMIT ?1;", 30);
}

bool BibleModule::initialize(QString* errorMessage) {
    if (m_database) {
        return true;
    }
    m_acceptImports.store(true);
    if (m_databasePath.isEmpty()) {
        const QString message = QStringLiteral("Bible database path is empty.");
        if (errorMessage) {
            *errorMessage = message;
        }
        reportError(message);
        return false;
    }
    const QByteArray path = QFile::encodeName(m_databasePath);
    if (sqlite3_open_v2(path.constData(), &m_database,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
            nullptr) != SQLITE_OK) {
        const QString message = QStringLiteral("Could not open Bible database: %1")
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
    sqlite3_busy_timeout(m_database, 10000);
    const char* schema =
        "PRAGMA foreign_keys=ON;"
        "CREATE TABLE IF NOT EXISTS bible_translations("
        " translation_id TEXT PRIMARY KEY NOT NULL,name TEXT NOT NULL,"
        " language TEXT NOT NULL,license TEXT NOT NULL,license_url TEXT NOT NULL,"
        " copyright_notice TEXT NOT NULL,imported_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);"
        "CREATE TABLE IF NOT EXISTS bible_books("
        " translation_id TEXT NOT NULL REFERENCES bible_translations(translation_id) "
        " ON DELETE CASCADE,book_order INTEGER NOT NULL,name TEXT NOT NULL,"
        " abbreviation TEXT NOT NULL,testament TEXT NOT NULL,chapter_count INTEGER NOT NULL,"
        " PRIMARY KEY(translation_id,book_order),UNIQUE(translation_id,name));"
        "CREATE TABLE IF NOT EXISTS bible_verses("
        " translation_id TEXT NOT NULL,book_order INTEGER NOT NULL,chapter INTEGER NOT NULL,"
        " verse INTEGER NOT NULL,text TEXT NOT NULL,"
        " PRIMARY KEY(translation_id,book_order,chapter,verse),"
        " FOREIGN KEY(translation_id,book_order) REFERENCES bible_books(translation_id,book_order) "
        " ON DELETE CASCADE);"
        "CREATE INDEX IF NOT EXISTS bible_verses_text_idx ON bible_verses(translation_id);"
        "CREATE TABLE IF NOT EXISTS bible_favorites("
        " translation_id TEXT NOT NULL,book_order INTEGER NOT NULL,chapter INTEGER NOT NULL,"
        " start_verse INTEGER NOT NULL,end_verse INTEGER NOT NULL,"
        " created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        " PRIMARY KEY(translation_id,book_order,chapter,start_verse,end_verse),"
        " FOREIGN KEY(translation_id,book_order) REFERENCES bible_books(translation_id,book_order) "
        " ON DELETE CASCADE);"
        "CREATE TABLE IF NOT EXISTS bible_collections("
        " name TEXT PRIMARY KEY NOT NULL,created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);"
        "CREATE TABLE IF NOT EXISTS bible_collection_passages("
        " collection_name TEXT NOT NULL REFERENCES bible_collections(name) ON DELETE CASCADE,"
        " translation_id TEXT NOT NULL,book_order INTEGER NOT NULL,chapter INTEGER NOT NULL,"
        " start_verse INTEGER NOT NULL,end_verse INTEGER NOT NULL,position INTEGER NOT NULL,"
        " PRIMARY KEY(collection_name,translation_id,book_order,chapter,start_verse,end_verse),"
        " FOREIGN KEY(translation_id,book_order) REFERENCES bible_books(translation_id,book_order) "
        " ON DELETE CASCADE);"
        "CREATE TABLE IF NOT EXISTS bible_recent("
        " translation_id TEXT NOT NULL,book_order INTEGER NOT NULL,chapter INTEGER NOT NULL,"
        " start_verse INTEGER NOT NULL,end_verse INTEGER NOT NULL,"
        " last_used_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,"
        " PRIMARY KEY(translation_id,book_order,chapter,start_verse,end_verse),"
        " FOREIGN KEY(translation_id,book_order) REFERENCES bible_books(translation_id,book_order) "
        " ON DELETE CASCADE);";
    if (!executeSql(m_database, schema, errorMessage)) {
        if (errorMessage && errorMessage->isEmpty()) {
            *errorMessage = sqliteError(m_database);
        }
        reportError(QStringLiteral("Could not initialize Bible database: %1")
                        .arg(errorMessage ? *errorMessage : sqliteError(m_database)));
        sqlite3_close(m_database);
        m_database = nullptr;
        return false;
    }
    if (!reloadTranslations(errorMessage) || !reloadBooks(errorMessage)) {
        shutdown();
        return false;
    }
    setStatusMessage(QStringLiteral(
        "Bible library ready. Import a licensed translation dataset to begin."));
    return true;
}

void BibleModule::shutdown() noexcept {
    m_acceptImports.store(false);
    m_importPool.clear();
    m_importPool.waitForDone();
    if (m_database) {
        sqlite3_close(m_database);
        m_database = nullptr;
    }
    m_importing = false;
    emit importingChanged();
}

QVariantList BibleModule::search(const QString& query,
                                 QString* errorMessage) const {
    if (!m_database || query.trimmed().isEmpty()) {
        return {};
    }
    const QString trimmed = query.trimmed();
    const QRegularExpression referencePattern(
        QStringLiteral(
            "^(.+?)\\s+(\\d+)(?:(?:\\s*:\\s*|\\s+)(\\d+)"
            "(?:\\s*-\\s*(\\d+))?)?$"));
    const auto match = referencePattern.match(trimmed);
    if (match.hasMatch()) {
        const QVariantList matchingBooks = findBooks(match.captured(1).trimmed());
        if (matchingBooks.isEmpty()) {
            return {};
        }
        const QVariantMap book = matchingBooks.first().toMap();
        const int bookOrder = book.value(QStringLiteral("bookOrder")).toInt();
        const int chapterCount = book.value(QStringLiteral("chapterCount")).toInt();
        const int chapter = match.captured(2).toInt();
        if (chapter < 1 || chapter > chapterCount) {
            return {};
        }
        int firstVerse = match.captured(3).isEmpty()
            ? 1 : match.captured(3).toInt();
        int lastVerse = match.captured(4).isEmpty()
            ? firstVerse : match.captured(4).toInt();
        if (match.captured(3).isEmpty()) {
            lastVerse = INT_MAX;
        }
        sqlite3_stmt* verseStatement = nullptr;
        const char* verseQuery =
            "SELECT v.translation_id,v.book_order,b.name,b.testament,v.chapter,"
            "v.verse,v.text FROM bible_verses v JOIN bible_books b "
            "ON b.translation_id=v.translation_id AND b.book_order=v.book_order "
            "WHERE v.translation_id=?1 AND v.book_order=?2 AND v.chapter=?3 "
            "AND v.verse BETWEEN ?4 AND ?5 ORDER BY v.verse;";
        if (sqlite3_prepare_v2(m_database, verseQuery, -1, &verseStatement,
                               nullptr) != SQLITE_OK) {
            if (errorMessage) {
                *errorMessage = sqliteError(m_database);
            }
            return {};
        }
        bindText(verseStatement, 1, m_selectedTranslationId);
        sqlite3_bind_int(verseStatement, 2, bookOrder);
        sqlite3_bind_int(verseStatement, 3, chapter);
        sqlite3_bind_int(verseStatement, 4, firstVerse);
        sqlite3_bind_int(verseStatement, 5, lastVerse);
        QVariantList result;
        while (sqlite3_step(verseStatement) == SQLITE_ROW) {
            result.append(rowFromStatement(verseStatement));
        }
        sqlite3_finalize(verseStatement);
        return result;
    }

    const QString pattern = escapedLikePattern(trimmed);
    sqlite3_stmt* statement = nullptr;
    const char* textSearchQuery =
        "SELECT v.translation_id,v.book_order,b.name,b.testament,v.chapter,"
        "v.verse,v.text FROM bible_verses v JOIN bible_books b "
        "ON b.translation_id=v.translation_id AND b.book_order=v.book_order "
        "WHERE v.translation_id=?1 AND v.text LIKE ?2 ESCAPE '\\' "
        "ORDER BY v.book_order,v.chapter,v.verse LIMIT 100;";
    if (sqlite3_prepare_v2(m_database, textSearchQuery, -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return {};
    }
    bindText(statement, 1, m_selectedTranslationId);
    bindText(statement, 2, pattern);
    QVariantList result;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(rowFromStatement(statement));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantList BibleModule::booksForTestament(const QString& testament) const {
    QVariantList result;
    if (!m_database || m_selectedTranslationId.isEmpty()) {
        return result;
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT book_order,name,abbreviation,testament,chapter_count "
        "FROM bible_books WHERE translation_id=?1 "
        "AND (?2='All' OR testament=?2) ORDER BY book_order;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        return result;
    }
    bindText(statement, 1, m_selectedTranslationId);
    bindText(statement, 2, testament);
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(QVariantMap{
            {QStringLiteral("bookOrder"), sqlite3_column_int(statement, 0)},
            {QStringLiteral("name"), QString::fromUtf8(
                 reinterpret_cast<const char*>(sqlite3_column_text(statement, 1)))},
            {QStringLiteral("abbreviation"), QString::fromUtf8(
                 reinterpret_cast<const char*>(sqlite3_column_text(statement, 2)))},
            {QStringLiteral("testament"), QString::fromUtf8(
                 reinterpret_cast<const char*>(sqlite3_column_text(statement, 3)))},
            {QStringLiteral("chapterCount"), sqlite3_column_int(statement, 4)}
        });
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantList BibleModule::findBooks(const QString& query) const {
    const QString normalizedQuery = normalizedBookName(query);
    if (normalizedQuery.isEmpty() || m_selectedTranslationId.isEmpty()) {
        return {};
    }

    struct Match {
        int score;
        QVariantMap book;
    };
    QVector<Match> matches;
    for (const QVariant& value : booksForTestament(QStringLiteral("All"))) {
        const QVariantMap book = value.toMap();
        const int score = bookMatchScore(
            normalizedQuery,
            book.value(QStringLiteral("name")).toString(),
            book.value(QStringLiteral("abbreviation")).toString());
        if (score >= 0) {
            matches.append({score, book});
        }
    }
    std::stable_sort(matches.begin(), matches.end(),
                     [](const Match& left, const Match& right) {
        return left.score < right.score;
    });

    QVariantList result;
    constexpr qsizetype maximumResults = 16;
    const qsizetype count = std::min(matches.size(), maximumResults);
    result.reserve(count);
    for (qsizetype index = 0; index < count; ++index) {
        result.append(matches.at(index).book);
    }
    return result;
}

void BibleModule::selectTranslation(const QString& translationId) {
    if (translationId == m_selectedTranslationId) {
        return;
    }
    bool found = false;
    for (const QVariant& value : m_translations) {
        const QVariantMap translation = value.toMap();
        if (translation.value(QStringLiteral("id")).toString() == translationId) {
            m_selectedTranslationName =
                translation.value(QStringLiteral("name")).toString();
            found = true;
            break;
        }
    }
    if (!found) {
        reportError(QStringLiteral("Choose an available Bible translation."));
        return;
    }
    m_selectedTranslationId = translationId;
    m_selectedBookOrder = 0;
    m_selectedChapter = 0;
    m_selectedBookName.clear();
    m_selectedTestament.clear();
    m_selectedStartVerse = 0;
    m_selectedEndVerse = 0;
    m_preparedText.clear();
    m_preparedReference.clear();
    if (!reloadBooks()) {
        reportError(QStringLiteral("Could not load books for this translation."));
        return;
    }
    const QVariantList availableBooks = books();
    if (!availableBooks.isEmpty()) {
        selectBook(availableBooks.first().toMap()
                       .value(QStringLiteral("bookOrder")).toInt());
    }
    emit selectionChanged();
    emit passageChanged();
    setSearchError({});
}

void BibleModule::selectBook(int bookOrder) {
    if (!m_database || m_selectedTranslationId.isEmpty()) {
        return;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "SELECT name,testament,chapter_count FROM bible_books "
            "WHERE translation_id=?1 AND book_order=?2;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not load the selected Bible book."));
        return;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, bookOrder);
    if (sqlite3_step(statement) != SQLITE_ROW) {
        sqlite3_finalize(statement);
        reportError(QStringLiteral("The selected Bible book is unavailable."));
        return;
    }
    m_selectedBookOrder = bookOrder;
    m_selectedBookName = QString::fromUtf8(
        reinterpret_cast<const char*>(sqlite3_column_text(statement, 0)));
    m_selectedTestament = QString::fromUtf8(
        reinterpret_cast<const char*>(sqlite3_column_text(statement, 1)));
    const int count = sqlite3_column_int(statement, 2);
    sqlite3_finalize(statement);
    m_selectedChapter = qBound(1, m_selectedChapter, count);
    if (m_selectedChapter == 0) {
        m_selectedChapter = 1;
    }
    m_searchMode = false;
    m_selectedStartVerse = 0;
    m_selectedEndVerse = 0;
    m_preparedText.clear();
    m_preparedReference.clear();
    loadChapter();
    emit selectionChanged();
    emit passageChanged();
    setSearchError({});
}

void BibleModule::selectChapter(int chapter) {
    const QVariantList chapterList = chapters();
    if (!chapterList.contains(chapter)) {
        reportError(QStringLiteral("Choose a chapter in the selected book."));
        return;
    }
    if (m_selectedChapter == chapter && !m_searchMode) {
        return;
    }
    m_selectedChapter = chapter;
    m_searchMode = false;
    m_selectedStartVerse = 0;
    m_selectedEndVerse = 0;
    m_preparedText.clear();
    m_preparedReference.clear();
    loadChapter();
    emit selectionChanged();
    emit passageChanged();
    setSearchError({});
}

bool BibleModule::searchText(const QString& query) {
    if (!m_database || m_selectedTranslationId.isEmpty()) {
        setSearchError(QStringLiteral("Import or select a Bible translation first."));
        return false;
    }
    if (query.trimmed().isEmpty()) {
        m_searchMode = false;
        setSearchError({});
        return loadChapter();
    }
    const QString pattern = escapedLikePattern(query.trimmed());
    sqlite3_stmt* statement = nullptr;
    const char* sql =
        "SELECT v.translation_id,v.book_order,b.name,b.testament,v.chapter,"
        "v.verse,v.text FROM bible_verses v JOIN bible_books b "
        "ON b.translation_id=v.translation_id AND b.book_order=v.book_order "
        "WHERE v.translation_id=?1 AND v.text LIKE ?2 ESCAPE '\\' "
        "ORDER BY v.book_order,v.chapter,v.verse LIMIT 100;";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        setSearchError(QStringLiteral("Could not search Bible text: %1")
                           .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    bindText(statement, 2, pattern);
    QVariantList found;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        found.append(rowFromStatement(statement));
    }
    sqlite3_finalize(statement);
    if (found.isEmpty()) {
        m_searchMode = true;
        setSearchError(QStringLiteral("No matching verses found."));
        return setSearchRows({});
    }
    QVector<QVariantMap> rows;
    rows.reserve(found.size());
    for (const QVariant& value : found) {
        rows.append(value.toMap());
    }
    m_searchMode = true;
    setSearchError({});
    return setSearchRows(std::move(rows));
}

bool BibleModule::searchReference(const QString& reference) {
    static const QRegularExpression referencePattern(
        QStringLiteral(
            "^(.+?)\\s+(\\d+)(?:(?:\\s*:\\s*|\\s+)(\\d+)"
            "(?:\\s*-\\s*(\\d+))?)?$"));
    if (!referencePattern.match(reference.trimmed()).hasMatch()) {
        setSearchError(QStringLiteral(
            "Enter a reference such as John 3:16, Jn 3 16, or John 3:16-18."));
        return setSearchRows({});
    }
    const QVariantList found = search(reference, nullptr);
    if (found.isEmpty()) {
        m_searchMode = true;
        setSearchError(QStringLiteral(
            "No matching reference found. Use a book, chapter, and optional verse range."));
        return setSearchRows({});
    }
    QVector<QVariantMap> rows;
    rows.reserve(found.size());
    for (const QVariant& value : found) {
        rows.append(value.toMap());
    }
    m_searchMode = true;
    setSearchError({});
    return setSearchRows(std::move(rows));
}

bool BibleModule::selectSearchResult(int row) {
    if (row < 0 || row >= m_rows.size()) {
        return false;
    }
    const QVariantMap found = m_rows.at(row);
    selectTranslation(found.value(QStringLiteral("translationId")).toString());
    selectBook(found.value(QStringLiteral("bookOrder")).toInt());
    selectChapter(found.value(QStringLiteral("chapter")).toInt());
    return preparePassage(found.value(QStringLiteral("verse")).toInt(),
                          found.value(QStringLiteral("verse")).toInt());
}

bool BibleModule::preparePassage(int firstVerse, int lastVerse) {
    QString text;
    QString reference;
    QString error;
    if (!queryPassage(firstVerse, lastVerse, &text, &reference, &error)) {
        setSearchError(error);
        return false;
    }
    m_selectedStartVerse = firstVerse;
    m_selectedEndVerse = lastVerse;
    m_preparedText = text;
    m_preparedReference = reference;
    emit passageChanged();
    setSearchError({});
    return true;
}

bool BibleModule::openPassage(const QString& translationId, int bookOrder,
                              int chapter, int firstVerse, int lastVerse) {
    selectTranslation(translationId);
    if (m_selectedTranslationId != translationId) {
        return false;
    }
    selectBook(bookOrder);
    if (m_selectedBookOrder != bookOrder) {
        return false;
    }
    selectChapter(chapter);
    return preparePassage(firstVerse, lastVerse);
}

bool BibleModule::moveVerse(int direction) {
    if (direction != -1 && direction != 1) {
        return false;
    }
    const int first = m_selectedStartVerse > 0 ? m_selectedStartVerse : 1;
    const int next = first + direction;
    if (next >= 1 && next <= m_verseCount) {
        return preparePassage(next, next);
    }

    const QVariantList availableBooks = booksForTestament(QStringLiteral("All"));
    int bookOrder = m_selectedBookOrder;
    int chapter = m_selectedChapter;
    if (next < 1) {
        if (chapter > 1) {
            --chapter;
        } else if (bookOrder > 1) {
            --bookOrder;
            const QVariantMap priorBook = availableBooks.at(bookOrder - 1).toMap();
            chapter = priorBook.value(QStringLiteral("chapterCount")).toInt();
        } else {
            return false;
        }
        selectBook(bookOrder);
        selectChapter(chapter);
        return preparePassage(verseCount(), verseCount());
    }

    const QVariantMap currentBook = availableBooks.at(bookOrder - 1).toMap();
    if (chapter < currentBook.value(QStringLiteral("chapterCount")).toInt()) {
        ++chapter;
    } else if (bookOrder < availableBooks.size()) {
        ++bookOrder;
        chapter = 1;
    } else {
        return false;
    }
    selectBook(bookOrder);
    selectChapter(chapter);
    return preparePassage(1, 1);
}

bool BibleModule::movePassage(int direction) {
    if (direction != -1 && direction != 1) {
        return false;
    }
    if (m_selectedBookOrder < 1 || m_selectedChapter < 1) {
        return false;
    }
    const QVariantList availableBooks = booksForTestament(QStringLiteral("All"));
    if (availableBooks.isEmpty()) {
        return false;
    }
    int bookOrder = m_selectedBookOrder;
    int chapter = m_selectedChapter + direction;
    const QVariantMap book = availableBooks.at(bookOrder - 1).toMap();
    const int chaptersInBook =
        book.value(QStringLiteral("chapterCount")).toInt();
    if (chapter < 1) {
        if (bookOrder == 1) {
            return false;
        }
        --bookOrder;
        chapter = availableBooks.at(bookOrder - 1).toMap()
                      .value(QStringLiteral("chapterCount")).toInt();
    } else if (chapter > chaptersInBook) {
        if (bookOrder >= availableBooks.size()) {
            return false;
        }
        ++bookOrder;
        chapter = 1;
    }
    const int span = m_selectedStartVerse > 0
        ? m_selectedEndVerse - m_selectedStartVerse + 1 : 1;
    selectBook(bookOrder);
    selectChapter(chapter);
    return preparePassage(1, qMin(span, m_verseCount));
}

void BibleModule::clearPreparedPassage() {
    m_selectedStartVerse = 0;
    m_selectedEndVerse = 0;
    m_preparedText.clear();
    m_preparedReference.clear();
    emit passageChanged();
}

bool BibleModule::toggleFavorite() {
    if (m_selectedStartVerse < 1 || m_selectedEndVerse < m_selectedStartVerse) {
        reportError(QStringLiteral("Prepare a scripture passage before saving it."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    const char* exists =
        "SELECT 1 FROM bible_favorites WHERE translation_id=?1 AND book_order=?2 "
        "AND chapter=?3 AND start_verse=?4 AND end_verse=?5;";
    if (sqlite3_prepare_v2(m_database, exists, -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not check saved scriptures: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    sqlite3_bind_int(statement, 3, m_selectedChapter);
    sqlite3_bind_int(statement, 4, m_selectedStartVerse);
    sqlite3_bind_int(statement, 5, m_selectedEndVerse);
    const bool existsAlready = sqlite3_step(statement) == SQLITE_ROW;
    sqlite3_finalize(statement);
    const char* sql = existsAlready
        ? "DELETE FROM bible_favorites WHERE translation_id=?1 AND book_order=?2 "
          "AND chapter=?3 AND start_verse=?4 AND end_verse=?5;"
        : "INSERT INTO bible_favorites(translation_id,book_order,chapter,start_verse,end_verse) "
          "VALUES(?1,?2,?3,?4,?5);";
    if (sqlite3_prepare_v2(m_database, sql, -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not update saved scriptures: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    sqlite3_bind_int(statement, 3, m_selectedChapter);
    sqlite3_bind_int(statement, 4, m_selectedStartVerse);
    sqlite3_bind_int(statement, 5, m_selectedEndVerse);
    const bool saved = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!saved) {
        reportError(QStringLiteral("Could not update saved scriptures: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    emit savedPassagesChanged();
    return true;
}

bool BibleModule::createCollection(const QString& name) {
    const QString cleanName = name.trimmed();
    if (cleanName.isEmpty() || cleanName.size() > 100) {
        reportError(QStringLiteral("Collection names must be 1 to 100 characters."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "INSERT INTO bible_collections(name) VALUES(?1);",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not create scripture collection: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, cleanName);
    const bool created = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!created) {
        reportError(QStringLiteral("A scripture collection with that name already exists."));
        return false;
    }
    m_collections.append(cleanName);
    m_collections.sort(Qt::CaseInsensitive);
    emit collectionsChanged();
    return true;
}

bool BibleModule::removeCollection(const QString& name) {
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "DELETE FROM bible_collections WHERE name=?1;", -1,
            &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not remove scripture collection: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, name);
    const bool removed = sqlite3_step(statement) == SQLITE_DONE
        && sqlite3_changes(m_database) == 1;
    sqlite3_finalize(statement);
    if (!removed) {
        reportError(QStringLiteral("The scripture collection was not found."));
        return false;
    }
    m_collections.removeAll(name);
    emit collectionsChanged();
    emit savedPassagesChanged();
    return true;
}

bool BibleModule::addPreparedToCollection(const QString& name) {
    if (m_selectedStartVerse < 1 || m_selectedEndVerse < m_selectedStartVerse) {
        reportError(QStringLiteral("Prepare a scripture passage before adding it to a collection."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database,
            "INSERT INTO bible_collection_passages(collection_name,translation_id,"
            "book_order,chapter,start_verse,end_verse,position) "
            "SELECT ?1,?2,?3,?4,?5,?6,COALESCE(MAX(position),-1)+1 "
            "FROM bible_collection_passages WHERE collection_name=?1;",
            -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not add passage to collection: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, name);
    bindText(statement, 2, m_selectedTranslationId);
    sqlite3_bind_int(statement, 3, m_selectedBookOrder);
    sqlite3_bind_int(statement, 4, m_selectedChapter);
    sqlite3_bind_int(statement, 5, m_selectedStartVerse);
    sqlite3_bind_int(statement, 6, m_selectedEndVerse);
    const bool added = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!added) {
        reportError(QStringLiteral(
            "Could not add passage; confirm the collection exists and the passage is not already included."));
        return false;
    }
    emit savedPassagesChanged();
    return true;
}

QVariantList BibleModule::collectionItems(const QString& name) const {
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT p.translation_id,p.book_order,b.name,b.testament,p.chapter,"
        "p.start_verse AS verse,p.end_verse,group_concat(v.text,' ') AS text "
        "FROM bible_collection_passages p JOIN bible_books b "
        "ON b.translation_id=p.translation_id AND b.book_order=p.book_order "
        "JOIN bible_verses v ON v.translation_id=p.translation_id "
        "AND v.book_order=p.book_order AND v.chapter=p.chapter "
        "AND v.verse BETWEEN p.start_verse AND p.end_verse "
        "WHERE p.collection_name=?1 GROUP BY p.translation_id,p.book_order,"
        "b.name,b.testament,p.chapter,p.start_verse,p.end_verse ORDER BY p.position;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        return {};
    }
    bindText(statement, 1, name);
    QVariantList result;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(rowFromStatement(statement));
    }
    sqlite3_finalize(statement);
    return result;
}

bool BibleModule::markRecentlyUsed() {
    if (m_selectedStartVerse < 1 || m_selectedEndVerse < m_selectedStartVerse) {
        reportError(QStringLiteral("Prepare a scripture passage before presenting it."));
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "INSERT INTO bible_recent(translation_id,book_order,chapter,start_verse,end_verse) "
        "VALUES(?1,?2,?3,?4,?5) ON CONFLICT(translation_id,book_order,chapter,"
        "start_verse,end_verse) DO UPDATE SET last_used_at=CURRENT_TIMESTAMP;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        reportError(QStringLiteral("Could not update recent scriptures: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    sqlite3_bind_int(statement, 3, m_selectedChapter);
    sqlite3_bind_int(statement, 4, m_selectedStartVerse);
    sqlite3_bind_int(statement, 5, m_selectedEndVerse);
    const bool saved = sqlite3_step(statement) == SQLITE_DONE;
    sqlite3_finalize(statement);
    if (!saved) {
        reportError(QStringLiteral("Could not update recent scriptures: %1")
                        .arg(sqliteError(m_database)));
        return false;
    }
    emit savedPassagesChanged();
    return true;
}

QVariantList BibleModule::visualBackgrounds() const {
    QVariantList result;
    if (!m_database) {
        return result;
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT media_id,display_name,media_type,thumbnail_path FROM media_assets "
        "WHERE media_type IN ('image','video') ORDER BY display_name COLLATE NOCASE;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        return result;
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        const auto text = [statement](int column) {
            const auto* value = reinterpret_cast<const char*>(
                sqlite3_column_text(statement, column));
            return value ? QString::fromUtf8(value) : QString();
        };
        result.append(QVariantMap{
            {QStringLiteral("mediaId"), text(0)},
            {QStringLiteral("displayName"), text(1)},
            {QStringLiteral("mediaType"), text(2)},
            {QStringLiteral("thumbnailPath"), text(3)}
        });
    }
    sqlite3_finalize(statement);
    return result;
}

void BibleModule::setTestamentFilter(const QString& testament) {
    if (testament != QStringLiteral("All")
        && testament != QStringLiteral("Old Testament")
        && testament != QStringLiteral("New Testament")) {
        reportError(QStringLiteral("Choose a valid testament filter."));
        return;
    }
    if (m_testamentFilter == testament) {
        return;
    }
    m_testamentFilter = testament;
    const QVariantList filteredBooks = books();
    const bool selectedBookIsVisible = std::any_of(
        filteredBooks.cbegin(), filteredBooks.cend(),
        [this](const QVariant& value) {
            return value.toMap().value(QStringLiteral("bookOrder")).toInt()
                == m_selectedBookOrder;
        });
    if (!filteredBooks.isEmpty() && !selectedBookIsVisible) {
        const QVariantMap first = filteredBooks.first().toMap();
        selectBook(first.value(QStringLiteral("bookOrder")).toInt());
    }
    emit selectionChanged();
}

bool BibleModule::reloadTranslations(QString* errorMessage) {
    if (!m_database) {
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT translation_id,name,language,license,license_url,copyright_notice "
        "FROM bible_translations ORDER BY name COLLATE NOCASE;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return false;
    }
    QVariantList found;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        const auto text = [statement](int column) {
            const auto* value = reinterpret_cast<const char*>(
                sqlite3_column_text(statement, column));
            return value ? QString::fromUtf8(value) : QString();
        };
        found.append(QVariantMap{
            {QStringLiteral("id"), text(0)},
            {QStringLiteral("name"), text(1)},
            {QStringLiteral("language"), text(2)},
            {QStringLiteral("license"), text(3)},
            {QStringLiteral("licenseUrl"), text(4)},
            {QStringLiteral("copyrightNotice"), text(5)}
        });
    }
    sqlite3_finalize(statement);
    m_translations = std::move(found);
    emit translationsChanged();
    return true;
}

bool BibleModule::reloadBooks(QString* errorMessage) {
    m_collections.clear();
    sqlite3_stmt* statement = nullptr;
    if (!m_database || sqlite3_prepare_v2(m_database,
            "SELECT name FROM bible_collections ORDER BY name COLLATE NOCASE;",
            -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return false;
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        m_collections.append(QString::fromUtf8(
            reinterpret_cast<const char*>(sqlite3_column_text(statement, 0))));
    }
    sqlite3_finalize(statement);
    emit collectionsChanged();

    if (m_selectedTranslationId.isEmpty()) {
        if (m_translations.isEmpty()) {
            beginResetModel();
            m_rows.clear();
            endResetModel();
            m_verseCount = 0;
            emit verseCountChanged();
            return true;
        }
        QVariantMap defaultTranslation = m_translations.first().toMap();
        for (const QVariant& value : m_translations) {
            const QVariantMap translation = value.toMap();
            const QString id = translation.value(QStringLiteral("id")).toString();
            const QString name = translation.value(QStringLiteral("name")).toString();
            if (id.compare(QStringLiteral("LOCAL-KJV"), Qt::CaseInsensitive) == 0
                || id.compare(QStringLiteral("KJV"), Qt::CaseInsensitive) == 0
                || name.compare(QStringLiteral("KJV"), Qt::CaseInsensitive) == 0
                || name.contains(QStringLiteral("King James"), Qt::CaseInsensitive)) {
                defaultTranslation = translation;
                break;
            }
        }
        m_selectedTranslationId =
            defaultTranslation.value(QStringLiteral("id")).toString();
        m_selectedTranslationName =
            defaultTranslation.value(QStringLiteral("name")).toString();
        emit selectionChanged();
    }
    const QVariantList available = books();
    if (available.isEmpty()) {
        m_selectedBookOrder = 0;
        m_selectedBookName.clear();
        m_selectedTestament.clear();
        m_selectedChapter = 0;
        return loadChapter(errorMessage);
    }
    if (m_selectedBookOrder == 0) {
        selectBook(available.first().toMap()
                       .value(QStringLiteral("bookOrder")).toInt());
    }
    return true;
}

bool BibleModule::loadChapter(QString* errorMessage) {
    if (!m_database || m_selectedTranslationId.isEmpty()
        || m_selectedBookOrder < 1 || m_selectedChapter < 1) {
        return setRows({});
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT v.translation_id,v.book_order,b.name,b.testament,v.chapter,"
        "v.verse,v.text FROM bible_verses v JOIN bible_books b "
        "ON b.translation_id=v.translation_id AND b.book_order=v.book_order "
        "WHERE v.translation_id=?1 AND v.book_order=?2 AND v.chapter=?3 "
        "ORDER BY v.verse;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    sqlite3_bind_int(statement, 3, m_selectedChapter);
    QVector<QVariantMap> rows;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        rows.append(rowFromStatement(statement));
    }
    sqlite3_finalize(statement);
    return setRows(std::move(rows));
}

bool BibleModule::setRows(QVector<QVariantMap> rows) {
    const int previousCount = m_verseCount;
    const int previousResultCount = m_resultCount;
    beginResetModel();
    m_rows = std::move(rows);
    endResetModel();
    m_verseCount = m_rows.size();
    m_resultCount = m_rows.size();
    if (previousCount != m_verseCount) {
        emit verseCountChanged();
    }
    if (previousResultCount != m_resultCount) {
        emit resultCountChanged();
    }
    return true;
}

bool BibleModule::setSearchRows(QVector<QVariantMap> rows) {
    const int previousResultCount = m_resultCount;
    beginResetModel();
    m_rows = std::move(rows);
    endResetModel();
    m_resultCount = m_rows.size();
    if (previousResultCount != m_resultCount) {
        emit resultCountChanged();
    }
    return true;
}

bool BibleModule::queryPassage(int firstVerse, int lastVerse, QString* text,
                               QString* reference, QString* errorMessage) const {
    if (firstVerse < 1 || lastVerse < firstVerse || m_selectedBookOrder < 1
        || m_selectedChapter < 1 || m_selectedTranslationId.isEmpty()) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("Select a valid verse or consecutive verse range.");
        }
        return false;
    }
    sqlite3_stmt* statement = nullptr;
    const char* query =
        "SELECT v.verse,v.text,b.name FROM bible_verses v JOIN bible_books b "
        "ON b.translation_id=v.translation_id AND b.book_order=v.book_order "
        "WHERE v.translation_id=?1 AND v.book_order=?2 AND v.chapter=?3 "
        "AND v.verse BETWEEN ?4 AND ?5 ORDER BY v.verse;";
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        if (errorMessage) {
            *errorMessage = sqliteError(m_database);
        }
        return false;
    }
    bindText(statement, 1, m_selectedTranslationId);
    sqlite3_bind_int(statement, 2, m_selectedBookOrder);
    sqlite3_bind_int(statement, 3, m_selectedChapter);
    sqlite3_bind_int(statement, 4, firstVerse);
    sqlite3_bind_int(statement, 5, lastVerse);
    QStringList segments;
    int expectedVerse = firstVerse;
    QString bookName;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        const int verse = sqlite3_column_int(statement, 0);
        if (verse != expectedVerse) {
            sqlite3_finalize(statement);
            if (errorMessage) {
                *errorMessage = QStringLiteral("The requested verse range is incomplete.");
            }
            return false;
        }
        const QString value = QString::fromUtf8(
            reinterpret_cast<const char*>(sqlite3_column_text(statement, 1)));
        bookName = QString::fromUtf8(
            reinterpret_cast<const char*>(sqlite3_column_text(statement, 2)));
        segments.append(QStringLiteral("%1 %2").arg(verse).arg(value));
        ++expectedVerse;
    }
    sqlite3_finalize(statement);
    if (segments.isEmpty() || expectedVerse - 1 != lastVerse) {
        if (errorMessage) {
            *errorMessage = QStringLiteral("The requested verse range is outside this chapter.");
        }
        return false;
    }
    *text = segments.join(QLatin1Char(' '));
    *reference = referenceString(bookName, m_selectedChapter, firstVerse, lastVerse);
    return true;
}

bool BibleModule::validateTranslationId(const QString& translationId) const {
    for (const QVariant& translation : m_translations) {
        if (translation.toMap().value(QStringLiteral("id")).toString()
            == translationId) {
            return true;
        }
    }
    return false;
}

void BibleModule::finishImport(const QString& translationId, const QString& error) {
    m_importing = false;
    emit importingChanged();
    if (!error.isEmpty()) {
        setStatusMessage(error);
        reportError(error);
        return;
    }
    QString reloadError;
    if (!reloadTranslations(&reloadError)) {
        reportError(QStringLiteral("Imported translation but could not reload the library: %1")
                        .arg(reloadError));
        return;
    }
    m_selectedTranslationId.clear();
    m_selectedTranslationName.clear();
    m_selectedBookOrder = 0;
    m_selectedChapter = 0;
    m_testamentFilter = QStringLiteral("All");
    if (!reloadBooks(&reloadError)) {
        reportError(QStringLiteral("Imported translation but could not load its books: %1")
                        .arg(reloadError));
        return;
    }
    selectTranslation(translationId);
    setStatusMessage(QStringLiteral("Bible translation imported successfully."));
}

void BibleModule::finishLocalImports(const QStringList& translationIds,
                                     const QStringList& errors) {
    m_importing = false;
    emit importingChanged();

    QString reloadError;
    if (!reloadTranslations(&reloadError)) {
        reportError(QStringLiteral("Imported Bible JSON files but could not reload the library: %1")
                        .arg(reloadError));
        return;
    }

    if (translationIds.isEmpty()) {
        reportError(QStringLiteral("No Bible JSON files were imported. %1")
                        .arg(errors.join(QStringLiteral("; "))));
        return;
    }

    QString selectedId = translationIds.contains(QStringLiteral("LOCAL-KJV"))
        ? QStringLiteral("LOCAL-KJV") : translationIds.first();
    m_selectedTranslationId.clear();
    m_selectedTranslationName.clear();
    m_selectedBookOrder = 0;
    m_selectedChapter = 0;
    m_testamentFilter = QStringLiteral("All");
    selectTranslation(selectedId);

    QString summary = QStringLiteral("Imported %1 local Bible JSON file(s).")
                          .arg(translationIds.size());
    if (!errors.isEmpty()) {
        summary += QStringLiteral(" Some files failed: %1")
                       .arg(errors.join(QStringLiteral("; ")));
        reportError(summary);
        return;
    }
    setStatusMessage(summary);
}

void BibleModule::setSearchError(const QString& message) {
    if (m_searchError == message) {
        return;
    }
    m_searchError = message;
    emit searchErrorChanged();
}

void BibleModule::setStatusMessage(const QString& message) {
    if (m_statusMessage == message) {
        return;
    }
    m_statusMessage = message;
    emit statusMessageChanged();
}

void BibleModule::reportError(const QString& message) {
    setStatusMessage(message);
    qCWarning(bibleLog).noquote() << message;
    emit errorOccurred(message);
}

QVariantList BibleModule::passagesFromQuery(const char* query, int limit) const {
    QVariantList result;
    if (!m_database) {
        return result;
    }
    sqlite3_stmt* statement = nullptr;
    if (sqlite3_prepare_v2(m_database, query, -1, &statement, nullptr) != SQLITE_OK) {
        return result;
    }
    if (limit > 0) {
        sqlite3_bind_int(statement, 1, limit);
    }
    while (sqlite3_step(statement) == SQLITE_ROW) {
        result.append(rowFromStatement(statement));
    }
    sqlite3_finalize(statement);
    return result;
}

QVariantMap BibleModule::rowFromStatement(sqlite3_stmt* statement) const {
    const auto text = [statement](int column) {
        const auto* value = reinterpret_cast<const char*>(
            sqlite3_column_text(statement, column));
        return value ? QString::fromUtf8(value) : QString();
    };
    const QString translationId = text(0);
    const int bookOrder = sqlite3_column_int(statement, 1);
    const QString bookName = text(2);
    const QString testament = text(3);
    const int chapter = sqlite3_column_int(statement, 4);
    const int verse = sqlite3_column_int(statement, 5);
    const bool hasEndVerse = sqlite3_column_count(statement) > 7;
    const int endVerse = hasEndVerse ? sqlite3_column_int(statement, 6) : verse;
    const int textColumn = hasEndVerse ? 7 : 6;
    return {
        {QStringLiteral("translationId"), translationId},
        {QStringLiteral("bookOrder"), bookOrder},
        {QStringLiteral("bookName"), bookName},
        {QStringLiteral("testament"), testament},
        {QStringLiteral("chapter"), chapter},
        {QStringLiteral("verse"), verse},
        {QStringLiteral("endVerse"), endVerse},
        {QStringLiteral("text"), text(textColumn)},
        {QStringLiteral("reference"),
         referenceString(bookName, chapter, verse, endVerse)}
    };
}

bool BibleModule::importTranslation(const QString& fileUrl) {
    if (!m_database || m_importing) {
        reportError(QStringLiteral("A Bible dataset cannot be imported right now."));
        return false;
    }
    const QUrl url(fileUrl);
    const QString path = url.isLocalFile() ? url.toLocalFile() : fileUrl;
    const QFileInfo info(path);
    if (!info.exists() || !info.isFile() || !info.isReadable()
        || info.size() > 100 * 1024 * 1024
        || info.suffix().compare(QStringLiteral("json"), Qt::CaseInsensitive) != 0) {
        reportError(QStringLiteral("Choose a readable Bible dataset in JSON format."));
        return false;
    }
    m_importing = true;
    emit importingChanged();
    setStatusMessage(QStringLiteral("Importing Bible translation…"));
    const QPointer<BibleModule> guard(this);
    m_importPool.start(QRunnable::create(
        [guard, path, databasePath = m_databasePath,
         acceptImports = &m_acceptImports] {
            QString translationId;
            QString error;
            const bool success =
                saveTranslation(databasePath, path, &translationId, &error);
            if (!guard || !acceptImports->load()) {
                return;
            }
            if (!success && error.isEmpty()) {
                error = QStringLiteral("Bible dataset import failed.");
            }
            QMetaObject::invokeMethod(
                guard.data(),
                [guard, translationId, error] {
                    if (guard) {
                        guard->finishImport(translationId, error);
                    }
                },
                Qt::QueuedConnection);
        }));
    return true;
}

bool BibleModule::importLocalTranslations(const QStringList& fileUrls,
                                          bool permissionConfirmed) {
    if (!permissionConfirmed) {
        reportError(QStringLiteral(
            "Confirm that you have permission to use these Bible text files locally."));
        return false;
    }
    if (!m_database || m_importing) {
        reportError(QStringLiteral("Bible JSON files cannot be imported right now."));
        return false;
    }
    if (fileUrls.isEmpty()) {
        reportError(QStringLiteral("Select at least one Bible JSON file to import."));
        return false;
    }

    QStringList paths;
    for (const QString& fileUrl : fileUrls) {
        const QUrl url(fileUrl);
        const QString path = url.isLocalFile() ? url.toLocalFile() : fileUrl;
        const QFileInfo info(path);
        if (!info.exists() || !info.isFile() || !info.isReadable()
            || info.size() > 100 * 1024 * 1024
            || info.suffix().compare(QStringLiteral("json"), Qt::CaseInsensitive) != 0) {
            reportError(QStringLiteral("Choose readable Bible datasets in JSON format."));
            return false;
        }
        if (!paths.contains(info.absoluteFilePath())) {
            paths.append(info.absoluteFilePath());
        }
    }

    m_importing = true;
    emit importingChanged();
    setStatusMessage(QStringLiteral("Importing local Bible JSON files…"));
    const QPointer<BibleModule> guard(this);
    m_importPool.start(QRunnable::create(
        [guard, paths, databasePath = m_databasePath,
         acceptImports = &m_acceptImports] {
            QStringList translationIds;
            QStringList errors;
            for (const QString& path : paths) {
                if (!acceptImports->load()) {
                    return;
                }
                QString translationId;
                QString error;
                if (saveTranslation(databasePath, path, &translationId, &error, true)) {
                    translationIds.append(translationId);
                } else {
                    errors.append(QStringLiteral("%1: %2")
                                      .arg(QFileInfo(path).fileName(), error));
                }
            }
            if (!guard || !acceptImports->load()) {
                return;
            }
            QMetaObject::invokeMethod(
                guard.data(),
                [guard, translationIds, errors] {
                    if (guard) {
                        guard->finishLocalImports(translationIds, errors);
                    }
                },
                Qt::QueuedConnection);
        }));
    return true;
}
