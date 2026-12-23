#include "ClockEngine.h"
#include "PomodoroEngine.h"
#include "SoundEngine.h"
#include "StopwatchEngine.h"
#include "ThemeManager.h"
#include "XmlConfigStore.h"

#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtEndian>
#include <QtTest>

using namespace zenflip;

class TestEngines : public QObject {
    Q_OBJECT

private slots:
    void clockFormatsAndSignals() {
        ClockEngine clock;
        clock.setIs24Hour(true);

        const QDateTime dt1(QDate(2026, 12, 19), QTime(9, 5, 37));
        clock.applyDateTime(dt1);
        QSignalSpy hourSpy(&clock, &ClockEngine::hourChanged);
        QSignalSpy minSpy(&clock, &ClockEngine::minuteChanged);
        QCOMPARE(clock.hourText(), QStringLiteral("09"));
        QCOMPARE(clock.minuteText(), QStringLiteral("05"));
        QCOMPARE(clock.secondText(), QStringLiteral("37"));
        QCOMPARE(clock.ampmText(), QString());
        QCOMPARE(clock.dateText(), QStringLiteral("Сб, 19 дек"));

        clock.setIs24Hour(false);
        QCOMPARE(clock.hourText(), QStringLiteral("09"));
        QCOMPARE(clock.ampmText(), QStringLiteral("AM"));

        clock.applyDateTime(QDateTime(QDate(2026, 12, 19), QTime(14, 59, 59)));
        QCOMPARE(clock.hourText(), QStringLiteral("02"));
        QCOMPARE(clock.ampmText(), QStringLiteral("PM"));

        clock.applyDateTime(QDateTime(QDate(2026, 12, 19), QTime(15, 0, 0)));
        QCOMPARE(minSpy.count(), 2);
        QCOMPARE(hourSpy.count(), 1);

        clock.setIs24Hour(true);
        clock.applyDateTime(QDateTime(QDate(2026, 12, 19), QTime(0, 12, 0)));
        QCOMPARE(clock.hourText(), QStringLiteral("00"));
        clock.setIs24Hour(false);
        QCOMPARE(clock.hourText(), QStringLiteral("12"));
        QCOMPARE(clock.ampmText(), QStringLiteral("AM"));
    }

    void clockOledShiftBounds() {
        ClockEngine clock;
        clock.setOledShiftEnabled(true);
        for (int i = 0; i < 20; ++i) {
            clock.advanceOledShift();
            QVERIFY(clock.oledOffsetX() >= -4.0 && clock.oledOffsetX() <= 4.0);
            QVERIFY(clock.oledOffsetY() >= -4.0 && clock.oledOffsetY() <= 4.0);
        }
        clock.setOledShiftEnabled(false);
        QCOMPARE(clock.oledOffsetX(), 0.0);
        QCOMPARE(clock.oledOffsetY(), 0.0);
    }

    void pomodoroTransitions() {
        PomodoroEngine pomo;
        pomo.setDurations(2, 1, 3, 2);
        QCOMPARE(pomo.phase(), QStringLiteral("work"));
        QCOMPARE(pomo.round(), 1);
        QCOMPARE(pomo.remainingSec(), 120);
        QCOMPARE(pomo.minuteText(), QStringLiteral("02"));
        QCOMPARE(pomo.secondText(), QStringLiteral("00"));

        QSignalSpy finishedSpy(&pomo, &PomodoroEngine::phaseFinished);
        pomo.advanceSeconds(60);
        QCOMPARE(pomo.remainingSec(), 60);
        QVERIFY(qAbs(pomo.progress() - 0.5) < 0.001);

        pomo.advanceSeconds(60);
        QCOMPARE(finishedSpy.count(), 1);
        QCOMPARE(finishedSpy.first().first().toString(), QStringLiteral("work"));
        QCOMPARE(pomo.phase(), QStringLiteral("short_break"));
        QCOMPARE(pomo.round(), 1);

        pomo.skipPhase();
        QCOMPARE(pomo.phase(), QStringLiteral("work"));
        QCOMPARE(pomo.round(), 2);

        pomo.advanceSeconds(120);
        QCOMPARE(pomo.phase(), QStringLiteral("long_break"));
        QCOMPARE(pomo.remainingSec(), 180);

        pomo.skipPhase();
        QCOMPARE(pomo.phase(), QStringLiteral("work"));
        QCOMPARE(pomo.round(), 1);

        pomo.reset();
        QCOMPARE(pomo.running(), false);
        QCOMPARE(pomo.remainingSec(), 120);
    }

    void stopwatchLapsAndFormat() {
        StopwatchEngine sw;
        sw.addElapsedMsForTest(65430);
        QCOMPARE(sw.minuteText(), QStringLiteral("01"));
        QCOMPARE(sw.secondText(), QStringLiteral("05"));
        QCOMPARE(sw.centiText(), QStringLiteral("43"));
        sw.lap();
        sw.addElapsedMsForTest(12340);
        sw.lap();

        const QVariantList laps = sw.laps();
        QCOMPARE(laps.size(), 2);
        QCOMPARE(laps[0].toMap().value(QStringLiteral("index")).toInt(), 1);
        QCOMPARE(laps[0].toMap().value(QStringLiteral("lapText")).toString(), QStringLiteral("01:05.43"));
        QCOMPARE(laps[1].toMap().value(QStringLiteral("lapMs")).toLongLong(), 12340LL);
        QCOMPARE(laps[1].toMap().value(QStringLiteral("totalText")).toString(), QStringLiteral("01:17.77"));

        sw.reset();
        QCOMPARE(sw.elapsedMs(), 0LL);
        QVERIFY(sw.laps().isEmpty());
    }

    void soundSynthesisProducesValidWav() {
        const QByteArray flip = SoundEngine::generateFlipWav();
        const QByteArray chime = SoundEngine::generateChimeWav();

        auto verifyWav = [](const QByteArray& wav) {
            QVERIFY(wav.size() > 100);
            QCOMPARE(wav.left(4), QByteArray("RIFF"));
            QCOMPARE(wav.mid(8, 4), QByteArray("WAVE"));
            QCOMPARE(wav.mid(12, 4), QByteArray("fmt "));
            QCOMPARE(qFromLittleEndian<quint32>(wav.constData() + 24), 44100u);
            QCOMPARE(qFromLittleEndian<quint16>(wav.constData() + 22), 1u);
            QCOMPARE(qFromLittleEndian<quint16>(wav.constData() + 34), 16u);
            bool nonZero = false;
            for (int i = 44; i + 1 < wav.size(); i += 2) {
                if (qFromLittleEndian<qint16>(wav.constData() + i) != 0) {
                    nonZero = true;
                    break;
                }
            }
            QVERIFY(nonZero);
        };
        verifyWav(flip);
        verifyWav(chime);
    }

    void themeManagerXmlAndFallback() {
        ThemeManager mgr;
        QCOMPARE(mgr.availableThemes().size(), 4);
        QCOMPARE(mgr.themeId(), QStringLiteral("amoled"));
        QVERIFY(mgr.setTheme(QStringLiteral("amber")));
        QCOMPARE(mgr.themeId(), QStringLiteral("amber"));
        QVERIFY(!mgr.setTheme(QStringLiteral("nonexistent")));

        const QByteArray xml = R"(
            <themes>
                <theme id="custom" name="Custom" bg="#111111" cardTop="#222222" cardBottom="#111111"
                       cardBorder="#333333" text="#eeeeee" muted="#888888" accent="#00ff00" danger="#ff0000" />
            </themes>
        )";
        QVERIFY(mgr.loadFromXmlData(xml));
        QCOMPARE(mgr.availableThemes().size(), 1);
        QCOMPARE(mgr.themeId(), QStringLiteral("custom"));
    }

    void themeFromSystemPalette() {
        ThemeManager mgr;
        mgr.setSystemPalette({});
        QCOMPARE(mgr.availableThemes().size(), 4);

        QVariantMap roles{{"primary", "#AABBCC"}, {"onSurfaceVariant", "#CCCCCC"}};
        mgr.setSystemPalette(roles);
        QCOMPARE(mgr.availableThemes().size(), 5);
        QCOMPARE(mgr.themeId(), QStringLiteral("amoled"));
        QVERIFY(mgr.setTheme(QStringLiteral("wallpaper")));
        QCOMPARE(mgr.currentTheme().value("primary").toString(), QStringLiteral("#AABBCC"));
        QCOMPARE(mgr.currentTheme().value("bg").toString(), QStringLiteral("#000000"));

        QSignalSpy changed(&mgr, &ThemeManager::themeChanged);
        mgr.setSystemPalette(roles);
        QCOMPARE(changed.count(), 0);
        roles["primary"] = "#112233";
        mgr.setSystemPalette(roles);
        QCOMPARE(changed.count(), 1);
        QCOMPARE(mgr.availableThemes().size(), 5);
        QCOMPARE(mgr.currentTheme().value("accent").toString(), QStringLiteral("#112233"));
    }

    void xmlConfigRoundTripAndSecretIsolation() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());

        const QString fakeKey = QStringLiteral("zfc_ab12cd34ef56gh78");
        {
            XmlConfigStore store(dir.path());
            auto& s = store.mutableSettings();
            s.is24Hour = false;
            s.showSeconds = true;
            s.ambientDim = 0.95;
            s.themeId = QStringLiteral("carbon");
            s.apiBaseUrl = QStringLiteral("https://example.invalid");
            s.pomodoroWorkMin = 50;
            s.pomodoroRoundsTotal = 6;
            QVERIFY(store.save());
            QVERIFY(store.setApiKey(fakeKey));
        }

        QFile settingsFile(dir.filePath(QStringLiteral("settings.xml")));
        QVERIFY(settingsFile.open(QIODevice::ReadOnly));
        const QByteArray xmlData = settingsFile.readAll();
        QVERIFY(!xmlData.contains(fakeKey.toUtf8()));

        {
            QFile secretFile(dir.filePath(QStringLiteral("api_key.secret")));
            QVERIFY(secretFile.exists());
#ifdef Q_OS_UNIX
            const auto perms = secretFile.permissions();
            QVERIFY(!(perms & QFileDevice::ReadGroup));
            QVERIFY(!(perms & QFileDevice::ReadOther));
#endif
        }

        {
            XmlConfigStore loaded(dir.path());
            QVERIFY(loaded.load());
            QCOMPARE(loaded.settings().is24Hour, false);
            QCOMPARE(loaded.settings().showSeconds, true);
            QVERIFY(qAbs(loaded.settings().ambientDim - 0.7) < 0.001);
            QCOMPARE(loaded.settings().themeId, QStringLiteral("carbon"));
            QCOMPARE(loaded.settings().pomodoroWorkMin, 50);
            QCOMPARE(loaded.settings().pomodoroRoundsTotal, 6);
            QVERIFY(loaded.hasApiKey());
            QCOMPARE(loaded.apiKey(), fakeKey);

            loaded.clearApiKey();
            QVERIFY(!loaded.hasApiKey());
        }
    }
};

QTEST_MAIN(TestEngines)
#include "test_engines.moc"
