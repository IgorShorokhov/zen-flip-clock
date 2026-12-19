#pragma once

#include <QByteArray>
#include <QObject>

namespace zenflip {

class SoundEngine : public QObject {
    Q_OBJECT
public:
    explicit SoundEngine(QObject* parent = nullptr);
    ~SoundEngine() override;

    void playFlip();
    void playChime();

    static QByteArray generateFlipWav();
    static QByteArray generateChimeWav();

private:
    void playPcmBuffer(const QByteArray& wavBytes);
    static QByteArray wrapWav(const QByteArray& pcmData, int sampleRate = 44100);

    QByteArray m_flipWav;
    QByteArray m_chimeWav;
    bool m_audioAvailable = false;
    struct AudioState;
    AudioState* m_audio = nullptr;
};

}
