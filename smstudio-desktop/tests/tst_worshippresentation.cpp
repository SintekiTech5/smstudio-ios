#include "composition/ProgramComposition.h"
#include "graphics/GraphicsEngine.h"
#include "settings/SettingsManager.h"
#include "worship/WorshipPresentationModule.h"

#include <QDateTime>
#include <QFile>
#include <QImage>
#include <QTemporaryDir>
#include <QUrl>
#include <QTest>
#include <sqlite3.h>

#include <algorithm>

namespace {
struct Fixture {
    QTemporaryDir directory;
    ProgramComposition composition;
    SettingsManager settings;
    GraphicsEngine graphics;
    WorshipPresentationModule worship;

    Fixture()
        : settings(directory.filePath(QStringLiteral("worship.sqlite"))),
          graphics(&settings),
          worship(directory.filePath(QStringLiteral("worship.sqlite")),
                  &composition, &graphics) {}

    bool initialize(QString* error) {
        return directory.isValid()
            && settings.initialize(error)
            && graphics.initialize(error)
            && worship.initialize(error);
    }

    void shutdown() {
        worship.shutdown();
        graphics.shutdown();
        settings.shutdown();
    }
};
}

class WorshipPresentationTests final : public QObject {
    Q_OBJECT

private slots:
    void seedsBundledSongLibraryOnce();
    void replacesLegacyBundledSongLibrary();
    void storesAnnouncementsSongsAndPlaylists();
    void savesSongStyleWithoutChangingLyrics();
    void schedulesAnnouncementsAndPlaysPlaylistSequentially();
    void managesTickerTimerAndBlackoutWithoutChangingVideo();
    void tickerDraftPersistsAndSongCanBeExported();
    void tickerPresetsPersistAndCanBeDeleted();
    void emergencyAlertLiveAndRestorePreserveProgram();
};

void WorshipPresentationTests::seedsBundledSongLibraryOnce() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    const QVariantList initialSongs = fixture.worship.songs();
    QCOMPARE(initialSongs.size(), 282);
    const auto firstSong = std::find_if(
        initialSongs.cbegin(), initialSongs.cend(), [](const QVariant& value) {
            return value.toMap().value(QStringLiteral("id")).toString()
                == QStringLiteral("source-song-0001");
        });
    QVERIFY(firstSong != initialSongs.cend());
    const QVariantMap first = firstSong->toMap();
    QCOMPARE(first.value(QStringLiteral("title")).toString(),
             QStringLiteral("Blessed Jesus at Thy Word"));
    const QVariantList slides = first.value(QStringLiteral("slides")).toList();
    QCOMPARE(slides.size(), 4);
    QVERIFY(!slides.first().toMap().value(QStringLiteral("text")).toString().isEmpty());

    const QString userSongId = fixture.worship.saveSong(
        {}, QStringLiteral("My song"), QStringLiteral("My lyrics"), {});
    QVERIFY(!userSongId.isEmpty());
    QVERIFY(fixture.worship.removeSong(QStringLiteral("source-song-0001")));
    fixture.worship.shutdown();
    QVERIFY2(fixture.worship.initialize(&error), qPrintable(error));

    const QVariantList restoredSongs = fixture.worship.songs();
    QCOMPARE(restoredSongs.size(), initialSongs.size());
    QVERIFY(std::none_of(restoredSongs.cbegin(), restoredSongs.cend(),
                         [](const QVariant& value) {
        return value.toMap().value(QStringLiteral("id")).toString()
            == QStringLiteral("source-song-0001");
    }));
    QVERIFY(std::any_of(restoredSongs.cbegin(), restoredSongs.cend(),
                        [&userSongId](const QVariant& value) {
        return value.toMap().value(QStringLiteral("id")).toString() == userSongId;
    }));
    fixture.shutdown();
}

void WorshipPresentationTests::replacesLegacyBundledSongLibrary() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    const QString userSongId = fixture.worship.saveSong(
        {}, QStringLiteral("My song"), QStringLiteral("My lyrics"), {});
    QVERIFY(!userSongId.isEmpty());
    fixture.shutdown();

    sqlite3* database = nullptr;
    const QByteArray databasePath = QFile::encodeName(
        fixture.directory.filePath(QStringLiteral("worship.sqlite")));
    QVERIFY2(sqlite3_open(databasePath.constData(), &database) == SQLITE_OK,
             "Could not open the test database to simulate an older catalog.");
    char* sqlError = nullptr;
    const int sqlResult = sqlite3_exec(
        database,
        "DELETE FROM worship_library_meta WHERE key='default_song_library_v2';"
        "INSERT OR REPLACE INTO worship_library_meta(key,value) "
        "VALUES('default_song_library_v1','1');"
        "INSERT OR REPLACE INTO worship_songs(id,title,slides_json,style_json) "
        "VALUES('default-song-0001','Old catalog song','[]','{}');",
        nullptr, nullptr, &sqlError);
    const QString sqlErrorMessage = sqlError
        ? QString::fromUtf8(sqlError) : QStringLiteral("SQLite operation failed.");
    sqlite3_free(sqlError);
    sqlite3_close(database);
    QVERIFY2(sqlResult == SQLITE_OK, qPrintable(sqlErrorMessage));

    QVERIFY2(fixture.initialize(&error), qPrintable(error));
    const QVariantList updatedSongs = fixture.worship.songs();
    QCOMPARE(updatedSongs.size(), 283);
    QVERIFY(std::none_of(updatedSongs.cbegin(), updatedSongs.cend(),
                         [](const QVariant& value) {
        return value.toMap().value(QStringLiteral("id")).toString()
            == QStringLiteral("default-song-0001");
    }));
    QVERIFY(std::any_of(updatedSongs.cbegin(), updatedSongs.cend(),
                        [](const QVariant& value) {
        const QVariantMap song = value.toMap();
        return song.value(QStringLiteral("id")).toString()
                == QStringLiteral("source-song-0001")
            && song.value(QStringLiteral("title")).toString()
                == QStringLiteral("Blessed Jesus at Thy Word");
    }));
    QVERIFY(std::any_of(updatedSongs.cbegin(), updatedSongs.cend(),
                        [&userSongId](const QVariant& value) {
        return value.toMap().value(QStringLiteral("id")).toString() == userSongId;
    }));
    fixture.shutdown();
}

void WorshipPresentationTests::storesAnnouncementsSongsAndPlaylists() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    QVERIFY(fixture.worship.applyEventTemplate(QStringLiteral("Sermons")));
    QVariantMap style = fixture.worship.activeTemplateStyle();
    const QString announcementId = fixture.worship.saveAnnouncement(
        {}, QStringLiteral("Service update"),
        QStringLiteral("The service begins shortly."), style);
    QVERIFY(!announcementId.isEmpty());
    QCOMPARE(fixture.worship.announcements().size(), 1);
    QCOMPARE(fixture.worship.announcements().first().toMap()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Service update"));

    QVERIFY(fixture.worship.saveAnnouncementTemplate(
        QStringLiteral("Welcome"), QStringLiteral("Welcome"),
        QStringLiteral("We are glad you are here."), style));
    QCOMPARE(fixture.worship.announcementTemplates().size(), 1);
    QCOMPARE(fixture.worship.announcementTemplate(QStringLiteral("Welcome"))
                 .value(QStringLiteral("body")).toString(),
             QStringLiteral("We are glad you are here."));

    const QString songId = fixture.worship.saveSong(
        {}, QStringLiteral("Original song"),
        QStringLiteral("Verse 1\nFirst lyric slide.\n\nChorus\nSecond lyric slide."),
        style);
    QVERIFY(!songId.isEmpty());
    QVERIFY(fixture.worship.selectSong(songId));
    QCOMPARE(fixture.worship.lyricSlideCount(), 2);
    QCOMPARE(fixture.worship.lyricSlideLabel(), QStringLiteral("Verse 1"));
    QVERIFY(fixture.worship.takeSong());
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("body")).toString(),
             QStringLiteral("First lyric slide."));
    QVERIFY(fixture.worship.moveLyricSlide(1));
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("body")).toString(),
             QStringLiteral("Second lyric slide."));

    QVERIFY(fixture.worship.createPlaylist(QStringLiteral("Service"), QStringLiteral("songs")));
    const QString playlistId = fixture.worship.playlists().first().toMap()
        .value(QStringLiteral("id")).toString();
    QVERIFY(fixture.worship.addToPlaylist(playlistId, songId));
    QCOMPARE(fixture.worship.playlistItems(playlistId).size(), 1);
    fixture.shutdown();
}

void WorshipPresentationTests::savesSongStyleWithoutChangingLyrics() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    const QString songId = fixture.worship.saveSong(
        {}, QStringLiteral("Style test"),
        QStringLiteral("First lyric slide.\n\nSecond lyric slide."),
        {{QStringLiteral("fontSize"), 50}});
    QVERIFY(!songId.isEmpty());
    QVERIFY(fixture.worship.selectSong(songId));
    QVERIFY(fixture.worship.takeSong());

    const QVariantMap updatedStyle{
        {QStringLiteral("fontSize"), 32},
        {QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")}
    };
    QVERIFY(fixture.worship.saveSongStyle(songId, updatedStyle));

    const QVariantList songs = fixture.worship.songs();
    const auto song = std::find_if(songs.cbegin(), songs.cend(),
        [&songId](const QVariant& value) {
            return value.toMap().value(QStringLiteral("id")).toString() == songId;
        });
    QVERIFY(song != songs.cend());
    QCOMPARE(song->toMap().value(QStringLiteral("style")).toMap()
                 .value(QStringLiteral("fontSize")).toInt(),
             32);
    QCOMPARE(fixture.worship.lyricSlideText(),
             QStringLiteral("First lyric slide."));
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("fontSize")).toInt(),
             32);

    fixture.shutdown();
}

void WorshipPresentationTests::schedulesAnnouncementsAndPlaysPlaylistSequentially() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));
    const QVariantMap style = fixture.worship.activeTemplateStyle();
    const QString firstId = fixture.worship.saveAnnouncement(
        {}, QStringLiteral("First"), QStringLiteral("First message."), style);
    const QString secondId = fixture.worship.saveAnnouncement(
        {}, QStringLiteral("Second"), QStringLiteral("Second message."), style);
    QVERIFY(!firstId.isEmpty());
    QVERIFY(!secondId.isEmpty());

    QVERIFY(fixture.worship.createPlaylist(
        QStringLiteral("Two announcements"), QStringLiteral("announcements")));
    const QString playlistId = fixture.worship.playlists().first().toMap()
        .value(QStringLiteral("id")).toString();
    QVERIFY(fixture.worship.addToPlaylist(playlistId, firstId));
    QVERIFY(fixture.worship.addToPlaylist(playlistId, secondId));
    QVERIFY(fixture.worship.playPlaylist(playlistId, 3));
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("First"));
    QTRY_COMPARE_WITH_TIMEOUT(
        fixture.composition.presentationCard()
            .value(QStringLiteral("title")).toString(),
        QStringLiteral("Second"), 5000);
    fixture.worship.stopPlaylist();

    const QString scheduledId = fixture.worship.saveAnnouncement(
        {}, QStringLiteral("Scheduled"), QStringLiteral("Scheduled message."), style);
    const QString past = QDateTime::currentDateTimeUtc().addSecs(-2)
                             .toString(Qt::ISODateWithMs);
    QVERIFY(fixture.worship.setAnnouncementSchedule(scheduledId, past));
    QTRY_COMPARE_WITH_TIMEOUT(
        fixture.composition.presentationCard()
            .value(QStringLiteral("title")).toString(),
        QStringLiteral("Scheduled"), 4000);
    fixture.shutdown();
}

void WorshipPresentationTests::managesTickerTimerAndBlackoutWithoutChangingVideo() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));
    QImage cameraFrame(16, 9, QImage::Format_RGB32);
    cameraFrame.fill(Qt::green);
    fixture.composition.setVideoFrame(cameraFrame);

    QVERIFY(fixture.worship.startTicker({
        {QStringLiteral("text"), QStringLiteral("Service starts soon")},
        {QStringLiteral("direction"), QStringLiteral("Right")},
        {QStringLiteral("speed"), 120},
        {QStringLiteral("emergency"), true}
    }));
    QCOMPARE(fixture.composition.tickerOverlay()
                 .value(QStringLiteral("direction")).toString(),
             QStringLiteral("Right"));
    QCOMPARE(fixture.composition.tickerOverlay()
                 .value(QStringLiteral("backgroundColor")).toString(),
             QStringLiteral("#FFD9363E"));
    fixture.worship.pauseTicker(true);
    QVERIFY(fixture.worship.tickerPaused());
    fixture.worship.stopTicker();
    QTRY_VERIFY_WITH_TIMEOUT(fixture.composition.tickerOverlay().isEmpty(), 2000);

    QVERIFY(fixture.worship.startTimer(
        QStringLiteral("count-up"), 0,
        {{QStringLiteral("fontSize"), 40}}));
    const QString initialDisplay = fixture.worship.timerDisplay();
    QTRY_VERIFY_WITH_TIMEOUT(fixture.worship.timerDisplay() != initialDisplay, 2500);
    fixture.worship.pauseTimer();
    const QString pausedDisplay = fixture.worship.timerDisplay();
    QTest::qWait(1100);
    QCOMPARE(fixture.worship.timerDisplay(), pausedDisplay);
    fixture.worship.resumeTimer();
    QTRY_VERIFY_WITH_TIMEOUT(fixture.worship.timerDisplay() != pausedDisplay, 2500);
    fixture.worship.stopTimer();
    QVERIFY(fixture.worship.startTimer(
        QStringLiteral("countdown"), 1,
        {{QStringLiteral("alertAnimation"), QStringLiteral("Blink")}}));
    QTRY_VERIFY_WITH_TIMEOUT(
        fixture.composition.timerOverlay().value(QStringLiteral("completed")).toBool(),
        2500);

    fixture.composition.setScripture({
        {QStringLiteral("text"), QStringLiteral("A synthetic scripture passage.")},
        {QStringLiteral("reference"), QStringLiteral("John 1:1")}
    });
    QVERIFY(fixture.worship.quickAction(QStringLiteral("black")));
    QVERIFY(fixture.composition.blackedOut());
    QVERIFY(fixture.worship.quickAction(QStringLiteral("camera")));
    QVERIFY(fixture.composition.blackedOut());
    QVERIFY(fixture.worship.quickAction(QStringLiteral("restore")));
    QVERIFY(fixture.composition.hasScripture());
    QCOMPARE(fixture.graphics.compositionMode(),
             QStringLiteral("Camera with graphics"));
    const QString announcementId = fixture.worship.saveAnnouncement(
        {}, QStringLiteral("Blackout restore"), QStringLiteral("Previous programme."),
        fixture.worship.activeTemplateStyle());
    QVERIFY(fixture.worship.showAnnouncement(announcementId));
    QVERIFY(fixture.worship.quickAction(QStringLiteral("black")));
    QVERIFY(fixture.composition.blackedOut());
    QVERIFY(fixture.worship.quickAction(QStringLiteral("restore")));
    QVERIFY(!fixture.composition.blackedOut());
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Blackout restore"));
    QCOMPARE(fixture.composition.frame().cacheKey(), cameraFrame.cacheKey());
    fixture.shutdown();
}

void WorshipPresentationTests::tickerDraftPersistsAndSongCanBeExported() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    const QVariantMap draft{
        {QStringLiteral("text"), QStringLiteral("Saved announcement")},
        {QStringLiteral("direction"), QStringLiteral("Right")},
        {QStringLiteral("fontSize"), 36}
    };
    QVERIFY(fixture.worship.saveTickerDraft(draft));

    const QString songId = fixture.worship.saveSong(
        {}, QStringLiteral("Saved hymn"),
        QStringLiteral("Verse 1\nAmazing grace\n\nHow sweet the sound"), {});
    QVERIFY(!songId.isEmpty());
    const QString exportPath = fixture.directory.filePath(QStringLiteral("saved-hymn.txt"));
    QVERIFY(fixture.worship.exportSong(
        songId, QUrl::fromLocalFile(exportPath).toString()));
    QFile exportedLyrics(exportPath);
    QVERIFY(exportedLyrics.open(QIODevice::ReadOnly | QIODevice::Text));
    QCOMPARE(QString::fromUtf8(exportedLyrics.readAll()),
             QStringLiteral("Verse 1\nAmazing grace\n\nHow sweet the sound"));
    exportedLyrics.close();

    fixture.worship.shutdown();
    WorshipPresentationModule reopened(
        fixture.directory.filePath(QStringLiteral("worship.sqlite")),
        &fixture.composition, &fixture.graphics);
    QVERIFY2(reopened.initialize(&error), qPrintable(error));
    QCOMPARE(reopened.lastTickerDraft().value(QStringLiteral("text")).toString(),
             QStringLiteral("Saved announcement"));
    reopened.shutdown();
    fixture.shutdown();
}

void WorshipPresentationTests::tickerPresetsPersistAndCanBeDeleted() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));

    const QVariantMap options{
        {QStringLiteral("text"), QStringLiteral("Service begins soon")},
        {QStringLiteral("fontSize"), 50},
        {QStringLiteral("textColor"), QStringLiteral("#FFFFFFFF")}
    };
    const QString presetId = fixture.worship.saveTickerPreset(
        {}, QStringLiteral("Service reminder"), options);
    QVERIFY(!presetId.isEmpty());
    QCOMPARE(fixture.worship.tickerPresets().size(), 1);
    fixture.worship.shutdown();

    WorshipPresentationModule reopened(
        fixture.directory.filePath(QStringLiteral("worship.sqlite")),
        &fixture.composition, &fixture.graphics);
    QVERIFY2(reopened.initialize(&error), qPrintable(error));
    const QVariantList presets = reopened.tickerPresets();
    QCOMPARE(presets.size(), 1);
    const QVariantMap preset = presets.constFirst().toMap();
    QCOMPARE(preset.value(QStringLiteral("id")).toString(), presetId);
    QCOMPARE(preset.value(QStringLiteral("name")).toString(),
             QStringLiteral("Service reminder"));
    QCOMPARE(preset.value(QStringLiteral("options")).toMap()
                 .value(QStringLiteral("text")).toString(),
             QStringLiteral("Service begins soon"));
    QVERIFY(reopened.removeTickerPreset(presetId));
    QVERIFY(reopened.tickerPresets().isEmpty());
    reopened.shutdown();
    fixture.shutdown();
}

void WorshipPresentationTests::emergencyAlertLiveAndRestorePreserveProgram() {
    Fixture fixture;
    QString error;
    QVERIFY2(fixture.initialize(&error), qPrintable(error));
    QImage cameraFrame(16, 9, QImage::Format_RGB32);
    cameraFrame.fill(Qt::green);
    fixture.composition.setVideoFrame(cameraFrame);
    fixture.composition.setPresentationCard({
        {QStringLiteral("title"), QStringLiteral("Current programme")},
        {QStringLiteral("body"), QStringLiteral("Original content")}
    });
    fixture.graphics.setCompositionMode(QStringLiteral("Camera with graphics"));

    QVERIFY(fixture.worship.showEmergencyAnnouncement(
        QStringLiteral("EMERGENCY"), QStringLiteral("Please leave calmly.")));
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("EMERGENCY"));
    QVERIFY(fixture.composition.presentationCard()
                .value(QStringLiteral("fullScreen")).toBool());
    QCOMPARE(fixture.graphics.compositionMode(),
             QStringLiteral("Full-screen announcement"));

    QVERIFY(fixture.worship.quickAction(QStringLiteral("live")));
    QVERIFY(!fixture.composition.blackedOut());
    QVERIFY(fixture.composition.presentationCard().isEmpty());
    QCOMPARE(fixture.graphics.compositionMode(), QStringLiteral("Camera only"));
    QVERIFY(fixture.worship.quickAction(QStringLiteral("restore")));
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Current programme"));
    QCOMPARE(fixture.graphics.compositionMode(),
             QStringLiteral("Camera with graphics"));
    QCOMPARE(fixture.composition.frame().cacheKey(), cameraFrame.cacheKey());

    QVERIFY(fixture.worship.beginEmergencyOverride());
    QVERIFY(fixture.composition.blackedOut());
    QVERIFY(fixture.worship.quickAction(QStringLiteral("restore")));
    QVERIFY(!fixture.composition.blackedOut());
    QCOMPARE(fixture.composition.presentationCard()
                 .value(QStringLiteral("title")).toString(),
             QStringLiteral("Current programme"));
    fixture.shutdown();
}

QTEST_GUILESS_MAIN(WorshipPresentationTests)
#include "tst_worshippresentation.moc"
