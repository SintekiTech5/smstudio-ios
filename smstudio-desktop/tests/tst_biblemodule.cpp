#include "bible/BibleModule.h"
#include "composition/ProgramComposition.h"

#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QUrl>
#include <QtTest>

#include <algorithm>

namespace {
QJsonObject translationDataset(const QString& id, const QString& name,
                               const QString& genesisVerse) {
    const QJsonArray genesisChapter{
        QStringLiteral("In this synthetic test text, the beginning is described."),
        genesisVerse
    };
    const QJsonArray johnFirstChapter{
        QStringLiteral("A synthetic opening sentence for local search."),
        QStringLiteral("The second invented verse describes a clear path."),
        QStringLiteral("The third invented verse concludes the example.")
    };
    const QJsonArray johnSecondChapter{
        QStringLiteral("A later synthetic passage for chapter navigation.")
    };
    const QJsonArray books{
        QJsonObject{
            {QStringLiteral("name"), QStringLiteral("Genesis")},
            {QStringLiteral("abbreviation"), QStringLiteral("Gen")},
            {QStringLiteral("testament"), QStringLiteral("OT")},
            {QStringLiteral("chapters"), QJsonArray{genesisChapter}}
        },
        QJsonObject{
            {QStringLiteral("name"), QStringLiteral("John")},
            {QStringLiteral("abbreviation"), QStringLiteral("Jn")},
            {QStringLiteral("testament"), QStringLiteral("NT")},
            {QStringLiteral("chapters"), QJsonArray{johnFirstChapter, johnSecondChapter}}
        }
    };
    return {
        {QStringLiteral("schemaVersion"), 1},
        {QStringLiteral("translation"), QJsonObject{
             {QStringLiteral("id"), id},
             {QStringLiteral("name"), name},
             {QStringLiteral("language"), QStringLiteral("en")},
             {QStringLiteral("license"), QStringLiteral("CC0-1.0")},
             {QStringLiteral("licenseUrl"),
              QStringLiteral("https://creativecommons.org/publicdomain/zero/1.0/")},
             {QStringLiteral("copyrightNotice"),
              QStringLiteral("Synthetic test dataset authored for automated tests.")}
        }},
        {QStringLiteral("books"), books}
    };
}

bool writeDataset(const QString& path, const QJsonObject& dataset) {
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    return file.write(QJsonDocument(dataset).toJson()) > 0;
}

QJsonArray localJsonDataset(const QString& version) {
    QJsonArray books;
    for (int order = 1; order <= 66; ++order) {
        const QJsonArray verses{
            QStringLiteral("Synthetic local verse %1 for %2.")
                .arg(order).arg(version)
        };
        books.append(QJsonObject{
            {QStringLiteral("abbrev"), QStringLiteral("B%1").arg(order)},
            {QStringLiteral("name"), QStringLiteral("Book %1").arg(order)},
            {QStringLiteral("chapters"), QJsonArray{verses}}
        });
    }
    return books;
}

bool writeLocalJsonDataset(const QString& path, const QString& version) {
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    return file.write(QJsonDocument(localJsonDataset(version)).toJson()) > 0;
}
}

class BibleModuleTests final : public QObject {
    Q_OBJECT

private slots:
    void importsSearchesAndNavigatesLicensedDatasets();
    void importsPermissionConfirmedLocalJsonVersions();
    void importsJsonFilesFromLocalBibleFolder();
    void persistsFavoritesCollectionsAndRecentPassages();
    void rejectsDatasetsWithoutLicenseMetadata();
    void scriptureCompositionDoesNotReplaceCameraFrames();
};

void BibleModuleTests::importsSearchesAndNavigatesLicensedDatasets() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString databasePath =
        directory.filePath(QStringLiteral("settings.sqlite"));
    const QString firstDataset = directory.filePath(QStringLiteral("synthetic-one.json"));
    const QString secondDataset = directory.filePath(QStringLiteral("synthetic-two.json"));
    QVERIFY(writeDataset(firstDataset,
                         translationDataset(QStringLiteral("SYN1"),
                                             QStringLiteral("Synthetic One"),
                                             QStringLiteral("An alternate second verse."))));
    QVERIFY(writeDataset(secondDataset,
                         translationDataset(QStringLiteral("SYN2"),
                                             QStringLiteral("Synthetic Two"),
                                             QStringLiteral("Another invented sentence."))));

    BibleModule bible(databasePath);
    QString error;
    QVERIFY2(bible.initialize(&error), qPrintable(error));
    QVERIFY(bible.importTranslation(QUrl::fromLocalFile(firstDataset).toString()));
    QTRY_COMPARE_WITH_TIMEOUT(bible.translations().size(), 1, 5000);
    QCOMPARE(bible.selectedTranslationId(), QStringLiteral("SYN1"));

    QVERIFY(bible.importTranslation(QUrl::fromLocalFile(secondDataset).toString()));
    QTRY_COMPARE_WITH_TIMEOUT(bible.translations().size(), 2, 5000);
    QCOMPARE(bible.selectedTranslationId(), QStringLiteral("SYN2"));
    bible.selectTranslation(QStringLiteral("SYN1"));
    QCOMPARE(bible.selectedTranslationName(), QStringLiteral("Synthetic One"));

    bible.setTestamentFilter(QStringLiteral("New Testament"));
    QCOMPARE(bible.books().size(), 1);
    QCOMPARE(bible.selectedBookName(), QStringLiteral("John"));
    QCOMPARE(bible.chapters().size(), 2);
    bible.selectChapter(1);
    QCOMPARE(bible.rowCount(), 3);

    QVERIFY(bible.searchText(QStringLiteral("opening sentence")));
    QCOMPARE(bible.rowCount(), 1);
    QVERIFY(bible.selectSearchResult(0));
    QCOMPARE(bible.preparedReference(), QStringLiteral("John 1:1"));

    QVERIFY(bible.searchReference(QStringLiteral("John 1:2-3")));
    QCOMPARE(bible.rowCount(), 2);
    QVERIFY(bible.preparePassage(2, 3));
    QCOMPARE(bible.preparedReference(), QStringLiteral("John 1:2-3"));
    QVERIFY(bible.preparedText().contains(QStringLiteral("second invented verse")));
    QVERIFY(bible.preparedText().contains(QStringLiteral("third invented verse")));

    QVERIFY(bible.moveVerse(1));
    QCOMPARE(bible.preparedReference(), QStringLiteral("John 1:3"));
    QVERIFY(bible.movePassage(1));
    QCOMPARE(bible.preparedReference(), QStringLiteral("John 2:1"));

    const QVariantList exactBook = bible.findBooks(QStringLiteral("John"));
    QVERIFY(!exactBook.isEmpty());
    QCOMPARE(exactBook.first().toMap().value(QStringLiteral("name")).toString(),
             QStringLiteral("John"));
    const QVariantList abbreviatedBook = bible.findBooks(QStringLiteral("jhn"));
    QVERIFY(!abbreviatedBook.isEmpty());
    QCOMPARE(abbreviatedBook.first().toMap().value(QStringLiteral("name")).toString(),
             QStringLiteral("John"));
    QVERIFY(bible.searchReference(QStringLiteral("Jn 1 2")));
    QCOMPARE(bible.rowCount(), 1);
    QVERIFY(bible.selectSearchResult(0));
    QCOMPARE(bible.preparedReference(), QStringLiteral("John 1:2"));

    QVERIFY(bible.searchReference(QStringLiteral("Gen 1:1-2")));
    QCOMPARE(bible.rowCount(), 2);
    QVERIFY(bible.selectSearchResult(0));
    QCOMPARE(bible.selectedBookName(), QStringLiteral("Genesis"));
    QVERIFY(bible.preparePassage(1, 2));
    QCOMPARE(bible.preparedReference(), QStringLiteral("Genesis 1:1-2"));
    bible.shutdown();
}

void BibleModuleTests::importsPermissionConfirmedLocalJsonVersions() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString databasePath = directory.filePath(QStringLiteral("settings.sqlite"));
    const QString kjvPath = directory.filePath(QStringLiteral("en_kjv.json"));
    const QString ampPath = directory.filePath(QStringLiteral("en_amp.json"));
    QVERIFY(writeLocalJsonDataset(kjvPath, QStringLiteral("first")));
    QVERIFY(writeLocalJsonDataset(ampPath, QStringLiteral("second")));

    BibleModule bible(databasePath);
    QString error;
    QVERIFY2(bible.initialize(&error), qPrintable(error));
    const QStringList files{
        QUrl::fromLocalFile(kjvPath).toString(),
        QUrl::fromLocalFile(ampPath).toString()
    };
    QVERIFY(!bible.importLocalTranslations(files, false));
    QVERIFY(bible.importLocalTranslations(files, true));
    QTRY_COMPARE_WITH_TIMEOUT(bible.translations().size(), 2, 5000);
    QCOMPARE(bible.selectedTranslationId(), QStringLiteral("LOCAL-KJV"));
    QCOMPARE(bible.selectedTranslationName(), QStringLiteral("KJV"));
    QVERIFY(bible.translations().first().toMap()
                .value(QStringLiteral("license")).toString()
                .contains(QStringLiteral("User-confirmed local use")));
    bible.shutdown();
}

void BibleModuleTests::importsJsonFilesFromLocalBibleFolder() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString databasePath = directory.filePath(QStringLiteral("settings.sqlite"));
    BibleModule bible(databasePath);
    QString error;
    QVERIFY2(bible.initialize(&error), qPrintable(error));

    const QStringList files = bible.localDefaultFiles();
    QVERIFY2(files.size() >= 2, "Expected the project BIBLE folder to contain JSON files.");
    QVERIFY(std::any_of(files.cbegin(), files.cend(), [](const QString& file) {
        return QFileInfo(file).fileName().compare(
                   QStringLiteral("en_kjv.json"), Qt::CaseInsensitive) == 0;
    }));
    QVERIFY(bible.importLocalTranslations(files, true));
    QTRY_COMPARE_WITH_TIMEOUT(bible.translations().size(), files.size(), 30000);
    QCOMPARE(bible.selectedTranslationId(), QStringLiteral("LOCAL-KJV"));
    QCOMPARE(bible.selectedTranslationName(), QStringLiteral("KJV"));
    bible.shutdown();

    BibleModule restored(databasePath);
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.selectedTranslationId(), QStringLiteral("LOCAL-KJV"));
    QCOMPARE(restored.selectedTranslationName(), QStringLiteral("KJV"));
    restored.shutdown();
}

void BibleModuleTests::persistsFavoritesCollectionsAndRecentPassages() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString databasePath =
        directory.filePath(QStringLiteral("settings.sqlite"));
    const QString datasetPath =
        directory.filePath(QStringLiteral("synthetic.json"));
    QVERIFY(writeDataset(datasetPath,
                         translationDataset(QStringLiteral("SYN"),
                                             QStringLiteral("Synthetic"),
                                             QStringLiteral("A made-up verse."))));

    {
        BibleModule bible(databasePath);
        QString error;
        QVERIFY2(bible.initialize(&error), qPrintable(error));
        QVERIFY(bible.importTranslation(QUrl::fromLocalFile(datasetPath).toString()));
        QTRY_COMPARE_WITH_TIMEOUT(bible.translations().size(), 1, 5000);
        bible.selectTranslation(QStringLiteral("SYN"));
        bible.selectBook(2);
        bible.selectChapter(1);
        QVERIFY(bible.preparePassage(2, 3));
        QVERIFY(bible.toggleFavorite());
        QVERIFY(bible.createCollection(QStringLiteral("Service set")));
        QVERIFY(bible.addPreparedToCollection(QStringLiteral("Service set")));
        QVERIFY(bible.markRecentlyUsed());
        QCOMPARE(bible.favorites().size(), 1);
        QCOMPARE(bible.collectionItems(QStringLiteral("Service set")).size(), 1);
        QCOMPARE(bible.recent().size(), 1);
        bible.shutdown();
    }

    BibleModule restored(databasePath);
    QString error;
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.collections(), QStringList{QStringLiteral("Service set")});
    QCOMPARE(restored.favorites().size(), 1);
    QCOMPARE(restored.collectionItems(QStringLiteral("Service set")).size(), 1);
    QCOMPARE(restored.recent().size(), 1);
    QVERIFY(restored.openPassage(QStringLiteral("SYN"), 2, 1, 2, 3));
    QCOMPARE(restored.preparedReference(), QStringLiteral("John 1:2-3"));
    QVERIFY(restored.removeCollection(QStringLiteral("Service set")));
    QCOMPARE(restored.collections().size(), 0);
    restored.shutdown();
}

void BibleModuleTests::rejectsDatasetsWithoutLicenseMetadata() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());
    const QString path = directory.filePath(QStringLiteral("unlicensed.json"));
    QJsonObject invalid = translationDataset(
        QStringLiteral("UNLICENSED"), QStringLiteral("No license"), QStringLiteral("Test."));
    invalid.insert(QStringLiteral("translation"), QJsonObject{
        {QStringLiteral("id"), QStringLiteral("UNLICENSED")},
        {QStringLiteral("name"), QStringLiteral("No license")},
        {QStringLiteral("language"), QStringLiteral("en")}
    });
    QVERIFY(writeDataset(path, invalid));

    BibleModule bible(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(bible.initialize(&error), qPrintable(error));
    QVERIFY(bible.importTranslation(QUrl::fromLocalFile(path).toString()));
    QTRY_VERIFY_WITH_TIMEOUT(bible.statusMessage().contains(QStringLiteral("license")),
                             5000);
    QCOMPARE(bible.translations().size(), 0);
    bible.shutdown();
}

void BibleModuleTests::scriptureCompositionDoesNotReplaceCameraFrames() {
    ProgramComposition composition;
    QImage cameraFrame(16, 9, QImage::Format_RGB32);
    cameraFrame.fill(Qt::green);
    composition.setVideoFrame(cameraFrame);

    composition.setScripture({
        {QStringLiteral("text"), QStringLiteral("Synthetic verse for composition test.")},
        {QStringLiteral("reference"), QStringLiteral("John 1:1")},
        {QStringLiteral("fontFamily"), QStringLiteral("Georgia")},
        {QStringLiteral("fontSize"), 48},
        {QStringLiteral("fontWeight"), 75},
        {QStringLiteral("lineSpacing"), 1.4},
        {QStringLiteral("showReference"), true},
        {QStringLiteral("overlay"), true}
    });
    QVERIFY(composition.hasScripture());
    QCOMPARE(composition.scriptureReference(), QStringLiteral("John 1:1"));
    QCOMPARE(composition.scriptureFontSize(), 48);
    QVERIFY(composition.scriptureOverlay());
    QCOMPARE(composition.frame().cacheKey(), cameraFrame.cacheKey());

    composition.clearScripture();
    QVERIFY(!composition.hasScripture());
    QCOMPARE(composition.frame().cacheKey(), cameraFrame.cacheKey());
}

QTEST_GUILESS_MAIN(BibleModuleTests)
#include "tst_biblemodule.moc"
