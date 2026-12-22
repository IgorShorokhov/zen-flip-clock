#include "PlannerStore.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>
#include <algorithm>

#ifdef Q_OS_UNIX
#include <sys/stat.h>
#endif

namespace zenflip {

namespace {

bool isIsoDate(const QString& text) {
    return QDate::fromString(text, Qt::ISODate).isValid() && text.size() == 10;
}

bool parseBool(const QString& val, bool fallback = false) {
    const QString lower = val.trimmed().toLower();
    if (lower == QStringLiteral("true") || lower == QStringLiteral("1")) return true;
    if (lower == QStringLiteral("false") || lower == QStringLiteral("0")) return false;
    return fallback;
}

QString boolStr(bool v) {
    return v ? QStringLiteral("true") : QStringLiteral("false");
}

QVariantMap blockToMap(const DayBlock& b) {
    QVariantMap m;
    m.insert(QStringLiteral("id"), b.id);
    m.insert(QStringLiteral("title"), b.title);
    m.insert(QStringLiteral("startMin"), b.startMin);
    m.insert(QStringLiteral("endMin"), b.endMin);
    m.insert(QStringLiteral("category"), b.category);
    m.insert(QStringLiteral("done"), b.done);
    m.insert(QStringLiteral("notes"), b.notes);
    return m;
}

QVariantMap taskToMap(const PlannerTask& t) {
    QVariantMap m;
    m.insert(QStringLiteral("id"), t.id);
    m.insert(QStringLiteral("title"), t.title);
    m.insert(QStringLiteral("done"), t.done);
    m.insert(QStringLiteral("priority"), t.priority);
    m.insert(QStringLiteral("dueDate"), t.dueDate);
    m.insert(QStringLiteral("estMin"), t.estMin);
    return m;
}

QVariantMap calendarToMap(const CalendarSource& c) {
    QVariantMap m;
    m.insert(QStringLiteral("id"), c.id);
    m.insert(QStringLiteral("name"), c.name);
    m.insert(QStringLiteral("url"), c.url);
    m.insert(QStringLiteral("color"), c.color);
    m.insert(QStringLiteral("enabled"), c.enabled);
    m.insert(QStringLiteral("lastSync"), c.lastSync);
    m.insert(QStringLiteral("lastError"), c.lastError);
    m.insert(QStringLiteral("eventCount"), c.eventCount);
    return m;
}

QVariantMap messageToMap(const ChatMessage& msg) {
    QVariantList actions;
    for (const ChatAction& a : msg.actions) {
        QVariantMap am;
        am.insert(QStringLiteral("id"), a.id);
        am.insert(QStringLiteral("type"), a.type);
        am.insert(QStringLiteral("summary"), a.summary);
        am.insert(QStringLiteral("payload"), a.payload);
        actions.append(am);
    }
    QVariantMap m;
    m.insert(QStringLiteral("id"), msg.id);
    m.insert(QStringLiteral("role"), msg.role);
    m.insert(QStringLiteral("text"), msg.text);
    m.insert(QStringLiteral("timestamp"), msg.timestamp);
    m.insert(QStringLiteral("model"), msg.model);
    m.insert(QStringLiteral("fallbackUsed"), msg.fallbackUsed);
    m.insert(QStringLiteral("actions"), actions);
    m.insert(QStringLiteral("appliedState"), msg.appliedState);
    return m;
}

}

PlannerStore::PlannerStore(const QString& storageDir, QObject* parent)
    : QObject(parent)
    , m_storageDir(storageDir.trimmed())
    , m_selectedDate(QDate::currentDate().toString(Qt::ISODate)) {
    if (m_storageDir.isEmpty()) {
        m_storageDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    }
    if (m_storageDir.isEmpty()) {
        m_storageDir = QDir::homePath() + QStringLiteral("/.zenflip");
    }
    QDir().mkpath(m_storageDir);
#ifdef Q_OS_UNIX
    ::chmod(m_storageDir.toLocal8Bit().constData(), 0700);
#endif
}

QString PlannerStore::plannerPath() const {
    return QDir(m_storageDir).filePath(QStringLiteral("planner.xml"));
}

QString PlannerStore::normalizeCategory(const QString& category) {
    static const QStringList known = {
        QStringLiteral("deep"), QStringLiteral("study"), QStringLiteral("meeting"), QStringLiteral("sport"),
        QStringLiteral("health"), QStringLiteral("routine"), QStringLiteral("rest"), QStringLiteral("other")
    };
    const QString lower = category.trimmed().toLower();
    if (lower == QStringLiteral("break")) return QStringLiteral("rest");
    if (lower == QStringLiteral("admin")) return QStringLiteral("routine");
    return known.contains(lower) ? lower : QStringLiteral("other");
}

QString PlannerStore::makeId() {
    return QUuid::createUuid().toString(QUuid::Id128).left(12);
}

QString PlannerStore::formatMinutes(int minutes) {
    const int clamped = qBound(0, minutes, 1440);
    return QStringLiteral("%1:%2")
        .arg(clamped / 60, 2, 10, QLatin1Char('0'))
        .arg(clamped % 60, 2, 10, QLatin1Char('0'));
}

bool PlannerStore::load() {
    QFile file(plannerPath());
    if (!file.exists() || !file.open(QIODevice::ReadOnly)) {
        return false;
    }
    QXmlStreamReader xml(&file);
    bool ok = false;
    while (!xml.atEnd()) {
        if (xml.readNext() == QXmlStreamReader::StartElement && xml.name() == QLatin1String("planner")) {
            ok = readPlannerElement(xml);
            break;
        }
    }
    return ok && !xml.hasError();
}

bool PlannerStore::save() const {
    QDir().mkpath(m_storageDir);
    QSaveFile file(plannerPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    QXmlStreamWriter xml(&file);
    xml.setAutoFormatting(true);
    xml.setAutoFormattingIndent(2);
    xml.writeStartDocument();
    writePlannerElement(xml);
    xml.writeEndDocument();
    if (!file.commit()) {
        return false;
    }
    QFile::setPermissions(plannerPath(), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
#ifdef Q_OS_UNIX
    ::chmod(plannerPath().toLocal8Bit().constData(), 0600);
#endif
    return true;
}

void PlannerStore::writePlannerElement(QXmlStreamWriter& xml) const {
    xml.writeStartElement(QStringLiteral("planner"));
    xml.writeAttribute(QStringLiteral("version"), QStringLiteral("1"));

    xml.writeStartElement(QStringLiteral("sync"));
    xml.writeAttribute(QStringLiteral("person"), m_personId);
    xml.writeAttribute(QStringLiteral("rev"), QString::number(m_rev));
    xml.writeAttribute(QStringLiteral("lastEdit"), QString::number(m_lastEditSeq));
    for (auto it = m_pending.constBegin(); it != m_pending.constEnd(); ++it) {
        xml.writeStartElement(QStringLiteral("pending"));
        xml.writeAttribute(QStringLiteral("key"), it.key());
        xml.writeAttribute(QStringLiteral("at"), QString::number(it.value()));
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeStartElement(QStringLiteral("days"));
    for (auto it = m_days.constBegin(); it != m_days.constEnd(); ++it) {
        if (it.value().isEmpty()) {
            continue;
        }
        xml.writeStartElement(QStringLiteral("day"));
        xml.writeAttribute(QStringLiteral("date"), it.key());
        for (const DayBlock& b : it.value()) {
            xml.writeStartElement(QStringLiteral("block"));
            xml.writeAttribute(QStringLiteral("id"), b.id);
            xml.writeAttribute(QStringLiteral("title"), b.title);
            xml.writeAttribute(QStringLiteral("startMin"), QString::number(b.startMin));
            xml.writeAttribute(QStringLiteral("endMin"), QString::number(b.endMin));
            xml.writeAttribute(QStringLiteral("category"), b.category);
            xml.writeAttribute(QStringLiteral("done"), boolStr(b.done));
            if (!b.notes.isEmpty()) {
                xml.writeCharacters(b.notes);
            }
            xml.writeEndElement();
        }
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeStartElement(QStringLiteral("tasks"));
    for (const PlannerTask& t : m_tasks) {
        xml.writeStartElement(QStringLiteral("task"));
        xml.writeAttribute(QStringLiteral("id"), t.id);
        xml.writeAttribute(QStringLiteral("title"), t.title);
        xml.writeAttribute(QStringLiteral("done"), boolStr(t.done));
        xml.writeAttribute(QStringLiteral("priority"), QString::number(t.priority));
        xml.writeAttribute(QStringLiteral("dueDate"), t.dueDate);
        xml.writeAttribute(QStringLiteral("estMin"), QString::number(t.estMin));
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeStartElement(QStringLiteral("calendars"));
    for (const CalendarSource& c : m_calendars) {
        xml.writeStartElement(QStringLiteral("calendar"));
        xml.writeAttribute(QStringLiteral("id"), c.id);
        xml.writeAttribute(QStringLiteral("name"), c.name);
        xml.writeAttribute(QStringLiteral("url"), c.url);
        xml.writeAttribute(QStringLiteral("color"), c.color);
        xml.writeAttribute(QStringLiteral("enabled"), boolStr(c.enabled));
        xml.writeAttribute(QStringLiteral("lastSync"), c.lastSync);
        xml.writeAttribute(QStringLiteral("lastError"), c.lastError);
        xml.writeAttribute(QStringLiteral("eventCount"), QString::number(c.eventCount));
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeStartElement(QStringLiteral("calendarCache"));
    for (auto it = m_calendarCache.constBegin(); it != m_calendarCache.constEnd(); ++it) {
        if (it.value().isEmpty()) {
            continue;
        }
        xml.writeStartElement(QStringLiteral("cache"));
        xml.writeAttribute(QStringLiteral("calendarId"), it.key());
        for (const IcsEvent& ev : it.value()) {
            xml.writeStartElement(QStringLiteral("event"));
            xml.writeAttribute(QStringLiteral("uid"), ev.uid);
            xml.writeAttribute(QStringLiteral("title"), ev.title);
            xml.writeAttribute(QStringLiteral("location"), ev.location);
            xml.writeAttribute(QStringLiteral("start"), ev.start.toString(Qt::ISODate));
            xml.writeAttribute(QStringLiteral("end"), ev.end.toString(Qt::ISODate));
            xml.writeAttribute(QStringLiteral("allDay"), boolStr(ev.allDay));
            if (!ev.rrule.isEmpty()) {
                xml.writeAttribute(QStringLiteral("rrule"), ev.rrule);
            }
            if (!ev.exdates.isEmpty()) {
                xml.writeAttribute(QStringLiteral("exdates"), ev.exdates.join(QLatin1Char(',')));
            }
            xml.writeEndElement();
        }
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeStartElement(QStringLiteral("chat"));
    for (const ChatMessage& msg : m_chatMessages) {
        xml.writeStartElement(QStringLiteral("message"));
        xml.writeAttribute(QStringLiteral("id"), msg.id);
        xml.writeAttribute(QStringLiteral("role"), msg.role);
        xml.writeAttribute(QStringLiteral("timestamp"), msg.timestamp);
        xml.writeAttribute(QStringLiteral("model"), msg.model);
        xml.writeAttribute(QStringLiteral("fallbackUsed"), boolStr(msg.fallbackUsed));
        xml.writeAttribute(QStringLiteral("appliedState"), msg.appliedState);
        xml.writeTextElement(QStringLiteral("text"), msg.text);
        if (!msg.actions.isEmpty()) {
            xml.writeStartElement(QStringLiteral("actions"));
            for (const ChatAction& a : msg.actions) {
                xml.writeStartElement(QStringLiteral("action"));
                xml.writeAttribute(QStringLiteral("id"), a.id);
                xml.writeAttribute(QStringLiteral("type"), a.type);
                xml.writeAttribute(QStringLiteral("summary"), a.summary);
                const QJsonDocument doc(QJsonObject::fromVariantMap(a.payload));
                xml.writeCharacters(QString::fromUtf8(doc.toJson(QJsonDocument::Compact)));
                xml.writeEndElement();
            }
            xml.writeEndElement();
        }
        xml.writeEndElement();
    }
    xml.writeEndElement();

    xml.writeEndElement();
}

bool PlannerStore::readPlannerElement(QXmlStreamReader& xml) {
    QMap<QString, QVector<DayBlock>> days;
    QVector<PlannerTask> tasks;
    QVector<CalendarSource> calendars;
    QMap<QString, QVector<IcsEvent>> calCache;
    QVector<ChatMessage> messages;
    QMap<QString, qint64> pending;
    QString personId;
    qint64 rev = 0;
    qint64 lastEdit = -1;

    QString currentDay;
    QString currentCacheCalId;
    ChatMessage currentMsg;
    bool inMsg = false;

    while (!xml.atEnd()) {
        const auto token = xml.readNext();
        if (token == QXmlStreamReader::EndElement) {
            const auto name = xml.name();
            if (name == QLatin1String("planner")) {
                m_days = days;
                m_tasks = tasks;
                m_calendars = calendars;
                m_calendarCache = calCache;
                m_chatMessages = messages;
                m_personId = personId;
                m_rev = rev;
                m_lastEditSeq = lastEdit;
                m_pending = pending;
                pruneOldDays();
                emit dataChanged();
                return true;
            }
            if (name == QLatin1String("day")) {
                currentDay.clear();
            } else if (name == QLatin1String("cache")) {
                currentCacheCalId.clear();
            } else if (name == QLatin1String("message") && inMsg) {
                messages.append(currentMsg);
                inMsg = false;
            }
            continue;
        }
        if (token != QXmlStreamReader::StartElement) {
            continue;
        }
        const QString tag = xml.name().toString();
        const auto attrs = xml.attributes();

        if (tag == QStringLiteral("sync")) {
            personId = attrs.value(QStringLiteral("person")).toString();
            rev = attrs.value(QStringLiteral("rev")).toLongLong();
            lastEdit = attrs.hasAttribute(QStringLiteral("lastEdit")) ? attrs.value(QStringLiteral("lastEdit")).toLongLong() : -1;
        } else if (tag == QStringLiteral("pending")) {
            pending.insert(attrs.value(QStringLiteral("key")).toString(), attrs.value(QStringLiteral("at")).toLongLong());
        } else if (tag == QStringLiteral("day")) {
            const QString d = attrs.value(QStringLiteral("date")).toString();
            currentDay = isIsoDate(d) ? d : QString();
        } else if (tag == QStringLiteral("block") && !currentDay.isEmpty()) {
            DayBlock b;
            b.id = attrs.value(QStringLiteral("id")).toString();
            if (b.id.isEmpty()) b.id = makeId();
            b.title = attrs.value(QStringLiteral("title")).toString().left(160);
            b.startMin = qBound(0, attrs.value(QStringLiteral("startMin")).toInt(), 1439);
            b.endMin = qBound(b.startMin + 1, attrs.value(QStringLiteral("endMin")).toInt(), 1440);
            b.category = PlannerStore::normalizeCategory(attrs.value(QStringLiteral("category")).toString());
            b.done = parseBool(attrs.value(QStringLiteral("done")).toString());
            b.notes = xml.readElementText(QXmlStreamReader::SkipChildElements).left(1000);
            if (!b.title.isEmpty()) {
                days[currentDay].append(b);
            }
        } else if (tag == QStringLiteral("task")) {
            PlannerTask t;
            t.id = attrs.value(QStringLiteral("id")).toString();
            if (t.id.isEmpty()) t.id = makeId();
            t.title = attrs.value(QStringLiteral("title")).toString().left(160);
            t.done = parseBool(attrs.value(QStringLiteral("done")).toString());
            t.priority = qBound(1, attrs.value(QStringLiteral("priority")).toInt(), 3);
            t.dueDate = attrs.value(QStringLiteral("dueDate")).toString();
            t.estMin = qBound(0, attrs.value(QStringLiteral("estMin")).toInt(), 480);
            if (!t.title.isEmpty()) {
                tasks.append(t);
            }
            xml.skipCurrentElement();
        } else if (tag == QStringLiteral("calendar")) {
            CalendarSource c;
            c.id = attrs.value(QStringLiteral("id")).toString();
            if (c.id.isEmpty()) c.id = makeId();
            c.name = attrs.value(QStringLiteral("name")).toString().left(80);
            c.url = attrs.value(QStringLiteral("url")).toString().left(2048);
            c.color = attrs.value(QStringLiteral("color")).toString();
            if (c.color.isEmpty()) c.color = QStringLiteral("#4C8DF6");
            c.enabled = parseBool(attrs.value(QStringLiteral("enabled")).toString(), true);
            c.lastSync = attrs.value(QStringLiteral("lastSync")).toString();
            c.lastError = attrs.value(QStringLiteral("lastError")).toString();
            c.eventCount = std::max(0, attrs.value(QStringLiteral("eventCount")).toInt());
            if (!c.name.isEmpty() && !c.url.isEmpty()) {
                calendars.append(c);
            }
            xml.skipCurrentElement();
        } else if (tag == QStringLiteral("cache")) {
            currentCacheCalId = attrs.value(QStringLiteral("calendarId")).toString();
        } else if (tag == QStringLiteral("event") && !currentCacheCalId.isEmpty()) {
            IcsEvent ev;
            ev.uid = attrs.value(QStringLiteral("uid")).toString();
            ev.title = attrs.value(QStringLiteral("title")).toString();
            ev.location = attrs.value(QStringLiteral("location")).toString();
            ev.start = QDateTime::fromString(attrs.value(QStringLiteral("start")).toString(), Qt::ISODate);
            ev.end = QDateTime::fromString(attrs.value(QStringLiteral("end")).toString(), Qt::ISODate);
            ev.allDay = parseBool(attrs.value(QStringLiteral("allDay")).toString());
            ev.rrule = attrs.value(QStringLiteral("rrule")).toString();
            const QString ex = attrs.value(QStringLiteral("exdates")).toString();
            if (!ex.isEmpty()) {
                ev.exdates = ex.split(QLatin1Char(','), Qt::SkipEmptyParts);
            }
            if (ev.start.isValid() && ev.end.isValid() && !ev.title.isEmpty()) {
                calCache[currentCacheCalId].append(ev);
            }
            xml.skipCurrentElement();
        } else if (tag == QStringLiteral("message")) {
            inMsg = true;
            currentMsg = ChatMessage{};
            currentMsg.id = attrs.value(QStringLiteral("id")).toString();
            if (currentMsg.id.isEmpty()) currentMsg.id = makeId();
            currentMsg.role = attrs.value(QStringLiteral("role")).toString();
            currentMsg.timestamp = attrs.value(QStringLiteral("timestamp")).toString();
            currentMsg.model = attrs.value(QStringLiteral("model")).toString();
            currentMsg.fallbackUsed = parseBool(attrs.value(QStringLiteral("fallbackUsed")).toString());
            currentMsg.appliedState = attrs.value(QStringLiteral("appliedState")).toString();
            if (currentMsg.appliedState.isEmpty()) currentMsg.appliedState = QStringLiteral("none");
        } else if (tag == QStringLiteral("text") && inMsg) {
            currentMsg.text = xml.readElementText(QXmlStreamReader::SkipChildElements);
        } else if (tag == QStringLiteral("action") && inMsg) {
            ChatAction a;
            a.id = attrs.value(QStringLiteral("id")).toString();
            if (a.id.isEmpty()) a.id = makeId();
            a.type = attrs.value(QStringLiteral("type")).toString();
            a.summary = attrs.value(QStringLiteral("summary")).toString();
            const QString json = xml.readElementText(QXmlStreamReader::SkipChildElements).trimmed();
            if (!json.isEmpty()) {
                const QJsonDocument doc = QJsonDocument::fromJson(json.toUtf8());
                if (doc.isObject()) {
                    a.payload = doc.object().toVariantMap();
                }
            }
            if (!a.type.isEmpty()) {
                currentMsg.actions.append(a);
            }
        }
    }
    return false;
}

bool PlannerStore::importPlannerElement(QXmlStreamReader& xml) {
    const QString person = m_personId;
    const qint64 rev = m_rev;
    const qint64 lastEdit = m_lastEditSeq;
    QStringList before;
    for (const auto& list : std::as_const(m_days)) {
        for (const DayBlock& b : list) before.append(QStringLiteral("block:") + b.id);
    }
    for (const PlannerTask& t : std::as_const(m_tasks)) before.append(QStringLiteral("task:") + t.id);

    if (!readPlannerElement(xml)) {
        return false;
    }
    m_personId = person;
    m_rev = rev;
    m_lastEditSeq = lastEdit;
    m_pending.clear();
    if (!m_personId.isEmpty()) {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        for (const QString& key : std::as_const(before)) m_pending.insert(key, now);
        markEverything(now);
        emit locallyChanged();
    }
    return true;
}

QString PlannerStore::personId() const { return m_personId; }
qint64 PlannerStore::syncRev() const { return m_rev; }
bool PlannerStore::hasPendingChanges() const { return !m_pending.isEmpty(); }

void PlannerStore::linkPerson(const QString& personId) {
    if (m_personId != personId) {
        m_pending.clear();
        m_lastEditSeq = -1;
    }
    m_personId = personId;
    m_rev = 0;
    markEverything(1);
    save();
    emit locallyChanged();
}

void PlannerStore::unlinkPerson() {
    m_personId.clear();
    m_rev = 0;
    m_lastEditSeq = -1;
    m_pending.clear();
    save();
}

void PlannerStore::touch(const QString& kind, const QString& id) {
    if (m_personId.isEmpty() || id.isEmpty()) {
        return;
    }
    m_pending.insert(kind + QLatin1Char(':') + id, QDateTime::currentMSecsSinceEpoch());
    emit locallyChanged();
}

void PlannerStore::markEverything(qint64 editedMs) {
    auto mark = [this, editedMs](const QString& key) {
        qint64& at = m_pending[key];
        at = qMax(at, editedMs);
    };
    for (const auto& list : std::as_const(m_days)) {
        for (const DayBlock& b : list) mark(QStringLiteral("block:") + b.id);
    }
    for (const PlannerTask& t : std::as_const(m_tasks)) mark(QStringLiteral("task:") + t.id);
}

DayBlock* PlannerStore::findBlock(const QString& id, QString* day) {
    for (auto it = m_days.begin(); it != m_days.end(); ++it) {
        for (DayBlock& b : it.value()) {
            if (b.id == id) {
                if (day) *day = it.key();
                return &b;
            }
        }
    }
    return nullptr;
}

QVector<PlanChange> PlannerStore::pendingChanges(int limit) const {
    QVector<PlanChange> out;
    for (auto it = m_pending.constBegin(); it != m_pending.constEnd() && out.size() < limit; ++it) {
        PlanChange change;
        change.kind = it.key().section(QLatin1Char(':'), 0, 0);
        change.id = it.key().section(QLatin1Char(':'), 1);
        change.editedMs = it.value();
        change.deleted = true;
        if (change.kind == QStringLiteral("block")) {
            for (auto day = m_days.constBegin(); day != m_days.constEnd() && change.deleted; ++day) {
                for (const DayBlock& b : day.value()) {
                    if (b.id != change.id) continue;
                    change.deleted = false;
                    change.day = day.key();
                    change.data = {
                        {QStringLiteral("title"), b.title},
                        {QStringLiteral("start_min"), b.startMin},
                        {QStringLiteral("end_min"), b.endMin},
                        {QStringLiteral("category"), b.category},
                        {QStringLiteral("done"), b.done},
                        {QStringLiteral("notes"), b.notes}
                    };
                    break;
                }
            }
        } else {
            for (const PlannerTask& t : m_tasks) {
                if (t.id != change.id) continue;
                change.deleted = false;
                change.data = {
                    {QStringLiteral("title"), t.title},
                    {QStringLiteral("done"), t.done},
                    {QStringLiteral("priority"), t.priority},
                    {QStringLiteral("due_date"), isIsoDate(t.dueDate) ? t.dueDate : QString()},
                    {QStringLiteral("est_min"), t.estMin}
                };
                break;
            }
        }
        out.append(change);
    }
    return out;
}

void PlannerStore::confirmChanges(const QVector<PlanChange>& sent) {
    for (const PlanChange& change : sent) {
        const QString key = change.kind + QLatin1Char(':') + change.id;
        const auto it = m_pending.constFind(key);
        if (it != m_pending.constEnd() && it.value() == change.editedMs) {
            m_pending.erase(it);
        }
    }
}

void PlannerStore::removeLocal(const QString& kind, const QString& id) {
    if (kind == QStringLiteral("block")) {
        for (auto& list : m_days) {
            list.removeIf([&id](const DayBlock& b) { return b.id == id; });
        }
    } else {
        m_tasks.removeIf([&id](const PlannerTask& t) { return t.id == id; });
    }
}

void PlannerStore::applyRemote(const QVector<PlanChange>& items, qint64 rev) {
    bool changed = false;
    for (const PlanChange& item : items) {
        if (m_pending.contains(item.kind + QLatin1Char(':') + item.id)) {
            continue;
        }
        const QVariantMap& d = item.data;
        const QString title = d.value(QStringLiteral("title")).toString().trimmed().left(160);
        if (item.deleted || title.isEmpty()) {
            removeLocal(item.kind, item.id);
            changed = true;
            continue;
        }
        if (item.kind == QStringLiteral("block")) {
            if (!isIsoDate(item.day)) continue;
            DayBlock b;
            b.id = item.id;
            b.title = title;
            b.startMin = qBound(0, d.value(QStringLiteral("start_min")).toInt(), 1439);
            b.endMin = qBound(b.startMin + 1, d.value(QStringLiteral("end_min")).toInt(), 1440);
            b.category = normalizeCategory(d.value(QStringLiteral("category")).toString());
            b.done = d.value(QStringLiteral("done")).toBool();
            b.notes = d.value(QStringLiteral("notes")).toString().left(1000);
            removeLocal(item.kind, item.id);
            m_days[item.day].append(b);
        } else {
            PlannerTask t;
            t.id = item.id;
            t.title = title;
            t.done = d.value(QStringLiteral("done")).toBool();
            t.priority = qBound(1, d.value(QStringLiteral("priority"), 2).toInt(), 3);
            t.dueDate = d.value(QStringLiteral("due_date")).toString();
            t.estMin = qBound(0, d.value(QStringLiteral("est_min"), 30).toInt(), 480);
            const auto known = std::find_if(m_tasks.begin(), m_tasks.end(), [&t](const PlannerTask& other) { return other.id == t.id; });
            if (known != m_tasks.end()) *known = t;
            else m_tasks.append(t);
        }
        changed = true;
    }
    m_rev = rev;
    if (changed) {
        pruneOldDays();
        emit dataChanged();
    }
    save();
}

QStringList PlannerStore::applyRemoteEdits(const QVector<RemoteEdit>& edits) {
    QStringList fresh;
    const bool first = m_lastEditSeq < 0;
    qint64 last = qMax<qint64>(0, m_lastEditSeq);
    bool changed = first;
    for (const RemoteEdit& edit : edits) {
        const auto known = std::find_if(m_chatMessages.begin(), m_chatMessages.end(), [&edit](const ChatMessage& m) { return m.id == edit.id; });
        if (known != m_chatMessages.end()) {
            const QString state = edit.undone ? QStringLiteral("undone") : QStringLiteral("remote");
            if (known->appliedState != state) {
                known->appliedState = state;
                changed = true;
            }
        } else if (!first && edit.seq > m_lastEditSeq && !edit.undone) {
            ChatMessage msg;
            msg.id = edit.id;
            msg.role = QStringLiteral("assistant");
            msg.text = edit.summary;
            msg.timestamp = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm"));
            msg.model = QStringLiteral("claude");
            msg.appliedState = QStringLiteral("remote");
            m_chatMessages.append(msg);
            fresh.append(edit.summary);
            changed = true;
        }
        last = qMax(last, edit.seq);
    }
    m_lastEditSeq = last;
    if (changed) {
        save();
        emit dataChanged();
    }
    return fresh;
}

QString PlannerStore::selectedDate() const { return m_selectedDate; }

void PlannerStore::setSelectedDate(const QString& isoDate) {
    const QString cleaned = isoDate.trimmed();
    if (!isIsoDate(cleaned) || m_selectedDate == cleaned) {
        return;
    }
    m_selectedDate = cleaned;
    emit dataChanged();
}

void PlannerStore::shiftSelectedDate(int days) {
    const QDate cur = QDate::fromString(m_selectedDate, Qt::ISODate);
    const QDate next = (cur.isValid() ? cur : QDate::currentDate()).addDays(days);
    m_selectedDate = next.toString(Qt::ISODate);
    emit dataChanged();
}

QVariantList PlannerStore::dayBlocksForSelected() const {
    return dayBlocksForDate(m_selectedDate);
}

QVariantList PlannerStore::dayBlocksForDate(const QString& isoDate) const {
    QVector<DayBlock> list = m_days.value(isoDate);
    std::sort(list.begin(), list.end(), [](const DayBlock& a, const DayBlock& b) {
        if (a.startMin != b.startMin) return a.startMin < b.startMin;
        return a.endMin < b.endMin;
    });
    QVariantList out;
    for (const DayBlock& b : list) {
        out.append(blockToMap(b));
    }
    return out;
}

QVariantList PlannerStore::calendarEventsForSelected(const QString& tzName) const {
    return calendarEventsForDate(m_selectedDate, tzName);
}

QVariantList PlannerStore::calendarEventsForDate(const QString& isoDate, const QString& tzName) const {
    const QDate target = QDate::fromString(isoDate, Qt::ISODate);
    if (!target.isValid()) {
        return {};
    }
    QVariantList merged;
    for (const CalendarSource& cal : m_calendars) {
        if (!cal.enabled) {
            continue;
        }
        const auto it = m_calendarCache.constFind(cal.id);
        if (it == m_calendarCache.constEnd()) {
            continue;
        }
        IcsCalendarMeta meta;
        meta.id = cal.id;
        meta.name = cal.name;
        meta.color = cal.color;
        const QVariantList items = IcsParser::eventsForDate(it.value(), target, tzName, meta);
        for (const QVariant& item : items) {
            merged.append(item);
        }
    }
    std::sort(merged.begin(), merged.end(), [](const QVariant& a, const QVariant& b) {
        const QVariantMap ma = a.toMap();
        const QVariantMap mb = b.toMap();
        const bool allA = ma.value(QStringLiteral("allDay")).toBool();
        const bool allB = mb.value(QStringLiteral("allDay")).toBool();
        if (allA != allB) return allA;
        return ma.value(QStringLiteral("startMin")).toInt() < mb.value(QStringLiteral("startMin")).toInt();
    });
    return merged;
}

QVariantList PlannerStore::tasksList() const {
    QVariantList out;
    for (const PlannerTask& t : m_tasks) {
        out.append(taskToMap(t));
    }
    return out;
}

QVariantList PlannerStore::calendarsList() const {
    QVariantList out;
    for (const CalendarSource& c : m_calendars) {
        out.append(calendarToMap(c));
    }
    return out;
}

QVariantList PlannerStore::chatMessagesList() const {
    QVariantList out;
    for (const ChatMessage& m : m_chatMessages) {
        out.append(messageToMap(m));
    }
    return out;
}

QVariantList PlannerStore::recentHistoryForApi(int maxItems) const {
    QVariantList out;
    const int start = std::max(0, static_cast<int>(m_chatMessages.size()) - maxItems);
    for (int i = start; i < m_chatMessages.size(); ++i) {
        const ChatMessage& m = m_chatMessages[i];
        if (m.role != QStringLiteral("user") && m.role != QStringLiteral("assistant")) {
            continue;
        }
        QVariantMap item;
        item.insert(QStringLiteral("role"), m.role);
        item.insert(QStringLiteral("content"), m.text.left(2000));
        out.append(item);
    }
    return out;
}

QString PlannerStore::addBlock(const QString& title, int startMin, int endMin, const QString& category, const QString& notes, const QString& isoDate) {
    const QString cleanedTitle = title.trimmed().left(160);
    if (cleanedTitle.isEmpty()) {
        return {};
    }
    const QString targetDate = isIsoDate(isoDate) ? isoDate : m_selectedDate;
    DayBlock b;
    b.id = makeId();
    b.title = cleanedTitle;
    b.startMin = qBound(0, startMin, 1439);
    b.endMin = qBound(b.startMin + 1, endMin, 1440);
    b.category = PlannerStore::normalizeCategory(category);
    b.done = false;
    b.notes = notes.trimmed().left(1000);
    m_days[targetDate].append(b);
    touch(QStringLiteral("block"), b.id);
    pruneOldDays();
    save();
    emit dataChanged();
    return b.id;
}

bool PlannerStore::updateBlock(const QString& id, const QString& title, int startMin, int endMin, const QString& category, bool done, const QString& notes, const QString& isoDate) {
    QString day;
    DayBlock* found = findBlock(id, &day);
    if (!found) {
        return false;
    }
    DayBlock b = *found;
    if (!title.trimmed().isEmpty()) b.title = title.trimmed().left(160);
    b.startMin = qBound(0, startMin, 1439);
    b.endMin = qBound(b.startMin + 1, endMin, 1440);
    b.category = normalizeCategory(category);
    b.done = done;
    b.notes = notes.trimmed().left(1000);
    if (isIsoDate(isoDate) && isoDate != day) {
        removeLocal(QStringLiteral("block"), id);
        m_days[isoDate].append(b);
    } else {
        *found = b;
    }
    touch(QStringLiteral("block"), id);
    save();
    emit dataChanged();
    return true;
}

bool PlannerStore::toggleBlockDone(const QString& id) {
    DayBlock* b = findBlock(id);
    if (!b) {
        return false;
    }
    b->done = !b->done;
    touch(QStringLiteral("block"), id);
    save();
    emit dataChanged();
    return true;
}

bool PlannerStore::deleteBlock(const QString& id) {
    if (!findBlock(id)) {
        return false;
    }
    removeLocal(QStringLiteral("block"), id);
    touch(QStringLiteral("block"), id);
    save();
    emit dataChanged();
    return true;
}

QString PlannerStore::addTask(const QString& title, int priority, const QString& dueDate, int estMin) {
    const QString cleanedTitle = title.trimmed().left(160);
    if (cleanedTitle.isEmpty()) {
        return {};
    }
    PlannerTask t;
    t.id = makeId();
    t.title = cleanedTitle;
    t.done = false;
    t.priority = qBound(1, priority, 3);
    t.dueDate = dueDate.trimmed().left(32);
    t.estMin = qBound(0, estMin, 480);
    m_tasks.append(t);
    touch(QStringLiteral("task"), t.id);
    save();
    emit dataChanged();
    return t.id;
}

bool PlannerStore::toggleTaskDone(const QString& id) {
    for (PlannerTask& t : m_tasks) {
        if (t.id == id) {
            t.done = !t.done;
            touch(QStringLiteral("task"), id);
            save();
            emit dataChanged();
            return true;
        }
    }
    return false;
}

bool PlannerStore::deleteTask(const QString& id) {
    for (int i = 0; i < m_tasks.size(); ++i) {
        if (m_tasks[i].id == id) {
            m_tasks.removeAt(i);
            touch(QStringLiteral("task"), id);
            save();
            emit dataChanged();
            return true;
        }
    }
    return false;
}

QString PlannerStore::addCalendar(const QString& name, const QString& url, const QString& color) {
    const QString cleanedName = name.trimmed().left(80);
    const QString cleanedUrl = url.trimmed().left(2048);
    if (cleanedName.isEmpty() || cleanedUrl.isEmpty()) {
        return {};
    }
    CalendarSource c;
    c.id = makeId();
    c.name = cleanedName;
    c.url = cleanedUrl;
    c.color = color.trimmed().isEmpty() ? QStringLiteral("#4C8DF6") : color.trimmed();
    c.enabled = true;
    m_calendars.append(c);
    save();
    emit dataChanged();
    return c.id;
}

bool PlannerStore::toggleCalendar(const QString& id) {
    for (CalendarSource& c : m_calendars) {
        if (c.id == id) {
            c.enabled = !c.enabled;
            save();
            emit dataChanged();
            return true;
        }
    }
    return false;
}

bool PlannerStore::removeCalendar(const QString& id) {
    for (int i = 0; i < m_calendars.size(); ++i) {
        if (m_calendars[i].id == id) {
            m_calendars.removeAt(i);
            m_calendarCache.remove(id);
            save();
            emit dataChanged();
            return true;
        }
    }
    return false;
}

QVector<CalendarSource> PlannerStore::enabledCalendars() const {
    QVector<CalendarSource> out;
    for (const CalendarSource& c : m_calendars) {
        if (c.enabled) {
            out.append(c);
        }
    }
    return out;
}

void PlannerStore::setCalendarSyncResult(const QString& id, bool ok, const QVector<IcsEvent>& events, const QString& error) {
    for (CalendarSource& c : m_calendars) {
        if (c.id == id) {
            if (ok) {
                m_calendarCache[id] = events;
                c.eventCount = events.size();
                c.lastSync = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm"));
                c.lastError.clear();
            } else {
                c.lastError = error.left(200);
            }
            save();
            emit dataChanged();
            return;
        }
    }
}

QString PlannerStore::appendChatMessage(
    const QString& role,
    const QString& text,
    const QString& model,
    bool fallbackUsed,
    const QVector<ChatAction>& actions,
    const QString& appliedState) {
    ChatMessage msg;
    msg.id = makeId();
    msg.role = role;
    msg.text = text;
    msg.timestamp = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm"));
    msg.model = model;
    msg.fallbackUsed = fallbackUsed;
    msg.actions = actions;
    msg.appliedState = appliedState;
    m_chatMessages.append(msg);
    if (m_chatMessages.size() > 80) {
        m_chatMessages.remove(0, m_chatMessages.size() - 80);
    }
    save();
    emit dataChanged();
    return msg.id;
}

bool PlannerStore::applyProposal(const QString& messageId) {
    for (ChatMessage& msg : m_chatMessages) {
        if (msg.id != messageId) {
            continue;
        }
        if (msg.appliedState != QStringLiteral("pending") || msg.actions.isEmpty()) {
            return false;
        }
        bool anyApplied = false;
        for (const ChatAction& action : msg.actions) {
            if (executeAction(action)) {
                anyApplied = true;
            }
        }
        msg.appliedState = anyApplied ? QStringLiteral("applied") : QStringLiteral("dismissed");
        save();
        emit dataChanged();
        return anyApplied;
    }
    return false;
}

bool PlannerStore::dismissProposal(const QString& messageId) {
    for (ChatMessage& msg : m_chatMessages) {
        if (msg.id != messageId) {
            continue;
        }
        if (msg.appliedState != QStringLiteral("pending")) {
            return false;
        }
        msg.appliedState = QStringLiteral("dismissed");
        save();
        emit dataChanged();
        return true;
    }
    return false;
}

void PlannerStore::clearChatHistory() {
    m_chatMessages.clear();
    save();
    emit dataChanged();
}

bool PlannerStore::executeAction(const ChatAction& action) {
    const QVariantMap p = action.payload;
    const QString targetDate = p.value(QStringLiteral("date")).toString();
    const QString date = isIsoDate(targetDate) ? targetDate : m_selectedDate;

    if (action.type == QStringLiteral("add_block")) {
        const QString title = p.value(QStringLiteral("title")).toString().trimmed();
        if (title.isEmpty()) return false;
        const int startMin = p.value(QStringLiteral("start_min"), p.value(QStringLiteral("startMin"), 540)).toInt();
        const int endMin = p.value(QStringLiteral("end_min"), p.value(QStringLiteral("endMin"), startMin + 60)).toInt();
        const QString cat = p.value(QStringLiteral("category"), QStringLiteral("other")).toString();
        const QString notes = p.value(QStringLiteral("notes")).toString();
        return !addBlock(title, startMin, endMin, cat, notes, date).isEmpty();
    }
    if (action.type == QStringLiteral("update_block")) {
        const QString id = p.value(QStringLiteral("id")).toString();
        if (id.isEmpty()) return false;
        const DayBlock* found = findBlock(id);
        if (!found) return false;
        const DayBlock b = *found;
        const int start = p.value(QStringLiteral("start_min"), p.value(QStringLiteral("startMin"), b.startMin)).toInt();
        const int end = p.value(QStringLiteral("end_min"), p.value(QStringLiteral("endMin"), start + b.endMin - b.startMin)).toInt();
        return updateBlock(
            id,
            p.value(QStringLiteral("title"), b.title).toString(),
            start,
            end,
            p.value(QStringLiteral("category"), b.category).toString(),
            p.value(QStringLiteral("done"), b.done).toBool(),
            p.value(QStringLiteral("notes"), b.notes).toString(),
            targetDate);
    }
    if (action.type == QStringLiteral("delete_block")) {
        const QString id = p.value(QStringLiteral("id")).toString();
        return !id.isEmpty() && deleteBlock(id);
    }
    if (action.type == QStringLiteral("add_task")) {
        const QString title = p.value(QStringLiteral("title")).toString().trimmed();
        if (title.isEmpty()) return false;
        const int priority = p.value(QStringLiteral("priority"), 3).toInt();
        const QString due = p.value(QStringLiteral("due_date"), p.value(QStringLiteral("dueDate"))).toString();
        const int estMin = p.value(QStringLiteral("est_min"), p.value(QStringLiteral("estMin"), 45)).toInt();
        return !addTask(title, priority, due, estMin).isEmpty();
    }
    if (action.type == QStringLiteral("toggle_task")) {
        const QString id = p.value(QStringLiteral("id")).toString();
        if (p.contains(QStringLiteral("done"))) {
            for (const PlannerTask& t : std::as_const(m_tasks)) {
                if (t.id == id && t.done == p.value(QStringLiteral("done")).toBool()) return true;
            }
        }
        return !id.isEmpty() && toggleTaskDone(id);
    }
    if (action.type == QStringLiteral("delete_task")) {
        const QString id = p.value(QStringLiteral("id")).toString();
        return !id.isEmpty() && deleteTask(id);
    }
    return false;
}

void PlannerStore::pruneOldDays() {
    while (m_days.size() > 60) {
        m_days.erase(m_days.begin());
    }
}

bool PlannerStore::isEmpty() const {
    return m_days.isEmpty() && m_tasks.isEmpty() && m_calendars.isEmpty() && m_chatMessages.isEmpty();
}

void PlannerStore::populateDemoData(const QDate& date) {
    const QString iso = date.toString(Qt::ISODate);
    m_selectedDate = iso;
    m_days.clear();
    m_tasks.clear();
    m_calendars.clear();
    m_calendarCache.clear();
    m_chatMessages.clear();

    m_days[iso] = {
        {makeId(), QStringLiteral("Глубокий фокус: алгоритм"), 570, 660, QStringLiteral("deep"), true, QStringLiteral("Разобрать граф и написать тесты")},
        {makeId(), QStringLiteral("Разбор конспекта"), 750, 825, QStringLiteral("study"), false, QStringLiteral("Лекции 3–4, выписать формулы")},
        {makeId(), QStringLiteral("Обед и прогулка"), 840, 900, QStringLiteral("rest"), false, QString()},
        {makeId(), QStringLiteral("Бег 5 км"), 1080, 1125, QStringLiteral("sport"), false, QStringLiteral("Лёгкий темп")}
    };

    m_tasks = {
        {makeId(), QStringLiteral("Доделать лабораторную работу"), false, 3, iso, 90},
        {makeId(), QStringLiteral("Повторить карточки слов"), false, 2, iso, 25},
        {makeId(), QStringLiteral("Ответить на сообщения"), true, 1, iso, 15}
    };

    CalendarSource demoCal;
    demoCal.id = QStringLiteral("demo-cal");
    demoCal.name = QStringLiteral("Учёба");
    demoCal.url = QStringLiteral("https://example.invalid/schedule.ics");
    demoCal.color = QStringLiteral("#4C8DF6");
    demoCal.enabled = true;
    demoCal.lastSync = QStringLiteral("10:05");
    demoCal.eventCount = 1;
    m_calendars.append(demoCal);

    IcsEvent ev;
    ev.uid = QStringLiteral("demo-ev-1");
    ev.title = QStringLiteral("Семинар по алгоритмам");
    ev.location = QStringLiteral("Ауд. 304");
    ev.start = QDateTime(date, QTime(11, 10), IcsParser::resolveTimeZone(QStringLiteral("Europe/Moscow")));
    ev.end = QDateTime(date, QTime(12, 30), IcsParser::resolveTimeZone(QStringLiteral("Europe/Moscow")));
    ev.allDay = false;
    m_calendarCache[demoCal.id] = {ev};

    ChatMessage userMsg;
    userMsg.id = makeId();
    userMsg.role = QStringLiteral("user");
    userMsg.text = QStringLiteral("Разложи вечер на спокойные блоки: хочу повторить математику и отдохнуть.");
    userMsg.timestamp = QStringLiteral("13:12");
    userMsg.appliedState = QStringLiteral("none");
    m_chatMessages.append(userMsg);

    ChatMessage botMsg;
    botMsg.id = makeId();
    botMsg.role = QStringLiteral("assistant");
    botMsg.text = QStringLiteral("У тебя свободно окно с 15:30 до 17:30. Предлагаю поставить один блок повторения и короткий перерыв перед пробежкой.");
    botMsg.timestamp = QStringLiteral("13:12");
    botMsg.model = QStringLiteral("gemini-helium");
    botMsg.fallbackUsed = false;
    botMsg.appliedState = QStringLiteral("pending");

    ChatAction a1;
    a1.id = makeId();
    a1.type = QStringLiteral("add_block");
    a1.summary = QStringLiteral("15:30–16:45 · Повторение математики");
    a1.payload = {
        {QStringLiteral("title"), QStringLiteral("Повторение математики")},
        {QStringLiteral("start_min"), 930},
        {QStringLiteral("end_min"), 1005},
        {QStringLiteral("category"), QStringLiteral("study")},
        {QStringLiteral("notes"), QStringLiteral("Решить 5 задач без подсказок")}
    };

    ChatAction a2;
    a2.id = makeId();
    a2.type = QStringLiteral("add_task");
    a2.summary = QStringLiteral("Задача · Проверить формулы перед сном (20 мин)");
    a2.payload = {
        {QStringLiteral("title"), QStringLiteral("Проверить формулы перед сном")},
        {QStringLiteral("priority"), 3},
        {QStringLiteral("due_date"), iso},
        {QStringLiteral("est_min"), 20}
    };

    botMsg.actions = {a1, a2};

    ChatMessage editMsg;
    editMsg.id = makeId();
    editMsg.role = QStringLiteral("assistant");
    editMsg.text = QStringLiteral("Перенёс бег на 18:00, потому что семинар закончится позже");
    editMsg.timestamp = QStringLiteral("12:40");
    editMsg.model = QStringLiteral("claude");
    editMsg.appliedState = QStringLiteral("remote");
    m_chatMessages.prepend(editMsg);
    m_chatMessages.append(botMsg);
}

}
