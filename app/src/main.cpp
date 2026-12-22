#include "AppController.h"

#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QDesktopServices>
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <memory>

#ifdef ZENFLIP_HAS_QUICKCONTROLS2
#include <QQuickStyle>
#endif

namespace {

struct ShotStep {
    QString filename;
    int viewIndex;
    bool settingsOpen;
    bool triggerFlip;
    bool showSeconds;
    int width;
    int height;
    int delayMs;
};

void scheduleScreenshots(QQuickWindow* window, zenflip::AppController* controller, const QString& outDir) {
    QDir().mkpath(outDir);
    controller->populateDemoDataIfEmpty();

    QList<ShotStep> steps;
    const QList<QPair<QString, int>> views = {
        {QStringLiteral("stopwatch"), 0}, {QStringLiteral("clock"), 1}, {QStringLiteral("pomodoro"), 2},
        {QStringLiteral("now"), 3}, {QStringLiteral("day"), 4}, {QStringLiteral("planner"), 5}
    };
    for (const auto& view : views) {
        steps.append({view.first + QStringLiteral(".png"), view.second, false, false, false, 390, 844, 620});
        steps.append({view.first + QStringLiteral("_landscape.png"), view.second, false, false, false, 844, 390, 620});
    }
    steps.append({QStringLiteral("clock_seconds.png"), 1, false, false, true, 390, 844, 620});
    steps.append({QStringLiteral("clock_seconds_landscape.png"), 1, false, false, true, 844, 390, 620});
    steps.append({QStringLiteral("clock_flip.png"), 1, false, true, false, 844, 390, 210});
    steps.append({QStringLiteral("settings.png"), 1, true, false, false, 390, 844, 620});
    steps.append({QStringLiteral("settings_landscape.png"), 1, true, false, false, 844, 390, 620});

    auto runStep = std::make_shared<std::function<void(int)>>();
    *runStep = [window, controller, outDir, steps, runStep](int index) {
        if (index >= steps.size()) {
            QGuiApplication::exit(0);
            return;
        }
        const ShotStep& step = steps[index];
        controller->setShowSeconds(step.showSeconds);
        if (window->width() != step.width || window->height() != step.height) {
            window->resize(step.width, step.height);
        }
        controller->setScreenshotState(step.viewIndex, step.settingsOpen, step.triggerFlip);
        QTimer::singleShot(step.delayMs, window, [window, outDir, step, index, runStep]() {
            const QImage img = window->grabWindow();
            img.save(QDir(outDir).filePath(step.filename), "PNG");
            (*runStep)(index + 1);
        });
    };

    QTimer::singleShot(450, window, [runStep]() {
        (*runStep)(0);
    });
}

}

int main(int argc, char* argv[]) {
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("ZenFlip"));
    app.setWindowIcon(QIcon(QStringLiteral(":/logo/zenflip-256.png")));
    app.setOrganizationName(QStringLiteral("ZenFlip"));
    app.setApplicationVersion(QStringLiteral("1.2.0"));

#ifdef ZENFLIP_HAS_QUICKCONTROLS2
    QQuickStyle::setStyle(QStringLiteral("Basic"));
#endif

    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/BarlowCondensed-Light.ttf"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/BarlowCondensed-Medium.ttf"));

    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    QCommandLineOption screenshotOption(
        QStringLiteral("screenshot-dir"),
        QStringLiteral("Capture verification screenshots to directory and exit."),
        QStringLiteral("dir"));
    QCommandLineOption dataDirOption(
        QStringLiteral("data-dir"),
        QStringLiteral("Override XML storage directory."),
        QStringLiteral("dir"));
    parser.addOption(screenshotOption);
    parser.addOption(dataDirOption);
    parser.process(app);

    const QString screenshotDir = parser.value(screenshotOption);
    QString dataDir = parser.value(dataDirOption);
    QTemporaryDir isolatedTemp;
    if (!screenshotDir.isEmpty() && dataDir.isEmpty() && isolatedTemp.isValid()) {
        dataDir = isolatedTemp.path();
    }

    zenflip::AppController controller(dataDir);

    QDesktopServices::setUrlHandler(QStringLiteral("zenflip"), &controller, "openLink");

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("app"), &controller);

    const QUrl mainUrl(QStringLiteral("qrc:/qml/Main.qml"));
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QGuiApplication::exit(-1); },
        Qt::QueuedConnection);

    engine.load(mainUrl);
    if (engine.rootObjects().isEmpty()) {
        return -1;
    }

    if (!screenshotDir.isEmpty()) {
        auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().first());
        if (!window) {
            return -1;
        }
        window->resize(390, 844);
        window->show();
        scheduleScreenshots(window, &controller, screenshotDir);
    }

    return app.exec();
}
