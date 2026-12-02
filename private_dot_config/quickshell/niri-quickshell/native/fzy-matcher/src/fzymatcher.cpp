#include "fzymatcher.h"

#include <QByteArray>
#include <QVariant>

#include <algorithm>
#include <cmath>
#include <vector>

extern "C" {
#include "match.h"
}

FzyMatcher::FzyMatcher(QObject *parent)
    : QObject(parent) {
}

QVariantList FzyMatcher::rank(const QString &query, const QVariantList &entries, int limit) const {
    const QString needle = query.trimmed();
    const int resultLimit = limit <= 0 ? 20 : limit;
    std::vector<RankedEntry> ranked;
    ranked.reserve(static_cast<size_t>(entries.size()));

    for (int i = 0; i < entries.size(); ++i) {
        const QVariantMap entry = entries.at(i).toMap();
        if (entry.isEmpty())
            continue;

        RankedEntry item;
        item.entry = entry;
        item.name = entry.value(QStringLiteral("name")).toString();
        item.originalIndex = i;
        item.score = needle.isEmpty()
            ? 0.0
            : scoreEntry(needle, entry);

        if (needle.isEmpty() || item.score > 0.0)
            ranked.push_back(item);
    }

    const auto less = [](const RankedEntry &a, const RankedEntry &b) {
        if (a.score != b.score)
            return a.score > b.score;

        const int nameCmp = QString::localeAwareCompare(a.name, b.name);
        if (nameCmp != 0)
            return nameCmp < 0;

        return a.originalIndex < b.originalIndex;
    };

    if (ranked.size() > static_cast<size_t>(resultLimit)) {
        std::partial_sort(ranked.begin(), ranked.begin() + resultLimit, ranked.end(), less);
        ranked.resize(static_cast<size_t>(resultLimit));
    } else {
        std::sort(ranked.begin(), ranked.end(), less);
    }

    QVariantList out;
    out.reserve(static_cast<qsizetype>(ranked.size()));
    for (const auto &item : ranked)
        out.push_back(item.entry);

    return out;
}

double FzyMatcher::score(const QString &query, const QString &text) const {
    return scoreText(query.trimmed(), text);
}

QStringList FzyMatcher::stringListFromVariant(const QVariant &value) {
    QStringList result;

    if (value.metaType().id() != QMetaType::QString && value.canConvert<QStringList>()) {
        const QStringList raw = value.toStringList();
        result.reserve(raw.size());
        for (const QString &item : raw) {
            const QString text = item.trimmed();
            if (!text.isEmpty())
                result.push_back(text);
        }
        return result;
    }

    const QVariantList list = value.toList();
    result.reserve(list.size());
    for (const QVariant &item : list) {
        const QString text = item.toString().trimmed();
        if (!text.isEmpty())
            result.push_back(text);
    }

    return result;
}

QString FzyMatcher::foldNonAsciiPreserveAsciiCase(const QString &text) {
    bool hasNonAscii = false;
    for (const QChar ch : text) {
        if (ch.unicode() >= 0x80) {
            hasNonAscii = true;
            break;
        }
    }
    if (!hasNonAscii)
        return text;

    QString out;
    out.reserve(text.size());
    qsizetype i = 0;
    const qsizetype len = text.size();
    while (i < len) {
        if (text.at(i).unicode() < 0x80) {
            out.append(text.at(i));
            ++i;
            continue;
        }
        const qsizetype start = i;
        while (i < len && text.at(i).unicode() >= 0x80)
            ++i;
        out.append(text.mid(start, i - start).toLower());
    }
    return out;
}

double FzyMatcher::scoreEntry(const QString &needle, const QVariantMap &entry) {
    double best = 0.0;

    const QString name = entry.value(QStringLiteral("name")).toString();
    const QString genericName = entry.value(QStringLiteral("genericName")).toString();
    const QString comment = entry.value(QStringLiteral("comment")).toString();
    const QString exec = entry.value(QStringLiteral("exec")).toString();
    const QString id = entry.value(QStringLiteral("id")).toString();
    const QStringList keywords = stringListFromVariant(entry.value(QStringLiteral("keywords")));
    const QStringList categories = stringListFromVariant(entry.value(QStringLiteral("categories")));

    double nameScore = scoreText(needle, name) * 5.0;
    if (nameScore > 0.0) {
        if (equalsFolded(name, needle))
            nameScore += 1000.0;
        else if (startsWithFolded(name, needle))
            nameScore += 500.0;
    }
    best = std::max(best, nameScore);

    double genericScore = scoreText(needle, genericName) * 2.0;
    if (genericScore > 0.0) {
        if (equalsFolded(genericName, needle))
            genericScore += 200.0;
        else if (startsWithFolded(genericName, needle))
            genericScore += 120.0;
    }
    best = std::max(best, genericScore);

    double idScore = scoreText(needle, id) * 1.5;
    if (idScore > 0.0 && equalsFolded(id, needle))
        idScore += 80.0;
    best = std::max(best, idScore);

    best = std::max(best, scoreBestStringList(needle, keywords, 1.0));
    best = std::max(best, scoreBestStringList(needle, categories, 0.3));
    best = std::max(best, scoreText(needle, exec) * 0.8);
    best = std::max(best, scoreText(needle, comment) * 0.3);

    return best;
}

double FzyMatcher::scoreText(const QString &needle, const QString &text) {
    if (needle.isEmpty() || text.isEmpty())
        return 0.0;

    // Lowercase needle for fzy's strcasechr/Unicode folding, while keeping ASCII
    // uppercase intact in haystack so fzy's CamelCase boundary bonus still works.
    const QByteArray needleUtf8 = needle.toLower().toUtf8();
    const QByteArray haystackUtf8 = foldNonAsciiPreserveAsciiCase(text).toUtf8();

    if (needleUtf8.isEmpty() || haystackUtf8.isEmpty())
        return 0.0;

    if (!has_match(needleUtf8.constData(), haystackUtf8.constData()))
        return 0.0;

    // fzy returns SCORE_MIN (-INF) for haystacks longer than MATCH_MAX_LEN (1024),
    // even when has_match() confirmed a valid match. Keep them with a low positive score.
    if (haystackUtf8.size() > MATCH_MAX_LEN || needleUtf8.size() > MATCH_MAX_LEN)
        return 1.0;

    const score_t raw = match(needleUtf8.constData(), haystackUtf8.constData());
    if (std::isinf(raw) && raw > 0) {
        // Keep exact-length SCORE_MAX on the same scale as finite contiguous matches
        // so field-specific bonuses in scoreEntry() control tier ordering cleanly.
        return std::max(1.0, static_cast<double>(needleUtf8.size()) + 16.0);
    }
    if (!std::isfinite(raw))
        return 1.0;

    // Minimum finite fzy gap score across MATCH_MAX_LEN (1024) is > -11; shifting
    // by +15 keeps every finite fuzzy match positive without inflating field weights.
    return std::max(1.0, raw + 15.0);
}

double FzyMatcher::scoreBestStringList(const QString &needle, const QStringList &values, double weight) {
    double best = 0.0;
    for (const QString &value : values)
        best = std::max(best, scoreText(needle, value) * weight);
    return best;
}

bool FzyMatcher::startsWithFolded(const QString &text, const QString &prefix) {
    return text.startsWith(prefix, Qt::CaseInsensitive);
}

bool FzyMatcher::equalsFolded(const QString &text, const QString &other) {
    return QString::compare(text, other, Qt::CaseInsensitive) == 0;
}
