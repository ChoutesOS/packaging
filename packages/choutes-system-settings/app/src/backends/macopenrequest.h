// SPDX-License-Identifier: GPL-3.0-or-later
// "Open this Mac file": a .dmg or .pkg double-clicked in Files, or
// `choutes-settings --open-mac file.dmg`, asks the macOS Support page to
// install the app in it. One request waits here until the page is on
// screen and takes it, as VpnImportRequest does for a VPN.
#pragma once

#include <QObject>
#include <QString>
#include <QtQml/qqmlregistration.h>

class QQmlEngine;
class QJSEngine;

class MacOpenRequest : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // the file asked for and not taken yet, as a local path; "" when none
    Q_PROPERTY(QString pending READ pending NOTIFY pendingChanged)

public:
    static MacOpenRequest *instance();
    static MacOpenRequest *create(QQmlEngine *, QJSEngine *);

    QString pending() const { return m_pending; }
    // false when `what` is not a readable file
    bool request(const QString &what);
    // hands the file over once
    Q_INVOKABLE QString take();

Q_SIGNALS:
    void pendingChanged();

private:
    explicit MacOpenRequest(QObject *parent = nullptr);
    QString m_pending;
};
