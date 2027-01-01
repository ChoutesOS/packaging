// SPDX-License-Identifier: GPL-3.0-or-later
// Apps > macOS Support: Mac apps on ChoutesOS, which Darling runs. Installing
// and removing it goes through the helper macos-support (root, pkexec); the Mac
// apps of this person through the helper macos.
#pragma once

#include <QObject>
#include <QPointer>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QProcess;

class MacosSupport : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // installed, version, problem, data, running, apps (id, name, version, icon, runs)
    Q_PROPERTY(QVariantMap info READ info NOTIFY changed)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    // "install", "remove", "add", "delete", "stop" or "" when nothing runs
    Q_PROPERTY(QString busy READ busy NOTIFY changed)
    // what the helper does right now: "download", "setup", "read", "copy", "remove"
    Q_PROPERTY(QString step READ step NOTIFY changed)
    // megabytes downloaded, and of how many; 0 when not known
    Q_PROPERTY(int doneMb READ doneMb NOTIFY changed)
    Q_PROPERTY(int totalMb READ totalMb NOTIFY changed)
    // "done:TASK" or "failed:WHY" once it ended, and the apps that are new
    Q_PROPERTY(QString result READ result NOTIFY changed)
    Q_PROPERTY(QStringList added READ added NOTIFY changed)
    // the app that closed by itself as soon as it was opened
    Q_PROPERTY(QString failedApp READ failedApp NOTIFY changed)

public:
    explicit MacosSupport(QObject *parent = nullptr);

    QVariantMap info() const { return m_info; }
    bool loaded() const { return m_loaded; }
    QString busy() const { return m_busy; }
    QString step() const { return m_step; }
    int doneMb() const { return m_doneMb; }
    int totalMb() const { return m_totalMb; }
    QString result() const { return m_result; }
    QStringList added() const { return m_added; }
    QString failedApp() const { return m_failedApp; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void install();
    // only the download can be stopped
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void remove(bool deleteFiles);
    // the file dialog, then the app in the file is installed
    Q_INVOKABLE void chooseFile();
    Q_INVOKABLE void addFile(const QString &path);
    Q_INVOKABLE void open(const QString &id, const QString &name);
    Q_INVOKABLE void openDemo();
    Q_INVOKABLE void deleteApp(const QString &id);
    Q_INVOKABLE void stopAll();
    Q_INVOKABLE void openLog();
    Q_INVOKABLE void clearResult();

    static QString helper();
    static QString rootHelper();
    // one line of a helper: step, progress, app or error (for the tests)
    void read(const QString &line);

Q_SIGNALS:
    void changed();

private:
    void start(const QString &task, const QString &program, const QStringList &arguments, const QStringList &then = {});
    void launch(const QStringList &arguments, const QString &name);

    QVariantMap m_info;
    bool m_loaded = false;
    bool m_again = false;
    QString m_busy;
    QString m_step;
    QString m_error;
    QString m_result;
    QString m_failedApp;
    QStringList m_added;
    int m_doneMb = 0;
    int m_totalMb = 0;
    QPointer<QProcess> m_process;
    QPointer<QProcess> m_lister;
};
