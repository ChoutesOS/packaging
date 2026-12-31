// SPDX-License-Identifier: GPL-3.0-or-later
#include "packageinstall.h"

#include <KLocalizedString>
#include <PackageKit/Daemon>
#include <PackageKit/Transaction>

#include <memory>

PackageInstall::PackageInstall(QObject *parent)
    : QObject(parent)
{
}

void PackageInstall::fail(const QString &why)
{
    m_busy = false;
    m_percent = -1;
    m_error = why.isEmpty() ? i18nc("@info", "The download didn't finish. Check the internet connection and try again.") : why;
    Q_EMIT changed();
}

void PackageInstall::install()
{
    if (m_busy || m_packages.isEmpty())
        return;
    m_busy = true;
    m_percent = -1;
    m_error.clear();
    Q_EMIT changed();

    // the newest version of each name that isn't on this PC yet
    auto ids = std::make_shared<QStringList>();
    auto error = std::make_shared<QString>();
    PackageKit::Transaction *t = PackageKit::Daemon::resolve(m_packages, PackageKit::Transaction::FilterNotInstalled | PackageKit::Transaction::FilterNewest
                                                                             | PackageKit::Transaction::FilterArch);
    m_transaction = t;
    connect(t, &PackageKit::Transaction::package, this, [ids](PackageKit::Transaction::Info, const QString &id, const QString &) {
        *ids << id;
    });
    connect(t, &PackageKit::Transaction::errorCode, this, [error](PackageKit::Transaction::Error, const QString &details) {
        *error = details;
    });
    connect(t, &PackageKit::Transaction::finished, this, [this, ids, error](PackageKit::Transaction::Exit exit) {
        if (exit != PackageKit::Transaction::ExitSuccess)
            return fail(*error);
        if (ids->isEmpty()) {
            // nothing left to get: everything is already here
            m_busy = false;
            Q_EMIT changed();
            Q_EMIT installed();
            return;
        }
        installIds(*ids);
    });
}

void PackageInstall::installIds(const QStringList &ids)
{
    PackageKit::Transaction *t = PackageKit::Daemon::installPackages(ids);
    m_transaction = t;
    auto error = std::make_shared<QString>();
    connect(t, &PackageKit::Transaction::percentageChanged, this, [this, t] {
        const uint p = t->percentage();
        // 101 means "not known"
        const int now = p <= 100 ? int(p) : -1;
        if (now != m_percent) {
            m_percent = now;
            Q_EMIT changed();
        }
    });
    connect(t, &PackageKit::Transaction::errorCode, this, [error](PackageKit::Transaction::Error code, const QString &details) {
        *error = code == PackageKit::Transaction::ErrorNotAuthorized ? i18nc("@info", "The administrator password wasn't given, so nothing was installed.")
                                                                      : details;
    });
    connect(t, &PackageKit::Transaction::finished, this, [this, error](PackageKit::Transaction::Exit exit) {
        if (exit == PackageKit::Transaction::ExitCancelled)
            return fail(i18nc("@info", "Installing was stopped."));
        if (exit != PackageKit::Transaction::ExitSuccess)
            return fail(*error);
        m_busy = false;
        m_percent = -1;
        Q_EMIT changed();
        Q_EMIT installed();
    });
}
