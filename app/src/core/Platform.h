#pragma once

#include <QString>
#include <QVariantMap>
#include <functional>

namespace zenflip::platform {

struct Battery {
    int percent = -1;
    bool charging = false;
};

QString deviceName();
void keepScreenOn(bool on);
Battery battery();
QVariantMap systemPalette();
void useWholeScreen();
QVariantMap safeArea();

bool canInstall();
void askInstallPermission();
QString installPackage(const QString& path, std::function<void(int, const QString&)> onStatus);

}
