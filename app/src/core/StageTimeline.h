#pragma once

#include <QString>
#include <QVariantList>
#include <QVariantMap>

namespace zenflip::stages {

QVariantList collect(const QVariantList& blocks, const QVariantList& events);
QVariantMap evaluate(const QVariantList& stages, int nowSec);
QString switchMessage(const QVariantMap& before, const QVariantMap& after, int elapsedSec);

}
