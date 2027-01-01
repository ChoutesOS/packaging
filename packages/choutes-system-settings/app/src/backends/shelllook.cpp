// SPDX-License-Identifier: GPL-3.0-or-later
#include "shelllook.h"

#include <KConfigGroup>
#include <QFileInfo>
#include <QProcess>
#include <QVariantMap>

namespace {
const QString tool = QStringLiteral("/usr/lib/choutes/taskbar-style");
const QString taskbarGroup = QStringLiteral("Taskbar");
// The three taskbar styles of ChoutesOS: Dynamic, Horizon and Mosaic
const QStringList offered = {QStringLiteral("islands"), QStringLiteral("horizon"), QStringLiteral("bar")};
}

ShellLook::ShellLook(QObject *parent)
    : QObject(parent)
    , m_config(KSharedConfig::openConfig(QStringLiteral("choutesrc")))
{
    m_watcher = KConfigWatcher::create(m_config);
    connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) {
        if (g.name() == taskbarGroup)
            Q_EMIT changed();
    });
    if (QFileInfo(tool).isExecutable()) {
        QProcess list;
        list.start(tool, {QStringLiteral("--list")});
        if (list.waitForFinished(3000))
            m_styles = parseList(QString::fromUtf8(list.readAllStandardOutput()));
    }
}

QVariantList ShellLook::parseList(const QString &output)
{
    QVariantList styles;
    const QStringList lines = output.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QStringList f = line.split(QLatin1Char('\t'));
        if (f.size() < 2 || !offered.contains(f[0].trimmed()))
            continue;
        styles.append(QVariantMap{{QStringLiteral("value"), f[0].trimmed()},
                                  {QStringLiteral("text"), f[1].trimmed()},
                                  {QStringLiteral("description"), f.value(2).trimmed()}});
    }
    return styles;
}

QString ShellLook::look() const
{
    const QString style = m_config->group(taskbarGroup).readEntry("Style", QStringLiteral("islands"));
    // the styles that are gone: Classic and Classic Seven became Mosaic, Dock and Side Bar Dynamic
    if (style == QLatin1String("classic") || style == QLatin1String("seven"))
        return QStringLiteral("bar");
    if (!offered.contains(style))
        return QStringLiteral("islands");
    return style;
}

void ShellLook::setLook(const QString &look)
{
    if (m_busy || look == this->look())
        return;
    bool known = false;
    for (const QVariant &s : std::as_const(m_styles))
        known = known || s.toMap().value(QStringLiteral("value")).toString() == look;
    if (!known)
        return;
    auto *p = new QProcess(this);
    m_busy = true;
    Q_EMIT busyChanged();
    connect(p, &QProcess::finished, this, [this, p] {
        p->deleteLater();
        m_busy = false;
        m_config->reparseConfiguration();
        Q_EMIT busyChanged();
        Q_EMIT changed();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        p->deleteLater();
        m_busy = false;
        Q_EMIT busyChanged();
    });
    p->start(tool, {look});
}
