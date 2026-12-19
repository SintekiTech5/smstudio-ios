#include "composition/ProgramComposition.h"
#include "library/BackgroundPlaybackEngine.h"
#include "library/MediaLibrary.h"

#include <QColor>
#include <QFileInfo>
#include <QImage>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QUrl>
#include <QtTest>

class MediaLibraryTests final : public QObject {
    Q_OBJECT

private slots:
    void importsAndFiltersImageAssets();
    void persistsPlaylistsAndMetadata();
};

void MediaLibraryTests::importsAndFiltersImageAssets() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    QImage source(32, 18, QImage::Format_ARGB32_Premultiplied);
    source.fill(QColor(220, 30, 40, 120));
    const QString imagePath = directory.filePath(QStringLiteral("stage.png"));
    QVERIFY(source.save(imagePath));

    MediaLibrary library(directory.filePath(QStringLiteral("settings.sqlite")));
    QString error;
    QVERIFY2(library.initialize(&error), qPrintable(error));
    QSignalSpy imported(&library, &MediaLibrary::importCompleted);
    const QVariantList requestedIds = library.importFilesWithIds(
        {QUrl::fromLocalFile(imagePath).toString()},
        QStringLiteral("Backgrounds"));
    QCOMPARE(requestedIds.size(), 1);
    const QString requestedId = requestedIds.first().toString();
    QVERIFY(!requestedId.isEmpty());
    QTRY_COMPARE_WITH_TIMEOUT(imported.count(), 1, 5000);
    QVERIFY(imported.at(0).at(1).toBool());
    QCOMPARE(imported.at(0).at(0).toString(), requestedId);
    QCOMPARE(library.count(), 1);

    const QVariantMap item = library.itemById(requestedId);
    const QString mediaId = item.value(QStringLiteral("mediaId")).toString();
    QVERIFY(!mediaId.isEmpty());
    QCOMPARE(item.value(QStringLiteral("category")).toString(),
             QStringLiteral("Backgrounds"));
    QCOMPARE(item.value(QStringLiteral("width")).toInt(), 32);
    QCOMPARE(item.value(QStringLiteral("height")).toInt(), 18);
    QVERIFY(QFileInfo::exists(item.value(QStringLiteral("thumbnailPath")).toString()));

    library.setCategoryFilter(QStringLiteral("Imported media"));
    QCOMPARE(library.count(), 0);
    QCOMPARE(library.items().size(), 1);
    library.setCategoryFilter(QStringLiteral("All"));

    QVERIFY(library.setFavorite(mediaId, true));
    library.setFavoritesOnly(true);
    QCOMPARE(library.count(), 1);
    library.setSearchText(QStringLiteral("missing"));
    QCOMPARE(library.count(), 0);
    QCOMPARE(library.items().size(), 1);
    library.setSearchText(QStringLiteral("stage"));
    QCOMPARE(library.count(), 1);

    ProgramComposition composition;
    QImage cameraFrame(8, 8, QImage::Format_RGB32);
    cameraFrame.fill(Qt::green);
    composition.setVideoFrame(cameraFrame);
    BackgroundPlaybackEngine playback(&library, &composition);
    QVERIFY2(playback.initialize(&error), qPrintable(error));
    QVERIFY(playback.loadPreview(mediaId));
    QTRY_COMPARE_WITH_TIMEOUT(playback.previewState(), QStringLiteral("Ready"), 5000);
    QCOMPARE(playback.previewFrame().size(), QSize(32, 18));
    QVERIFY(playback.takePreviewToProgram());
    QTRY_VERIFY_WITH_TIMEOUT(composition.hasBackground(), 5000);
    QCOMPARE(composition.backgroundMediaId(), mediaId);
    QCOMPARE(composition.frame().cacheKey(), cameraFrame.cacheKey());
    playback.clearProgram();
    QVERIFY(!composition.hasBackground());
    playback.shutdown();
    library.shutdown();
}

void MediaLibraryTests::persistsPlaylistsAndMetadata() {
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    QImage source(16, 16, QImage::Format_RGB32);
    source.fill(Qt::blue);
    const QString imagePath = directory.filePath(QStringLiteral("logo.png"));
    QVERIFY(source.save(imagePath));
    const QString databasePath =
        directory.filePath(QStringLiteral("settings.sqlite"));

    QString mediaId;
    {
        MediaLibrary library(databasePath);
        QString error;
        QVERIFY2(library.initialize(&error), qPrintable(error));
        QSignalSpy imported(&library, &MediaLibrary::importCompleted);
        QVERIFY(library.importFiles({QUrl::fromLocalFile(imagePath).toString()}));
        QTRY_COMPARE_WITH_TIMEOUT(imported.count(), 1, 5000);
        QVERIFY(imported.at(0).at(1).toBool());
        mediaId = imported.at(0).at(0).toString();

        QVERIFY(library.createPlaylist(QStringLiteral("Sunday service")));
        QVERIFY(library.addToPlaylist(QStringLiteral("Sunday service"), mediaId));
        QCOMPARE(library.playlistItems(QStringLiteral("Sunday service")).size(), 1);
        QVERIFY(library.renameItem(mediaId, QStringLiteral("Church logo")));
        library.shutdown();
    }

    MediaLibrary restored(databasePath);
    QString error;
    QVERIFY2(restored.initialize(&error), qPrintable(error));
    QCOMPARE(restored.itemById(mediaId).value(QStringLiteral("displayName")).toString(),
             QStringLiteral("Church logo"));
    QCOMPARE(restored.playlistNames(),
             QStringList{QStringLiteral("Sunday service")});
    QCOMPARE(restored.playlistItems(QStringLiteral("Sunday service")).size(), 1);
    QVERIFY(restored.removeFromPlaylist(QStringLiteral("Sunday service"), mediaId));
    QVERIFY(restored.removePlaylist(QStringLiteral("Sunday service")));
    QVERIFY(restored.removeItem(mediaId));
    QCOMPARE(restored.count(), 0);
    restored.shutdown();
}

QTEST_GUILESS_MAIN(MediaLibraryTests)
#include "tst_medialibrary.moc"
