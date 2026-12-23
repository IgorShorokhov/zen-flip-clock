#pragma once

#include <QQuickImageProvider>

namespace zenflip {

class IconProvider : public QQuickImageProvider {
public:
    IconProvider();
    QQuickTextureFactory* requestTexture(const QString& id, QSize* size, const QSize& requestedSize) override;
};

}
