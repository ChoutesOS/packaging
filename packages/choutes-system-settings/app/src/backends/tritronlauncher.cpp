// SPDX-License-Identifier: GPL-3.0-or-later
#include "tritronlauncher.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>

namespace {
QString program()
{
    const QString exe = QStandardPaths::findExecutable(QStringLiteral("tritron-launcher"));
    // Choutes Play, its old name, until the update replaces it
    return exe.isEmpty() ? QStandardPaths::findExecutable(QStringLiteral("choutes-play")) : exe;
}
} // namespace

TritronLauncherSettings::TritronLauncherSettings(QObject *parent)
    : QObject(parent)
{
    refresh();
}

bool TritronLauncherSettings::installed() const
{
    return !program().isEmpty();
}

QString TritronLauncherSettings::argument(const QString &key, const QVariant &value)
{
    QString text;
    if (value.typeId() == QMetaType::Bool)
        text = value.toBool() ? QStringLiteral("true") : QStringLiteral("false");
    else if (value.canConvert<QVariantList>() && value.typeId() != QMetaType::QString)
        text = QString::fromUtf8(QJsonDocument(QJsonArray::fromVariantList(value.toList())).toJson(QJsonDocument::Compact));
    else
        text = value.toString();
    return key + QLatin1Char('=') + text;
}

void TritronLauncherSettings::run(const QStringList &args)
{
    const QString exe = program();
    if (exe.isEmpty())
        return;
    auto *p = new QProcess(this);
    m_busy = true;
    Q_EMIT busyChanged();
    connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus status) {
        p->deleteLater();
        m_busy = false;
        const QVariantMap map = QJsonDocument::fromJson(p->readAllStandardOutput()).toVariant().toMap();
        if (status == QProcess::NormalExit && code == 0 && !map.isEmpty()) {
            m_state = map;
            m_error.clear();
        } else {
            m_error = QString::fromUtf8(p->readAllStandardError()).trimmed().section(QLatin1Char('\n'), 0, 0);
            if (m_error.isEmpty())
                m_error = QStringLiteral("failed");
        }
        Q_EMIT busyChanged();
        Q_EMIT changed();
    });
    p->start(exe, args);
}

void TritronLauncherSettings::refresh()
{
    run({QStringLiteral("--settings-get")});
}

void TritronLauncherSettings::set(const QString &key, const QVariant &value)
{
    if (key.isEmpty() || key.contains(QLatin1Char('=')))
        return;
    run({QStringLiteral("--settings-set"), argument(key, value)});
}

void TritronLauncherSettings::clearLogs()
{
    run({QStringLiteral("--clear-logs")});
}

void TritronLauncherSettings::open(const QString &name)
{
    static const QStringList pages{QStringLiteral("proton-manager"), QStringLiteral("winetricks"), QStringLiteral("winecfg"),
                                   QStringLiteral("backup"), QStringLiteral("restore")};
    const QString exe = program();
    if (!exe.isEmpty() && pages.contains(name))
        QProcess::startDetached(exe, {QStringLiteral("--open"), name});
}
