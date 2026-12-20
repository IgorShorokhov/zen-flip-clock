#include "Platform.h"

#include <QSysInfo>

#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QJniEnvironment>
#include <QJniObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace zenflip::platform {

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

}
