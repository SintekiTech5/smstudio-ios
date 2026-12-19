#pragma once

#include <QByteArray>
#include <QString>

struct EncodedVideoPacket {
    QByteArray data;
    qint64 presentationTimeUs = -1;
    QString codec;
};

struct PcmAudioPacket {
    QByteArray data;
    qint64 presentationTimeUs = -1;
    int sampleRate = 0;
    int channels = 0;
    int bitsPerSample = 0;
};
