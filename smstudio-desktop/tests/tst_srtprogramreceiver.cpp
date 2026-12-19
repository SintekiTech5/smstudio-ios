#include "networking/DnsSdServiceAdvertiser.h"
#include "srt/SrtProgramReceiver.h"

#include <gst/gst.h>

#include <QScopeGuard>
#include <QHostAddress>
#include <QSignalSpy>
#include <QThread>
#include <QUrl>
#include <QUrlQuery>
#include <QUdpSocket>
#include <QtTest>

namespace {
GstElement* createTestSender(quint16 port, const QString& passphrase) {
    GstElement* sender = gst_parse_launch(
        "videotestsrc is-live=true pattern=ball ! "
        "video/x-raw,width=320,height=240,framerate=30/1 ! "
        "openh264enc ! h264parse ! srtsink name=sender sync=false",
        nullptr);
    if (!sender) {
        return nullptr;
    }

    GstElement* sink = gst_bin_get_by_name(GST_BIN(sender), "sender");
    if (!sink) {
        gst_object_unref(sender);
        return nullptr;
    }

    QUrl uri;
    uri.setScheme(QStringLiteral("srt"));
    uri.setHost(QStringLiteral("127.0.0.1"));
    uri.setPort(port);
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("mode"), QStringLiteral("caller"));
    query.addQueryItem(QStringLiteral("passphrase"), passphrase);
    query.addQueryItem(QStringLiteral("pbkeylen"), QStringLiteral("16"));
    query.addQueryItem(QStringLiteral("latency"), QStringLiteral("120"));
    uri.setQuery(query);
    const QByteArray uriText = uri.toEncoded(QUrl::FullyEncoded);
    g_object_set(sink, "uri", uriText.constData(), nullptr);
    gst_object_unref(sink);
    return sender;
}
}

class SrtProgramReceiverTests final : public QObject {
    Q_OBJECT

private slots:
    void derivesAndroidPairingPassphrase();
    void rejectsMalformedPairingCode();
    void advertisesAndroidDnsSdService();
    void exposesPairingCodeOnlyConnection();
    void receivesEncryptedH264AfterInitialWaitTimeout();
};

void SrtProgramReceiverTests::derivesAndroidPairingPassphrase() {
    QCOMPARE(SrtProgramReceiver::derivePassphrase(QStringLiteral("123456")),
             QStringLiteral("260e766f3a21903eb06282e54199ed39"
                            "bb40879f3599804b7903f3bb564de407"));
}

void SrtProgramReceiverTests::rejectsMalformedPairingCode() {
    QVERIFY(SrtProgramReceiver::derivePassphrase(QStringLiteral("12345")).isEmpty());
    QVERIFY(SrtProgramReceiver::derivePassphrase(QStringLiteral("12a456")).isEmpty());
}

void SrtProgramReceiverTests::advertisesAndroidDnsSdService() {
    const QByteArray packet = DnsSdServiceAdvertiser::buildResponse(
        9001, QStringLiteral("studio-pc.local."),
        {QHostAddress(QStringLiteral("192.168.1.25"))});

    QVERIFY(packet.size() > 12);
    QVERIFY(packet.contains("SMSTUDIO-DESKTOP"));
    QVERIFY(packet.contains("_smstudio-desktop"));
    QVERIFY(packet.contains("studio-pc"));
    QVERIFY(packet.contains(QByteArray::fromHex("2329")));
    QCOMPARE(static_cast<quint8>(packet.at(2)), static_cast<quint8>(0x84));
    QCOMPARE(static_cast<quint8>(packet.at(3)), static_cast<quint8>(0x00));
}

void SrtProgramReceiverTests::exposesPairingCodeOnlyConnection() {
    QVERIFY(SrtProgramReceiver::staticMetaObject.indexOfMethod(
                "connectToAndroid(QString)") >= 0);
    QVERIFY(SrtProgramReceiver::staticMetaObject.indexOfMethod(
                "connectToAndroid(QString,int,QString,QString,int,int,bool)") < 0);
}

void SrtProgramReceiverTests::receivesEncryptedH264AfterInitialWaitTimeout() {
    gst_init(nullptr, nullptr);
    GstElementFactory* encoderFactory = gst_element_factory_find("openh264enc");
    if (!encoderFactory) {
        QSKIP("openh264enc is unavailable; skipping the local SRT video integration test.");
    }
    gst_object_unref(encoderFactory);

    GstElementFactory* sinkFactory = gst_element_factory_find("srtsink");
    if (!sinkFactory) {
        QSKIP("srtsink is unavailable; skipping the local SRT video integration test.");
    }
    gst_object_unref(sinkFactory);

    QUdpSocket portProbe;
    QVERIFY(portProbe.bind(QHostAddress::LocalHost, 0));
    const quint16 port = portProbe.localPort();
    portProbe.close();

    SrtProgramReceiver receiver;
    QString initializationError;
    QVERIFY2(receiver.initialize(&initializationError),
             qPrintable(initializationError));

    SrtListenConfiguration configuration;
    configuration.bindAddress = QStringLiteral("127.0.0.1");
    configuration.port = port;
    configuration.passphrase = SrtProgramReceiver::derivePassphrase(
        QStringLiteral("123456"));
    configuration.connectionTimeoutMs = 1000;

    QSignalSpy frameSpy(&receiver, &SrtProgramReceiver::frameReady);
    QVERIFY(frameSpy.isValid());
    QVERIFY(receiver.listen(configuration, {}, {}));
    QTRY_COMPARE_WITH_TIMEOUT(receiver.status(),
                              QStringLiteral("Waiting for Android SRT Caller"), 10000);

    GstElement* sender = createTestSender(port, configuration.passphrase);
    QVERIFY(sender);
    auto cleanup = qScopeGuard([&receiver, &sender] {
        if (sender) {
            gst_element_set_state(sender, GST_STATE_NULL);
            gst_object_unref(sender);
        }
        receiver.shutdown();
    });

    GstStateChangeReturn startResult =
        gst_element_set_state(sender, GST_STATE_PLAYING);
    QVERIFY(startResult != GST_STATE_CHANGE_FAILURE);

    const bool receivedFrame =
        frameSpy.count() > 0 || frameSpy.wait(10000);
    QImage frame;
    if (receivedFrame) {
        frame = frameSpy.takeFirst().at(0).value<QImage>();
    }

    QVERIFY2(receivedFrame,
             qPrintable(QStringLiteral(
                 "No decoded frame arrived over the encrypted local SRT stream "
                 "(status: %1; error: %2).")
                 .arg(receiver.status(), receiver.errorMessage())));
    QCOMPARE(frame.size(), QSize(320, 240));
    QCOMPARE(receiver.status(), QStringLiteral("Receiving video"));

    const quint64 coalescedBefore = receiver.droppedFrames();
    QThread::msleep(500);
    QTRY_VERIFY_WITH_TIMEOUT(receiver.droppedFrames() > coalescedBefore, 2000);

    gst_element_set_state(sender, GST_STATE_NULL);
    gst_object_unref(sender);
    sender = nullptr;
    QTRY_COMPARE_WITH_TIMEOUT(receiver.status(),
                              QStringLiteral("Waiting for Android SRT Caller"), 10000);
    QTest::qWait(600);
    frameSpy.clear();

    GstElement* reconnectSender = createTestSender(port, configuration.passphrase);
    QVERIFY(reconnectSender);
    auto reconnectCleanup = qScopeGuard([&reconnectSender] {
        if (reconnectSender) {
            gst_element_set_state(reconnectSender, GST_STATE_NULL);
            gst_object_unref(reconnectSender);
        }
    });

    startResult = gst_element_set_state(reconnectSender, GST_STATE_PLAYING);
    QVERIFY(startResult != GST_STATE_CHANGE_FAILURE);
    QTRY_VERIFY_WITH_TIMEOUT(frameSpy.count() > 0, 15000);
    QTRY_COMPARE(receiver.status(), QStringLiteral("Receiving video"));
}

QTEST_GUILESS_MAIN(SrtProgramReceiverTests)
#include "tst_srtprogramreceiver.moc"
