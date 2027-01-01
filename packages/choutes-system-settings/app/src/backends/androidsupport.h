// SPDX-License-Identifier: GPL-3.0-or-later
// Apps > Android Support: Android apps through Waydroid. The helper
// android-support (root, pkexec) downloads it and removes it; the helper
// android (the user) starts and stops Android and handles its apps.
// One object for the whole window: a download goes on while another page is open.
#pragma once

#include <QObject>
#include <QPointer>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

class QProcess;

class AndroidSupport : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    // what `android info` says
    Q_PROPERTY(QVariantMap info READ info NOTIFY changed)
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    // "install", "uninstall", "start", "stop", "open", "add", "launch", "remove" or "" when nothing runs
    Q_PROPERTY(QString busy READ busy NOTIFY changed)
    // "done:TASK", "failed:TASK:WHY" (WHY as the helpers say it, or "") or ""
    Q_PROPERTY(QString result READ result NOTIFY changed)
    // the installation: "packages", "download" or "setup", and the download in MB
    Q_PROPERTY(QString step READ step NOTIFY progressChanged)
    Q_PROPERTY(int part READ part NOTIFY progressChanged)
    Q_PROPERTY(double received READ received NOTIFY progressChanged)
    Q_PROPERTY(double total READ total NOTIFY progressChanged)

public:
    explicit AndroidSupport(QObject *parent = nullptr);
    ~AndroidSupport() override;

    QVariantMap info() const { return m_info; }
    bool loaded() const { return m_loaded; }
    QString busy() const { return m_busy; }
    QString result() const { return m_result; }
    QString step() const { return m_step; }
    int part() const { return m_part; }
    double received() const { return m_received; }
    double total() const { return m_total; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void install();
    // stops an installation that is not finished; what it had put on the PC goes
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void uninstall(bool deleteFiles);
    Q_INVOKABLE void start() { run(QStringLiteral("start"), {QStringLiteral("start")}); }
    Q_INVOKABLE void stop() { run(QStringLiteral("stop"), {QStringLiteral("stop")}); }
    Q_INVOKABLE void open() { run(QStringLiteral("open"), {QStringLiteral("open")}); }
    Q_INVOKABLE void launch(const QString &package) { run(QStringLiteral("launch"), {QStringLiteral("launch"), package}); }
    Q_INVOKABLE void remove(const QString &package) { run(QStringLiteral("remove"), {QStringLiteral("remove"), package}); }
    // the file dialog, then the .apk goes into Android
    Q_INVOKABLE void chooseApp();
    Q_INVOKABLE void clearResult();

    // one line a helper printed
    void readLine(const QString &line);

Q_SIGNALS:
    void changed();
    void progressChanged();

private:
    void run(const QString &task, const QStringList &arguments, bool root = false);
    void finish(const QString &task, bool ok, int code);

    QVariantMap m_info;
    bool m_loaded = false;
    QString m_busy;
    QString m_result;
    QString m_why;
    QString m_step;
    int m_part = 0;
    double m_received = 0;
    double m_total = 0;
    QPointer<QProcess> m_lister;
    QPointer<QProcess> m_process;
};
