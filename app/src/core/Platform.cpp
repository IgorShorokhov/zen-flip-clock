#include "Platform.h"

#include <QSysInfo>

#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QGuiApplication>
#include <QJniEnvironment>
#include <QJniObject>
#include <QMetaObject>
#include <QStringList>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace zenflip::platform {

#ifdef Q_OS_ANDROID
namespace {

constexpr const char* kDevice = "io/zenflip/app/Device";

std::function<void(int, const QString&)> g_onStatus;

QJniObject activity() {
    return QNativeInterface::QAndroidApplication::context();
}

void installStatus(JNIEnv*, jclass, jint status, jstring message) {
    const QString text = QJniObject(message).toString();
    QMetaObject::invokeMethod(qApp, [status, text]() {
        if (g_onStatus) {
            g_onStatus(status, text);
        }
    }, Qt::QueuedConnection);
}

}
#endif

QString deviceName() {
#ifdef Q_OS_ANDROID
    const QString model = QJniObject::getStaticObjectField<jstring>("android/os/Build", "MODEL").toString();
    if (!model.isEmpty()) {
        return model;
    }
#endif
    return QSysInfo::prettyProductName();
}

void keepScreenOn(bool on) {
#ifdef Q_OS_ANDROID
    QNativeInterface::QAndroidApplication::runOnAndroidMainThread([on]() {
        constexpr jint flagKeepScreenOn = 0x00000080;
        const QJniObject activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid()) {
            const QJniObject window = activity.callObjectMethod("getWindow", "()Landroid/view/Window;");
            if (window.isValid()) {
                window.callMethod<void>(on ? "addFlags" : "clearFlags", "(I)V", flagKeepScreenOn);
            }
        }
        QJniEnvironment().checkAndClearExceptions();
    });
#else
    Q_UNUSED(on)
#endif
}

Battery battery() {
    Battery out;
#ifdef Q_OS_ANDROID
    const jint raw = QJniObject::callStaticMethod<jint>(
        kDevice, "battery", "(Landroid/content/Context;)I", activity().object());
    if (!QJniEnvironment().checkAndClearExceptions() && raw >= 0) {
        out.charging = raw >= 1000;
        out.percent = raw % 1000;
    }
#endif
    return out;
}

QVariantMap systemPalette() {
    QVariantMap out;
#ifdef Q_OS_ANDROID
    const QString raw = QJniObject::callStaticObjectMethod(
        kDevice, "palette", "(Landroid/content/Context;)Ljava/lang/String;", activity().object()).toString();
    QJniEnvironment().checkAndClearExceptions();
    const QStringList pairs = raw.split(QLatin1Char(';'), Qt::SkipEmptyParts);
    for (const QString& pair : pairs) {
        out.insert(pair.section(QLatin1Char('='), 0, 0), pair.section(QLatin1Char('='), 1));
    }
#endif
    return out;
}

void useWholeScreen() {
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        kDevice, "useWholeScreen", "(Landroid/app/Activity;)V", activity().object());
    QJniEnvironment().checkAndClearExceptions();
#endif
}

QVariantMap safeArea() {
    QVariantMap out;
#ifdef Q_OS_ANDROID
    const QJniObject array = QJniObject::callStaticObjectMethod(
        kDevice, "safeInsets", "(Landroid/app/Activity;)[I", activity().object());
    QJniEnvironment env;
    if (env.checkAndClearExceptions() || !array.isValid()) {
        return out;
    }
    jint edges[6] = {0, 0, 0, 0, 0, 0};
    env->GetIntArrayRegion(array.object<jintArray>(), 0, 6, edges);
    const qreal ratio = qMax(1.0, qGuiApp->devicePixelRatio());
    out.insert(QStringLiteral("left"), edges[0] / ratio);
    out.insert(QStringLiteral("top"), edges[1] / ratio);
    out.insert(QStringLiteral("right"), edges[2] / ratio);
    out.insert(QStringLiteral("bottom"), edges[3] / ratio);
    out.insert(QStringLiteral("bar"), edges[4] / ratio);
    out.insert(QStringLiteral("keyboard"), edges[5] / ratio);
#endif
    return out;
}

bool canInstall() {
#ifdef Q_OS_ANDROID
    const bool allowed = QJniObject::callStaticMethod<jboolean>(
        kDevice, "mayInstall", "(Landroid/content/Context;)Z", activity().object());
    return !QJniEnvironment().checkAndClearExceptions() && allowed;
#else
    return true;
#endif
}

void askInstallPermission() {
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>(
        kDevice, "askInstallPermission", "(Landroid/app/Activity;)V", activity().object());
    QJniEnvironment().checkAndClearExceptions();
#endif
}

QString installPackage(const QString& path, std::function<void(int, const QString&)> onStatus) {
#ifdef Q_OS_ANDROID
    static const bool registered = QJniEnvironment().registerNativeMethods(
        kDevice, {{"installStatus", "(ILjava/lang/String;)V", reinterpret_cast<void*>(installStatus)}});
    if (!registered) {
        return QStringLiteral("Не удалось связаться с установщиком Android");
    }
    g_onStatus = std::move(onStatus);
    const QString error = QJniObject::callStaticObjectMethod(
        kDevice, "install", "(Landroid/app/Activity;Ljava/lang/String;)Ljava/lang/String;",
        activity().object(), QJniObject::fromString(path).object<jstring>()).toString();
    QJniEnvironment().checkAndClearExceptions();
    return error;
#else
    Q_UNUSED(path)
    Q_UNUSED(onStatus)
    return QStringLiteral("Установка доступна только на Android");
#endif
}

}
