#include "IcsParser.h"

#include <QDateTime>
#include <QHash>
#include <QHostInfo>
#include <QMap>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSet>
#include <QUrl>
#include <QUuid>
#include <QVariantMap>
#include <algorithm>

namespace zenflip {

namespace {

const QHash<QString, QByteArray>& windowsTzMap() {
    static const QHash<QString, QByteArray> map = {
        {QStringLiteral("Russian Standard Time"), "Europe/Moscow"},
        {QStringLiteral("Russia Time Zone 3"), "Europe/Samara"},
        {QStringLiteral("Ekaterinburg Standard Time"), "Asia/Yekaterinburg"},
        {QStringLiteral("N. Central Asia Standard Time"), "Asia/Novosibirsk"},
        {QStringLiteral("UTC"), "UTC"},
        {QStringLiteral("GMT Standard Time"), "Europe/London"},
        {QStringLiteral("W. Europe Standard Time"), "Europe/Berlin"},
        {QStringLiteral("Central Europe Standard Time"), "Europe/Budapest"},
        {QStringLiteral("Romance Standard Time"), "Europe/Paris"},
        {QStringLiteral("E. Europe Standard Time"), "Europe/Chisinau"},
        {QStringLiteral("FLE Standard Time"), "Europe/Kyiv"},
        {QStringLiteral("Turkey Standard Time"), "Europe/Istanbul"},
        {QStringLiteral("Arabian Standard Time"), "Asia/Dubai"},
        {QStringLiteral("West Asia Standard Time"), "Asia/Tashkent"},
        {QStringLiteral("Central Asia Standard Time"), "Asia/Almaty"},
        {QStringLiteral("Eastern Standard Time"), "America/New_York"},
        {QStringLiteral("Central Standard Time"), "America/Chicago"},
        {QStringLiteral("Mountain Standard Time"), "America/Denver"},
        {QStringLiteral("Pacific Standard Time"), "America/Los_Angeles"}
    };
    return map;
}

int weekdayFromCode(const QString& code) {
    if (code == QStringLiteral("MO")) return 1;
    if (code == QStringLiteral("TU")) return 2;
    if (code == QStringLiteral("WE")) return 3;
    if (code == QStringLiteral("TH")) return 4;
    if (code == QStringLiteral("FR")) return 5;
    if (code == QStringLiteral("SA")) return 6;
    if (code == QStringLiteral("SU")) return 7;
    return 0;
}

bool isPublicIpv4(quint32 ip) {
    const quint8 a = (ip >> 24) & 0xFF;
    const quint8 b = (ip >> 16) & 0xFF;
    if (a == 0) return false;
    if (a == 10) return false;
    if (a == 100 && b >= 64 && b <= 127) return false;
    if (a == 127) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && b >= 16 && b <= 31) return false;
    if (a == 192 && b == 0) return false;
    if (a == 192 && b == 168) return false;
    if (a == 198 && (b == 18 || b == 19)) return false;
    if (a >= 224) return false;
    return true;
}

QString unescapeIcs(QString text) {
    text.replace(QStringLiteral("\\N"), QStringLiteral("\n"));
    text.replace(QStringLiteral("\\n"), QStringLiteral("\n"));
    text.replace(QStringLiteral("\\,"), QStringLiteral(","));
    text.replace(QStringLiteral("\\;"), QStringLiteral(";"));
    text.replace(QStringLiteral("\\\\"), QStringLiteral("\\"));
    return text.trimmed();
}

struct ParsedLine {
    QString name;
    QHash<QString, QString> params;
    QString value;
};

ParsedLine splitIcsLine(const QString& line) {
    ParsedLine out;
    bool inQuotes = false;
    int colonAt = -1;
    for (int i = 0; i < line.size(); ++i) {
        const QChar ch = line[i];
        if (ch == QLatin1Char('"')) {
            inQuotes = !inQuotes;
        } else if (ch == QLatin1Char(':') && !inQuotes) {
            colonAt = i;
            break;
        }
    }
    if (colonAt < 0) {
        return out;
    }
    const QString head = line.left(colonAt);
    out.value = line.mid(colonAt + 1);

    QStringList parts;
    QString cur;
    bool inQ = false;
    for (int i = 0; i < head.size(); ++i) {
        const QChar ch = head[i];
        if (ch == QLatin1Char('"')) {
            inQ = !inQ;
            cur.append(ch);
        } else if (ch == QLatin1Char(';') && !inQ) {
            parts.append(cur);
            cur.clear();
        } else {
            cur.append(ch);
        }
    }
    parts.append(cur);

    if (parts.isEmpty()) {
        return out;
    }
    out.name = parts.first().trimmed().toUpper();
    for (int i = 1; i < parts.size(); ++i) {
        const int eq = parts[i].indexOf(QLatin1Char('='));
        if (eq > 0) {
            const QString key = parts[i].left(eq).trimmed().toUpper();
            QString val = parts[i].mid(eq + 1).trimmed();
            if (val.size() >= 2 && val.startsWith(QLatin1Char('"')) && val.endsWith(QLatin1Char('"'))) {
                val = val.mid(1, val.size() - 2);
            }
            out.params.insert(key, val);
        }
    }
    return out;
}

bool parseIcsDateTime(
    const QString& rawInput,
    const QHash<QString, QString>& params,
    const QString& defaultTz,
    QDateTime* outDt,
    bool* outAllDay) {
    const QString raw = rawInput.trimmed();
    static const QRegularExpression dateRe(QStringLiteral("^(\\d{4})(\\d{2})(\\d{2})$"));
    const bool isDate = params.value(QStringLiteral("VALUE")).toUpper() == QStringLiteral("DATE")
                        || dateRe.match(raw).hasMatch();
    const QTimeZone tz = IcsParser::resolveTimeZone(params.value(QStringLiteral("TZID"), defaultTz));

    if (isDate) {
        const auto m = dateRe.match(raw.left(8));
        if (!m.hasMatch()) {
            return false;
        }
        const QDate d(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt());
        if (!d.isValid()) {
            return false;
        }
        *outDt = QDateTime(d, QTime(0, 0), tz);
        *outAllDay = true;
        return true;
    }

    const bool utc = raw.endsWith(QLatin1Char('Z'));
    const QString core = utc ? raw.left(raw.size() - 1) : raw;
    static const QRegularExpression dtRe(QStringLiteral("^(\\d{4})(\\d{2})(\\d{2})T(\\d{2})(\\d{2})(\\d{2})?$"));
    const auto m = dtRe.match(core);
    if (!m.hasMatch()) {
        return false;
    }
    const QDate d(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt());
    const int sec = m.captured(6).isEmpty() ? 0 : m.captured(6).toInt();
    const QTime t(m.captured(4).toInt(), m.captured(5).toInt(), sec);
    if (!d.isValid() || !t.isValid()) {
        return false;
    }
    *outDt = QDateTime(d, t, utc ? QTimeZone::utc() : tz);
    *outAllDay = false;
    return true;
}

qint64 parseDurationSeconds(const QString& spec) {
    static const QRegularExpression re(
        QStringLiteral("^([+-])?P(?:(\\d+)W)?(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:(\\d+)S)?)?$"));
    const auto m = re.match(spec.trimmed());
    if (!m.hasMatch()) {
        return 3600;
    }
    const qint64 sign = (m.captured(1) == QStringLiteral("-")) ? -1 : 1;
    const qint64 weeks = m.captured(2).toLongLong();
    const qint64 days = m.captured(3).toLongLong();
    const qint64 hours = m.captured(4).toLongLong();
    const qint64 mins = m.captured(5).toLongLong();
    const qint64 secs = m.captured(6).toLongLong();
    const qint64 total = ((weeks * 7 + days) * 86400) + hours * 3600 + mins * 60 + secs;
    return total > 0 ? sign * total : 3600;
}

QDate parseRruleUntil(const QString& spec) {
    const QString raw = spec.trimmed();
    if (raw.size() >= 8) {
        bool okY = false, okM = false, okD = false;
        const int y = raw.mid(0, 4).toInt(&okY);
        const int mo = raw.mid(4, 2).toInt(&okM);
        const int d = raw.mid(6, 2).toInt(&okD);
        if (okY && okM && okD) {
            return QDate(y, mo, d);
        }
    }
    return {};
}

QVector<QDate> expandRruleStarts(
    const QDate& origDate,
    const QString& rrule,
    const QDate& windowStart,
    const QDate& windowEnd) {
    if (!origDate.isValid()) {
        return {};
    }
    if (rrule.trimmed().isEmpty()) {
        if (origDate >= windowStart && origDate <= windowEnd) {
            return {origDate};
        }
        return {};
    }
    QHash<QString, QString> parts;
    for (const QString& item : rrule.split(QLatin1Char(';'), Qt::SkipEmptyParts)) {
        const int eq = item.indexOf(QLatin1Char('='));
        if (eq > 0) {
            parts.insert(item.left(eq).trimmed().toUpper(), item.mid(eq + 1).trimmed().toUpper());
        }
    }
    const QString freq = parts.value(QStringLiteral("FREQ"));
    if (freq != QStringLiteral("DAILY") && freq != QStringLiteral("WEEKLY") && freq != QStringLiteral("MONTHLY")) {
        if (origDate >= windowStart && origDate <= windowEnd) {
            return {origDate};
        }
        return {};
    }

    bool okInterval = false;
    int interval = parts.value(QStringLiteral("INTERVAL"), QStringLiteral("1")).toInt(&okInterval);
    if (!okInterval || interval < 1) {
        interval = 1;
    }

    const bool hasCount = parts.contains(QStringLiteral("COUNT"));
    int count = 0;
    if (hasCount) {
        bool okCount = false;
        count = parts.value(QStringLiteral("COUNT")).toInt(&okCount);
        if (!okCount || count < 0) {
            count = 0;
        }
    }

    const QDate until = parts.contains(QStringLiteral("UNTIL"))
                            ? parseRruleUntil(parts.value(QStringLiteral("UNTIL")))
                            : QDate();
    const QDate limitEnd = (until.isValid() && until < windowEnd) ? until : windowEnd;
    if (limitEnd < origDate) {
        return {};
    }

    QVector<int> byDays;
    if (parts.contains(QStringLiteral("BYDAY"))) {
        for (const QString& token : parts.value(QStringLiteral("BYDAY")).split(QLatin1Char(','), Qt::SkipEmptyParts)) {
            if (token.size() >= 2) {
                const int wd = weekdayFromCode(token.right(2));
                if (wd > 0 && !byDays.contains(wd)) {
                    byDays.append(wd);
                }
            }
        }
    }
    std::sort(byDays.begin(), byDays.end());

    QVector<QDate> out;
    if (!hasCount) {
        if (freq == QStringLiteral("DAILY")) {
            const qint64 delta = std::max<qint64>(0, origDate.daysTo(windowStart));
            const qint64 step = (delta / interval) * interval;
            QDate cur = origDate.addDays(step);
            while (cur <= limitEnd) {
                if (cur >= windowStart) {
                    out.append(cur);
                }
                cur = cur.addDays(interval);
            }
            return out;
        }
        if (freq == QStringLiteral("WEEKLY")) {
            QSet<int> wanted;
            if (byDays.isEmpty()) {
                wanted.insert(origDate.dayOfWeek());
            } else {
                for (int wd : byDays) wanted.insert(wd);
            }
            const QDate anchorMonday = origDate.addDays(-(origDate.dayOfWeek() - 1));
            QDate cur = (origDate > windowStart) ? origDate : windowStart;
            while (cur <= limitEnd) {
                const QDate curMonday = cur.addDays(-(cur.dayOfWeek() - 1));
                const qint64 weeks = anchorMonday.daysTo(curMonday) / 7;
                if (weeks % interval == 0 && wanted.contains(cur.dayOfWeek())) {
                    out.append(cur);
                }
                cur = cur.addDays(1);
            }
            return out;
        }
    }

    int seen = 0;
    if (freq == QStringLiteral("DAILY")) {
        QDate cur = origDate;
        while (cur <= limitEnd && (!hasCount || seen < count)) {
            ++seen;
            if (cur >= windowStart) {
                out.append(cur);
            }
            cur = cur.addDays(interval);
        }
    } else if (freq == QStringLiteral("WEEKLY")) {
        const QVector<int> daysWanted = byDays.isEmpty() ? QVector<int>{origDate.dayOfWeek()} : byDays;
        const QDate anchorMonday = origDate.addDays(-(origDate.dayOfWeek() - 1));
        int weekIdx = 0;
        while (true) {
            const QDate weekMonday = anchorMonday.addDays(static_cast<qint64>(weekIdx) * interval * 7);
            if (weekMonday > limitEnd || (hasCount && seen >= count)) {
                break;
            }
            for (int wd : daysWanted) {
                const QDate cand = weekMonday.addDays(wd - 1);
                if (cand < origDate) {
                    continue;
                }
                if (cand > limitEnd || (hasCount && seen >= count)) {
                    break;
                }
                ++seen;
                if (cand >= windowStart) {
                    out.append(cand);
                }
            }
            ++weekIdx;
        }
    } else {
        int monthIdx = 0;
        while (true) {
            const int totalMonths = (origDate.month() - 1) + monthIdx * interval;
            const int year = origDate.year() + totalMonths / 12;
            const int month = (totalMonths % 12) + 1;
            const QDate firstOfMonth(year, month, 1);
            if (firstOfMonth > limitEnd || (hasCount && seen >= count)) {
                break;
            }
            const QDate cand(year, month, origDate.day());
            if (cand.isValid()) {
                if (cand > limitEnd) {
                    break;
                }
                ++seen;
                if (cand >= windowStart) {
                    out.append(cand);
                }
            }
            ++monthIdx;
        }
    }
    return out;
}

QString safeColor(const QString& color, const QString& fallback) {
    static const QRegularExpression re(QStringLiteral("^#[0-9a-fA-F]{3,8}$"));
    const QString trimmed = color.trimmed();
    return re.match(trimmed).hasMatch() ? trimmed : fallback;
}

struct DraftEvent {
    QString uid;
    QString summary;
    QString location;
    QString status;
    QString rrule;
    QString dtStartVal;
    QHash<QString, QString> dtStartParams;
    bool hasStart = false;
    QString dtEndVal;
    QHash<QString, QString> dtEndParams;
    bool hasEnd = false;
    QString duration;
    QStringList exdates;
};

}

IcsParser::IcsParser(QObject* parent)
    : QObject(parent) {
}

bool IcsParser::isPublicAddress(const QHostAddress& address) {
    if (address.isNull() || address.isLoopback() || address.isMulticast() || address.isLinkLocal()) {
        return false;
    }
    if (address.protocol() == QAbstractSocket::IPv4Protocol) {
        return isPublicIpv4(address.toIPv4Address());
    }
    if (address.protocol() == QAbstractSocket::IPv6Protocol) {
        bool isV4Mapped = false;
        const quint32 v4 = address.toIPv4Address(&isV4Mapped);
        if (isV4Mapped) {
            return isPublicIpv4(v4);
        }
        const Q_IPV6ADDR bytes = address.toIPv6Address();
        bool allZero = true;
        for (int i = 0; i < 16; ++i) {
            if (bytes[i] != 0) {
                allZero = false;
                break;
            }
        }
        if (allZero) return false;
        if ((bytes[0] & 0xFE) == 0xFC) return false;
        if (bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80) return false;
        if (bytes[0] == 0xFF) return false;
        if (bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x0D && bytes[3] == 0xB8) return false;
        return true;
    }
    return false;
}

bool IcsParser::validateIcsUrl(
    const QString& rawUrl,
    QString* normalizedOut,
    QString* errorOut,
    bool resolveDns) {
    auto fail = [errorOut](const QString& msg) {
        if (errorOut) *errorOut = msg;
        return false;
    };

    QString text = rawUrl.trimmed();
    if (text.startsWith(QStringLiteral("webcal://"), Qt::CaseInsensitive)) {
        text = QStringLiteral("https://") + text.mid(9);
    }
    if (text.isEmpty() || text.size() > 2048) {
        return fail(QStringLiteral("Укажите корректную HTTPS-ссылку на календарь"));
    }
    for (const QChar ch : text) {
        if (ch.isSpace() || ch.unicode() < 32) {
            return fail(QStringLiteral("Ссылка не должна содержать пробелы"));
        }
    }

    const QUrl url(text, QUrl::StrictMode);
    if (!url.isValid() || url.scheme().toLower() != QStringLiteral("https")) {
        return fail(QStringLiteral("Поддерживаются только ссылки https:// или webcal://"));
    }
    if (!url.userName().isEmpty() || !url.password().isEmpty()) {
        return fail(QStringLiteral("Ссылка не должна содержать логин или пароль"));
    }
    const int port = url.port(-1);
    if (port != -1 && port != 443) {
        return fail(QStringLiteral("Допускается только стандартный порт HTTPS (443)"));
    }

    QString host = url.host().trimmed().toLower();
    while (host.endsWith(QLatin1Char('.'))) {
        host.chop(1);
    }
    if (host.isEmpty()
        || host == QStringLiteral("localhost")
        || host == QStringLiteral("ip6-localhost")
        || host.endsWith(QStringLiteral(".local"))
        || host.endsWith(QStringLiteral(".localhost"))
        || host.endsWith(QStringLiteral(".internal"))) {
        return fail(QStringLiteral("Локальные адреса календаря запрещены"));
    }

    QHostAddress literalAddr;
    if (literalAddr.setAddress(host)) {
        if (!isPublicAddress(literalAddr)) {
            return fail(QStringLiteral("Приватные и локальные IP-адреса запрещены"));
        }
    } else if (resolveDns) {
        const QHostInfo info = QHostInfo::fromName(host);
        if (info.error() != QHostInfo::NoError || info.addresses().isEmpty()) {
            return fail(QStringLiteral("Не удалось разрешить адрес сервера календаря"));
        }
        for (const QHostAddress& addr : info.addresses()) {
            if (!isPublicAddress(addr)) {
                return fail(QStringLiteral("Сервер календаря указывает на приватный адрес"));
            }
        }
    }

    if (normalizedOut) {
        QUrl clean;
        clean.setScheme(QStringLiteral("https"));
        clean.setHost(host);
        if (port == 443) {
            clean.setPort(443);
        }
        clean.setPath(url.path().isEmpty() ? QStringLiteral("/") : url.path());
        clean.setQuery(url.query());
        *normalizedOut = clean.toString();
    }
    return true;
}

QTimeZone IcsParser::resolveTimeZone(const QString& name) {
    const QString cleaned = name.trimmed();
    if (!cleaned.isEmpty()) {
        const auto& wmap = windowsTzMap();
        const QByteArray id = wmap.contains(cleaned) ? wmap.value(cleaned) : cleaned.toUtf8();
        const QTimeZone tz(id);
        if (tz.isValid()) {
            return tz;
        }
    }
    const QTimeZone msk("Europe/Moscow");
    return msk.isValid() ? msk : QTimeZone::utc();
}

QVector<IcsEvent> IcsParser::parseIcs(const QString& text, const QString& defaultTz) {
    QString unfolded = text;
    static const QRegularExpression foldRe(QStringLiteral("\r?\n[ \t]"));
    unfolded.replace(foldRe, QString());

    QString calTz = defaultTz;
    QVector<IcsEvent> events;
    bool inEvent = false;
    DraftEvent cur;

    const QStringList lines = unfolded.split(QRegularExpression(QStringLiteral("\r?\n")));
    for (const QString& rawLine : lines) {
        if (rawLine.isEmpty()) {
            continue;
        }
        const QString upper = rawLine.toUpper();
        if (upper == QStringLiteral("BEGIN:VEVENT")) {
            inEvent = true;
            cur = DraftEvent{};
            continue;
        }
        if (upper == QStringLiteral("END:VEVENT")) {
            if (inEvent && cur.status != QStringLiteral("CANCELLED") && cur.hasStart && !cur.summary.isEmpty()) {
                QDateTime startDt;
                bool allDay = false;
                if (parseIcsDateTime(cur.dtStartVal, cur.dtStartParams, calTz, &startDt, &allDay)) {
                    QDateTime endDt;
                    bool dummyAllDay = false;
                    if (cur.hasEnd && parseIcsDateTime(cur.dtEndVal, cur.dtEndParams, calTz, &endDt, &dummyAllDay)) {
                    } else if (!cur.duration.isEmpty()) {
                        endDt = startDt.addSecs(parseDurationSeconds(cur.duration));
                    } else {
                        endDt = allDay ? startDt.addDays(1) : startDt.addSecs(3600);
                    }
                    if (endDt <= startDt) {
                        endDt = allDay ? startDt.addDays(1) : startDt.addSecs(1800);
                    }
                    IcsEvent ev;
                    ev.uid = cur.uid.isEmpty() ? QUuid::createUuid().toString(QUuid::Id128).left(16) : cur.uid;
                    ev.title = cur.summary;
                    ev.location = cur.location;
                    ev.start = startDt;
                    ev.end = endDt;
                    ev.allDay = allDay;
                    ev.rrule = cur.rrule;
                    ev.exdates = cur.exdates;
                    events.append(ev);
                    if (events.size() >= kMaxEvents) {
                        break;
                    }
                }
            }
            inEvent = false;
            continue;
        }
        const ParsedLine parsed = splitIcsLine(rawLine);
        if (parsed.name.isEmpty()) {
            continue;
        }
        if (!inEvent) {
            if (parsed.name == QStringLiteral("X-WR-TIMEZONE") && !parsed.value.trimmed().isEmpty()) {
                calTz = parsed.value.trimmed();
            }
            continue;
        }
        if (parsed.name == QStringLiteral("UID")) {
            cur.uid = parsed.value.trimmed().left(128);
        } else if (parsed.name == QStringLiteral("SUMMARY")) {
            cur.summary = unescapeIcs(parsed.value).left(160);
        } else if (parsed.name == QStringLiteral("LOCATION")) {
            cur.location = unescapeIcs(parsed.value).left(160);
        } else if (parsed.name == QStringLiteral("STATUS")) {
            cur.status = parsed.value.trimmed().toUpper();
        } else if (parsed.name == QStringLiteral("RRULE")) {
            cur.rrule = parsed.value.trimmed().left(240);
        } else if (parsed.name == QStringLiteral("DTSTART")) {
            cur.dtStartVal = parsed.value;
            cur.dtStartParams = parsed.params;
            cur.hasStart = true;
        } else if (parsed.name == QStringLiteral("DTEND")) {
            cur.dtEndVal = parsed.value;
            cur.dtEndParams = parsed.params;
            cur.hasEnd = true;
        } else if (parsed.name == QStringLiteral("DURATION")) {
            cur.duration = parsed.value.trimmed();
        } else if (parsed.name == QStringLiteral("EXDATE")) {
            for (const QString& part : parsed.value.split(QLatin1Char(','), Qt::SkipEmptyParts)) {
                QDateTime exDt;
                bool exAllDay = false;
                if (parseIcsDateTime(part, parsed.params, calTz, &exDt, &exAllDay)) {
                    cur.exdates.append(exDt.date().toString(Qt::ISODate));
                    cur.exdates.append(exDt.toUTC().toString(Qt::ISODate));
                }
            }
        }
    }
    return events;
}

QVariantList IcsParser::eventsForDate(
    const QVector<IcsEvent>& events,
    const QDate& targetDate,
    const QString& tzName,
    const IcsCalendarMeta& meta) {
    if (!targetDate.isValid()) {
        return {};
    }
    const QTimeZone tz = resolveTimeZone(tzName);
    const QDateTime dayStart(targetDate, QTime(0, 0), tz);
    const QDateTime dayEnd = dayStart.addDays(1);
    const QString calId = meta.id.isEmpty() ? QStringLiteral("cal") : meta.id;
    const QString calName = meta.name.isEmpty() ? QStringLiteral("Календарь") : meta.name;
    const QString calColor = safeColor(meta.color, QStringLiteral("#4C8DF6"));

    QVariantList out;
    for (const IcsEvent& ev : events) {
        if (!ev.start.isValid() || !ev.end.isValid()) {
            continue;
        }
        const QSet<QString> exSet(ev.exdates.begin(), ev.exdates.end());
        if (ev.allDay) {
            const QDate startD = ev.start.date();
            const int spanDays = std::max(1, static_cast<int>(startD.daysTo(ev.end.date())));
            const auto starts = expandRruleStarts(startD, ev.rrule, targetDate.addDays(-(spanDays - 1)), targetDate);
            for (const QDate& occDate : starts) {
                const QString occIso = occDate.toString(Qt::ISODate);
                if (exSet.contains(occIso)) {
                    continue;
                }
                if (occDate <= targetDate && targetDate < occDate.addDays(spanDays)) {
                    QVariantMap item;
                    item.insert(QStringLiteral("id"), QStringLiteral("cal-%1-%2-%3").arg(calId, ev.uid, occIso));
                    item.insert(QStringLiteral("title"), ev.title);
                    item.insert(QStringLiteral("startMin"), 0);
                    item.insert(QStringLiteral("endMin"), 1440);
                    item.insert(QStringLiteral("allDay"), true);
                    item.insert(QStringLiteral("calendarName"), calName);
                    item.insert(QStringLiteral("color"), calColor);
                    item.insert(QStringLiteral("location"), ev.location);
                    out.append(item);
                }
            }
            continue;
        }

        const QTimeZone origTz = ev.start.timeZone().isValid() ? ev.start.timeZone() : tz;
        const qint64 durationSecs = std::max<qint64>(60, ev.start.secsTo(ev.end));
        const int spanDays = std::max(1, static_cast<int>(durationSecs / 86400) + 2);
        const auto starts = expandRruleStarts(ev.start.date(), ev.rrule, targetDate.addDays(-spanDays), targetDate.addDays(1));
        for (const QDate& occDate : starts) {
            const QString occIso = occDate.toString(Qt::ISODate);
            const QDateTime occStart(occDate, ev.start.time(), origTz);
            if (exSet.contains(occIso) || exSet.contains(occStart.toUTC().toString(Qt::ISODate))) {
                continue;
            }
            const QDateTime occLocalStart = occStart.toTimeZone(tz);
            const QDateTime occLocalEnd = occStart.addSecs(durationSecs).toTimeZone(tz);
            if (occLocalEnd <= dayStart || occLocalStart >= dayEnd) {
                continue;
            }
            const QDateTime clipStart = (occLocalStart > dayStart) ? occLocalStart : dayStart;
            const QDateTime clipEnd = (occLocalEnd < dayEnd) ? occLocalEnd : dayEnd;
            const int startMin = static_cast<int>(dayStart.secsTo(clipStart) / 60);
            const int endMin = static_cast<int>(dayStart.secsTo(clipEnd) / 60);
            if (endMin <= startMin) {
                continue;
            }
            QVariantMap item;
            item.insert(QStringLiteral("id"), QStringLiteral("cal-%1-%2-%3").arg(calId, ev.uid, occIso));
            item.insert(QStringLiteral("title"), ev.title);
            item.insert(QStringLiteral("startMin"), qBound(0, startMin, 1439));
            item.insert(QStringLiteral("endMin"), qBound(1, endMin, 1440));
            item.insert(QStringLiteral("allDay"), false);
            item.insert(QStringLiteral("calendarName"), calName);
            item.insert(QStringLiteral("color"), calColor);
            item.insert(QStringLiteral("location"), ev.location);
            out.append(item);
        }
    }

    std::sort(out.begin(), out.end(), [](const QVariant& a, const QVariant& b) {
        const QVariantMap ma = a.toMap();
        const QVariantMap mb = b.toMap();
        const bool allA = ma.value(QStringLiteral("allDay")).toBool();
        const bool allB = mb.value(QStringLiteral("allDay")).toBool();
        if (allA != allB) return allA;
        return ma.value(QStringLiteral("startMin")).toInt() < mb.value(QStringLiteral("startMin")).toInt();
    });
    return out;
}

void IcsParser::fetchIcs(const QString& url, FetchCallback callback) {
    QString normalized;
    QString err;
    if (!validateIcsUrl(url, &normalized, &err, true)) {
        callback(false, QString(), err);
        return;
    }
    fetchHop(normalized, kMaxRedirects, std::move(callback));
}

void IcsParser::fetchHop(const QString& url, int redirectsLeft, FetchCallback callback) {
    QNetworkRequest req{QUrl(url)};
    req.setRawHeader("Accept", "text/calendar, */*");
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setTransferTimeout(kTimeoutMs);

    QNetworkReply* reply = m_nam.get(req);
    auto buffer = std::make_shared<QByteArray>();
    auto tooLarge = std::make_shared<bool>(false);

    connect(reply, &QNetworkReply::readyRead, this, [reply, buffer, tooLarge]() {
        if (*tooLarge) {
            return;
        }
        const QByteArray chunk = reply->readAll();
        if (buffer->size() + chunk.size() > kMaxBytes) {
            *tooLarge = true;
            reply->abort();
            return;
        }
        buffer->append(chunk);
    });

    connect(reply, &QNetworkReply::finished, this, [this, reply, buffer, tooLarge, url, redirectsLeft, callback = std::move(callback)]() mutable {
        reply->deleteLater();
        if (*tooLarge) {
            callback(false, QString(), QStringLiteral("Файл календаря превышает лимит 2 МБ"));
            return;
        }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308) {
            if (redirectsLeft <= 0) {
                callback(false, QString(), QStringLiteral("Слишком много перенаправлений"));
                return;
            }
            const QUrl loc = reply->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
            if (!loc.isValid()) {
                callback(false, QString(), QStringLiteral("Перенаправление без адреса"));
                return;
            }
            const QUrl nextUrl = QUrl(url).resolved(loc);
            QString normalized;
            QString err;
            if (!validateIcsUrl(nextUrl.toString(), &normalized, &err, true)) {
                callback(false, QString(), err);
                return;
            }
            fetchHop(normalized, redirectsLeft - 1, std::move(callback));
            return;
        }
        if (reply->error() != QNetworkReply::NoError || status >= 400) {
            callback(false, QString(), status >= 400
                ? QStringLiteral("Сервер календаря вернул HTTP %1").arg(status)
                : reply->errorString());
            return;
        }
        buffer->append(reply->readAll());
        if (buffer->size() > kMaxBytes) {
            callback(false, QString(), QStringLiteral("Файл календаря превышает лимит 2 МБ"));
            return;
        }
        callback(true, QString::fromUtf8(*buffer), QString());
    });
}

}
