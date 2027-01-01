// SPDX-License-Identifier: GPL-3.0-or-later
// Gaming > Tritron Launcher: the settings of Tritron Launcher, which has no
// settings window of its own. Everything goes through its command line, as the user:
//   tritron-launcher --settings-get               one JSON object
//   tritron-launcher --settings-set KEY=VALUE...  saves, prints the same JSON (exit 2: refused)
//   tritron-launcher --clear-logs                 deletes the game logs, prints the JSON
//   tritron-launcher --open NAME                  a page of the Tritron Launcher window
// An open Tritron Launcher window follows its config file by itself. A PC that
// still has Choutes Play (its old name) is driven through choutes-play.
#pragma once

#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class TritronLauncherSettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool installed READ installed CONSTANT)
    // the JSON of --settings-get: version, values, choices, defaults, environment, logs_size, available
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    // the line Tritron Launcher printed when it refused a value, "" otherwise
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    explicit TritronLauncherSettings(QObject *parent = nullptr);

    bool installed() const;
    QVariantMap state() const { return m_state; }
    bool loaded() const { return !m_state.isEmpty(); }
    bool busy() const { return m_busy; }
    QString error() const { return m_error; }

    Q_INVOKABLE void refresh();
    // a boolean is written as true/false, a list (environment) as JSON
    Q_INVOKABLE void set(const QString &key, const QVariant &value);
    Q_INVOKABLE void clearLogs();
    // proton-manager, winetricks, winecfg, backup or restore
    Q_INVOKABLE void open(const QString &name);

    // KEY=VALUE for --settings-set (for the tests)
    static QString argument(const QString &key, const QVariant &value);

Q_SIGNALS:
    void changed();
    void busyChanged();

private:
    void run(const QStringList &args);

    QVariantMap m_state;
    bool m_busy = false;
    QString m_error;
};
