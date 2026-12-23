#include "IconProvider.h"

#include <QColor>
#include <QPainter>
#include <QQuickWindow>
#include <QSvgRenderer>

#include <utility>

namespace zenflip {

namespace {

class IconTexture : public QQuickTextureFactory {
public:
    explicit IconTexture(QImage image) : m_image(std::move(image)) {}

    QSGTexture* createTexture(QQuickWindow* window) const override {
        return window->createTextureFromImage(m_image);
    }
    QSize textureSize() const override { return m_image.size(); }
    int textureByteCount() const override { return static_cast<int>(m_image.sizeInBytes()); }
    QImage image() const override { return m_image; }

private:
    QImage m_image;
};

QImage paintIcon(const QString& name, const QColor& color, const QSize& size) {
    QImage image(size, QImage::Format_RGBA8888_Premultiplied);
    image.fill(Qt::transparent);
    QSvgRenderer svg(QStringLiteral(":/icons/%1.svg").arg(name));
    if (svg.isValid() && color.isValid()) {
        QPainter painter(&image);
        svg.render(&painter);
        painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
        painter.fillRect(image.rect(), color);
    }
    return image;
}

}

IconProvider::IconProvider()
    : QQuickImageProvider(QQuickImageProvider::Texture) {}

QQuickTextureFactory* IconProvider::requestTexture(const QString& id, QSize* size, const QSize& requestedSize) {
    const QString name = id.section(QLatin1Char('/'), 0, 0);
    const QColor color(QLatin1Char('#') + id.section(QLatin1Char('/'), 1, 1));
    const QSize target = requestedSize.isValid() ? requestedSize : QSize(48, 48);
    if (size) {
        *size = target;
    }
    return new IconTexture(paintIcon(name, color, target));
}

}
