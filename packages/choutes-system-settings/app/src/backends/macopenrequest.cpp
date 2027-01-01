// SPDX-License-Identifier: GPL-3.0-or-later
#include "macopenrequest.h"

#include "vpnimportrequest.h"

#include <QQmlEngine>

MacOpenRequest::MacOpenRequest(QObject *parent)
    : QObject(parent)
{
}

MacOpenRequest *MacOpenRequest::instance()
{
    static MacOpenRequest *shared = new MacOpenRequest;
    return shared;
}

MacOpenRequest *MacOpenRequest::create(QQmlEngine *, QJSEngine *)
{
    QQmlEngine::setObjectOwnership(instance(), QQmlEngine::CppOwnership);
    return instance();
}

bool MacOpenRequest::request(const QString &what)
{
    const QString path = VpnImportRequest::localFile(what);
    if (path.isEmpty())
        return false;
    m_pending = path;
    Q_EMIT pendingChanged();
    return true;
}

QString MacOpenRequest::take()
{
    const QString path = m_pending;
    if (!path.isEmpty()) {
        m_pending.clear();
        Q_EMIT pendingChanged();
    }
    return path;
}
