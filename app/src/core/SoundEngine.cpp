#include "SoundEngine.h"

#include <QtEndian>
#include <algorithm>
#include <cmath>
#include <cstdint>

#ifdef ZENFLIP_HAS_MULTIMEDIA
#include <QAudioDevice>
#include <QAudioFormat>
#include <QAudioSink>
#include <QBuffer>
#include <QMediaDevices>
#endif

namespace zenflip {

namespace {

constexpr int kSampleRate = 44100;
constexpr double kPi = 3.14159265358979323846;

void appendSample(QByteArray& pcm, double value) {
    const double clamped = std::clamp(value, -1.0, 1.0);
    const auto sample = static_cast<qint16>(std::lround(clamped * 32767.0));
    char bytes[2];
    qToLittleEndian<qint16>(sample, bytes);
    pcm.append(bytes, 2);
}

double pseudoNoise(std::uint32_t& state) {
    state = state * 1664525u + 1013904223u;
    const auto v = static_cast<double>(state >> 8) / static_cast<double>(0x01000000u);
    return v * 2.0 - 1.0;
}

}

struct SoundEngine::AudioState {
#ifdef ZENFLIP_HAS_MULTIMEDIA
    QAudioSink* sink = nullptr;
    QBuffer* buffer = nullptr;
    QByteArray pcmBytes;
#endif
};

SoundEngine::SoundEngine(QObject* parent)
    : QObject(parent)
    , m_flipWav(generateFlipWav())
    , m_chimeWav(generateChimeWav())
    , m_audio(new AudioState()) {
#ifdef ZENFLIP_HAS_MULTIMEDIA
    const QAudioDevice device = QMediaDevices::defaultAudioOutput();
    m_audioAvailable = !device.isNull();
#else
    m_audioAvailable = false;
#endif
}

SoundEngine::~SoundEngine() {
#ifdef ZENFLIP_HAS_MULTIMEDIA
    if (m_audio) {
        if (m_audio->sink) {
            m_audio->sink->stop();
            delete m_audio->sink;
        }
        delete m_audio->buffer;
    }
#endif
    delete m_audio;
}

void SoundEngine::playFlip() {
    playPcmBuffer(m_flipWav);
}

void SoundEngine::playChime() {
    playPcmBuffer(m_chimeWav);
}

void SoundEngine::playPcmBuffer(const QByteArray& wavBytes) {
    if (!m_audioAvailable || wavBytes.size() <= 44) {
        return;
    }
#ifdef ZENFLIP_HAS_MULTIMEDIA
    const QAudioDevice device = QMediaDevices::defaultAudioOutput();
    if (device.isNull()) {
        return;
    }
    QAudioFormat format;
    format.setSampleRate(kSampleRate);
    format.setChannelCount(1);
    format.setSampleFormat(QAudioFormat::Int16);
    if (!device.isFormatSupported(format)) {
        return;
    }
    if (m_audio->sink) {
        m_audio->sink->stop();
        delete m_audio->sink;
        m_audio->sink = nullptr;
    }
    delete m_audio->buffer;
    m_audio->buffer = nullptr;

    m_audio->pcmBytes = wavBytes.mid(44);
    m_audio->buffer = new QBuffer(&m_audio->pcmBytes);
    if (!m_audio->buffer->open(QIODevice::ReadOnly)) {
        return;
    }
    m_audio->sink = new QAudioSink(device, format, this);
    m_audio->sink->setVolume(0.7f);
    m_audio->sink->start(m_audio->buffer);
#endif
}

QByteArray SoundEngine::generateFlipWav() {
    const int totalSamples = static_cast<int>(kSampleRate * 0.048);
    QByteArray pcm;
    pcm.reserve(totalSamples * 2);

    std::uint32_t rng = 0x5A454E46u;
    double lpState = 0.0;

    for (int i = 0; i < totalSamples; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(kSampleRate);
        const double rawNoise = pseudoNoise(rng);
        lpState = lpState * 0.65 + rawNoise * 0.35;

        const double snap1 = std::exp(-t * 210.0) * (0.55 * std::sin(2.0 * kPi * 195.0 * t) + 0.32 * lpState);
        double snap2 = 0.0;
        if (t >= 0.017) {
            const double t2 = t - 0.017;
            snap2 = std::exp(-t2 * 260.0) * (0.38 * std::sin(2.0 * kPi * 145.0 * t2) + 0.25 * lpState);
        }
        const double sample = (snap1 + snap2) * 0.85;
        appendSample(pcm, sample);
    }

    return wrapWav(pcm, kSampleRate);
}

QByteArray SoundEngine::generateChimeWav() {
    const int totalSamples = static_cast<int>(kSampleRate * 0.78);
    QByteArray pcm;
    pcm.reserve(totalSamples * 2);

    for (int i = 0; i < totalSamples; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(kSampleRate);
        const double attack = std::min(1.0, t / 0.008);
        const double env1 = std::exp(-t * 3.8);
        const double env2 = std::exp(-t * 6.5);
        const double env3 = std::exp(-t * 9.5);
        const double tone =
            0.55 * env1 * std::sin(2.0 * kPi * 523.25 * t) +
            0.22 * env2 * std::sin(2.0 * kPi * 1046.50 * t) +
            0.09 * env3 * std::sin(2.0 * kPi * 1567.98 * t);
        appendSample(pcm, attack * tone * 0.75);
    }

    return wrapWav(pcm, kSampleRate);
}

QByteArray SoundEngine::wrapWav(const QByteArray& pcmData, int sampleRate) {
    const auto dataSize = static_cast<quint32>(pcmData.size());
    const quint32 riffSize = 36u + dataSize;
    const quint16 audioFormat = 1u;
    const quint16 channels = 1u;
    const quint16 bitsPerSample = 16u;
    const quint32 byteRate = static_cast<quint32>(sampleRate) * channels * (bitsPerSample / 8u);
    const quint16 blockAlign = channels * (bitsPerSample / 8u);
    const quint32 fmtSize = 16u;

    QByteArray wav;
    wav.reserve(44 + pcmData.size());
    wav.append("RIFF", 4);
    auto appendU32 = [&wav](quint32 v) {
        char b[4];
        qToLittleEndian<quint32>(v, b);
        wav.append(b, 4);
    };
    auto appendU16 = [&wav](quint16 v) {
        char b[2];
        qToLittleEndian<quint16>(v, b);
        wav.append(b, 2);
    };
    appendU32(riffSize);
    wav.append("WAVE", 4);
    wav.append("fmt ", 4);
    appendU32(fmtSize);
    appendU16(audioFormat);
    appendU16(channels);
    appendU32(static_cast<quint32>(sampleRate));
    appendU32(byteRate);
    appendU16(blockAlign);
    appendU16(bitsPerSample);
    wav.append("data", 4);
    appendU32(dataSize);
    wav.append(pcmData);
    return wav;
}

}
