#include "AppController.h"
#include "IconProvider.h"
#include "core/Platform.h"

#include <QCommandLineOption>
#include <QCommandLineParser>
#include <QDesktopServices>
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QInputMethod>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSize>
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
    int viewIndex = 0;
    QString scene;
    bool triggerFlip = false;
    bool showSeconds = false;
    QSize size;
    int delayMs = 760;
};

void scheduleScreenshots(QQuickWindow* window, zenflip::AppController* controller, const QString& outDir, QSize phone) {
    QDir().mkpath(outDir);
    controller->populateDemoDataIfEmpty();

    QList<ShotStep> steps;
    const auto both = [&steps, phone](const QString& name, int view, const QString& scene, bool seconds = false) {
        steps.append({name + QStringLiteral(".png"), view, scene, false, seconds, phone});
        steps.append({name + QStringLiteral("_landscape.png"), view, scene, false, seconds, phone.transposed()});
    };
    both(QStringLiteral("stopwatch"), 0, {});
    both(QStringLiteral("clock"), 1, {});
    both(QStringLiteral("clock_bare"), 1, QStringLiteral("bare"));
    both(QStringLiteral("clock_seconds"), 1, QStringLiteral("bare"), true);
    both(QStringLiteral("clock_quick"), 1, QStringLiteral("quick"));
    both(QStringLiteral("pomodoro"), 2, {});
    both(QStringLiteral("now"), 3, {});
    both(QStringLiteral("day"), 4, {});
    both(QStringLiteral("editor"), 4, QStringLiteral("editor"));
    both(QStringLiteral("tasks"), 5, {});
    both(QStringLiteral("chat"), 6, {});
    both(QStringLiteral("toast"), 6, QStringLiteral("toast"));
    both(QStringLiteral("settings"), 4, QStringLiteral("settings"));
    both(QStringLiteral("settings_clock"), 4, QStringLiteral("settings:clock"));
    both(QStringLiteral("settings_pomodoro"), 4, QStringLiteral("settings:pomodoro"));
    both(QStringLiteral("settings_update"), 4, QStringLiteral("settings:update"));
    steps.append({QStringLiteral("clock_flip.png"), 1, QStringLiteral("bare"), true, false, phone.transposed(), 270});
    both(QStringLiteral("stopwatch_laps"), 0, QStringLiteral("laps"));
    both(QStringLiteral("pomodoro_running"), 2, QStringLiteral("running"));

    auto runStep = std::make_shared<std::function<void(int)>>();
    *runStep = [window, controller, outDir, steps, runStep](int index) {
        if (index >= steps.size()) {
            QGuiApplication::exit(0);
            return;
        }
        const ShotStep& step = steps[index];
        controller->setShowSeconds(step.showSeconds);
        if (window->size() != step.size) {
            window->resize(step.size);
        }
        if (step.scene == QStringLiteral("laps") && !controller->stopwatchRunning()) {
            controller->toggleStopwatch();
            for (int lap = 0; lap < 4; ++lap) {
                QTimer::singleShot(100 + lap * 90, controller, &zenflip::AppController::lapStopwatch);
            }
        }
        if (step.scene == QStringLiteral("running") && !controller->pomodoroRunning()) {
            controller->setPomodoroDurations(1, 1, 1, 4);
            controller->skipPomodoroPhase();
            controller->skipPomodoroPhase();
            controller->togglePomodoro();
        }
        QTimer::singleShot(60, controller, [controller, step]() {
            controller->setScreenshotState(step.viewIndex, step.scene, step.triggerFlip);
        });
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
    app.setApplicationVersion(QStringLiteral(ZENFLIP_VERSION));

#ifdef ZENFLIP_HAS_QUICKCONTROLS2
    QQuickStyle::setStyle(QStringLiteral("Basic"));
#endif

    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/BarlowCondensed-Light.ttf"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/BarlowCondensed-Medium.ttf"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/ZenFlipSans-Regular.ttf"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/ZenFlipSans-Medium.ttf"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/ZenFlipSans-SemiBold.ttf"));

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
    QCommandLineOption screenshotSizeOption(
        QStringLiteral("screenshot-size"),
        QStringLiteral("Portrait size of the screenshots, for example 360x640."),
        QStringLiteral("size"), QStringLiteral("412x915"));
    QCommandLineOption screenshotThemeOption(
        QStringLiteral("screenshot-theme"),
        QStringLiteral("Theme id for the screenshots."),
        QStringLiteral("id"), QStringLiteral("amoled"));
    parser.addOption(screenshotOption);
    parser.addOption(screenshotSizeOption);
    parser.addOption(screenshotThemeOption);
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
    engine.addImageProvider(QStringLiteral("icon"), new zenflip::IconProvider);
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

#ifdef Q_OS_ANDROID
    if (auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().first())) {
        window->showFullScreen();
        QObject::connect(window, &QWindow::widthChanged, &controller, &zenflip::AppController::watchSafeArea);
        QObject::connect(window, &QWindow::heightChanged, &controller, &zenflip::AppController::watchSafeArea);
    }
    QObject::connect(QGuiApplication::inputMethod(), &QInputMethod::visibleChanged, &controller, &zenflip::AppController::watchSafeArea);
    QObject::connect(QGuiApplication::inputMethod(), &QInputMethod::keyboardRectangleChanged, &controller, &zenflip::AppController::watchSafeArea);
    zenflip::platform::useWholeScreen();
    controller.watchSafeArea();
#endif

    if (!screenshotDir.isEmpty()) {
        auto* window = qobject_cast<QQuickWindow*>(engine.rootObjects().first());
        if (!window) {
            return -1;
        }
        const QStringList parts = parser.value(screenshotSizeOption).split(QLatin1Char('x'));
        const QSize phone(parts.value(0).toInt(), parts.value(1).toInt());
        controller.setTheme(parser.value(screenshotThemeOption));
        window->resize(phone);
        window->show();
        scheduleScreenshots(window, &controller, screenshotDir, phone);
    }

    return app.exec();
}
