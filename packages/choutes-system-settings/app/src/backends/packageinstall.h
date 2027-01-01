// SPDX-License-Identifier: GPL-3.0-or-later
// A part of ChoutesOS that a page needs and this PC doesn't have yet:
// installs its packages through PackageKit, which asks for the
// administrator password itself, with progress and the reason when it fails.
// The page says on its own whether the part is missing; this only installs.
#pragma once

#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QtQml/qqmlregistration.h>

namespace PackageKit
{
class Transaction;
}

class PackageInstall : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QStringList packages MEMBER m_packages NOTIFY packagesChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    // 0-100, -1 while not known
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    // why the last try failed, "" when it didn't
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    explicit PackageInstall(QObject *parent = nullptr);

    bool busy() const { return m_busy; }
    int percent() const { return m_percent; }
    QString error() const { return m_error; }

    Q_INVOKABLE void install();

Q_SIGNALS:
    void packagesChanged();
    void changed();
    void installed();

private:
    void fail(const QString &why);
    void installIds(const QStringList &ids);

    QStringList m_packages;
    bool m_busy = false;
    int m_percent = -1;
    QString m_error;
    QPointer<PackageKit::Transaction> m_transaction;
};
