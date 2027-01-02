// SPDX-License-Identifier: GPL-3.0-or-later
#include "macossupport.h"

#include <KLocalizedString>

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

MacosSupport::MacosSupport(QObject *parent)
    : QObject(parent)
{
    refresh();
}

QString MacosSupport::helper()
{
    return QStringLiteral(CHOUTES_LIBEXECDIR "/macos");
}

QString MacosSupport::rootHelper()
{
    return QStringLiteral(CHOUTES_LIBEXECDIR "/macos-support");
}

void MacosSupport::refresh()
{
    if (m_lister) {
        // what it says may be from before the last change: once more after it
        m_again = true;
        return;
    }
    auto *process = new QProcess(this);
    m_lister = process;
    const auto finish = [this, process] {
        process->deleteLater();
        m_lister.clear();
        m_info = QJsonDocument::fromJson(process->readAllStandardOutput()).toVariant().toMap();
        m_loaded = true;
        Q_EMIT changed();
        if (m_again) {
            m_again = false;
            refresh();
        }
    };
    connect(process, &QProcess::finished, this, finish);
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish();
    });
    process->start(helper(), {QStringLiteral("info")});
}

void MacosSupport::read(const QString &line)
{
    const QString value = line.section(QLatin1Char(':'), 1);
    if (line.startsWith(QLatin1String("step:"))) {
        m_step = value;
        m_doneMb = m_totalMb = 0;
    } else if (line.startsWith(QLatin1String("progress:"))) {
        m_doneMb = value.section(QLatin1Char(':'), 0, 0).toInt();
        m_totalMb = value.section(QLatin1Char(':'), 1, 1).toInt();
    } else if (line.startsWith(QLatin1String("app:"))) {
        m_added << value;
    } else if (line.startsWith(QLatin1String("error:"))) {
        m_error = value;
    } else {
        return;
    }
    Q_EMIT changed();
}

void MacosSupport::start(const QString &task, const QString &program, const QStringList &arguments, const QStringList &then)
{
    if (!m_busy.isEmpty())
        return;
    m_busy = task;
    m_step.clear();
    m_error.clear();
    m_result.clear();
    m_failedApp.clear();
    m_added.clear();
    m_doneMb = m_totalMb = 0;
    Q_EMIT changed();

    auto *process = new QProcess(this);
    m_process = process;
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        while (process->canReadLine())
            read(QString::fromUtf8(process->readLine()).trimmed());
    });
    const auto finish = [this, process, task, then](bool ok) {
        process->deleteLater();
        m_busy.clear();
        if (ok && !then.isEmpty()) {
            // the next step, as the person who asked (their own files only)
            start(task, helper(), then);
            return;
        }
        // a password prompt that was closed is no failure to explain
        m_result = ok ? QStringLiteral("done:") + task : QStringLiteral("failed:") + (m_error.isEmpty() ? task : m_error);
        m_step.clear();
        Q_EMIT changed();
        refresh();
    };
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) {
        finish(status == QProcess::NormalExit && code == 0);
    });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    process->start(program, arguments);
}

void MacosSupport::install()
{
    start(QStringLiteral("install"), QStringLiteral("pkexec"), {rootHelper(), QStringLiteral("install")});
}

void MacosSupport::cancel()
{
    if (m_process && m_busy == QLatin1String("install"))
        m_process->closeWriteChannel();
}

void MacosSupport::remove(bool deleteFiles)
{
    // removing the package closes the Mac apps; their files go only once the password was given
    start(QStringLiteral("remove"), QStringLiteral("pkexec"), {rootHelper(), QStringLiteral("remove")},
          {deleteFiles ? QStringLiteral("purge") : QStringLiteral("tidy")});
}

void MacosSupport::chooseFile()
{
    auto *dialog = new QProcess(this);
    connect(dialog, &QProcess::finished, this, [this, dialog](int code) {
        dialog->deleteLater();
        // only the line end goes: a file name may begin or end with a space
        QString path = QString::fromUtf8(dialog->readAllStandardOutput());
        if (path.endsWith(QLatin1Char('\n')))
            path.chop(1);
        if (code == 0)
            addFile(path);
    });
    QString start = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    if (!QFileInfo(start).isDir())
        start = QDir::homePath();
    dialog->start(QStringLiteral("kdialog"),
                  {QStringLiteral("--title"), i18nc("@title:window", "Choose a Mac app"), QStringLiteral("--getopenfilename"), start,
                   // the way Qt writes file types: kdialog hands them over like this
                   QStringLiteral("%1 (*.dmg *.DMG *.pkg *.PKG *.zip *.ZIP *.tar *.tar.gz *.tgz *.tar.bz2 *.tbz *.tar.xz *.txz)|%2 (*)")
                       .arg(i18nc("@item file type", "Mac apps"), i18nc("@item file type", "All files"))});
}

void MacosSupport::addFile(const QString &path)
{
    if (QFileInfo(path).isFile())
        start(QStringLiteral("add"), helper(), {QStringLiteral("install"), path});
}

void MacosSupport::launch(const QStringList &arguments, const QString &name)
{
    m_failedApp.clear();
    Q_EMIT changed();
    // lives as long as the app, also after Settings is closed
    auto *process = new QProcess;
    connect(process, &QProcess::finished, process, &QObject::deleteLater);
    connect(process, &QProcess::finished, this, [this, name](int code) {
        if (code != 0) {
            m_failedApp = name;
            Q_EMIT changed();
        }
        refresh();
    });
    process->start(helper(), arguments);
    // by then it shows that Mac apps are open
    QTimer::singleShot(4000, this, &MacosSupport::refresh);
}

void MacosSupport::open(const QString &id, const QString &name)
{
    launch({QStringLiteral("launch"), id}, name);
}

void MacosSupport::openDemo()
{
    launch({QStringLiteral("demo")}, i18nc("@info the chess game of macOS", "Chess"));
}

void MacosSupport::deleteApp(const QString &id)
{
    start(QStringLiteral("delete"), helper(), {QStringLiteral("remove"), id});
}

void MacosSupport::stopAll()
{
    start(QStringLiteral("stop"), helper(), {QStringLiteral("stop")});
}

void MacosSupport::clearResult()
{
    m_result.clear();
    m_failedApp.clear();
    Q_EMIT changed();
}

void MacosSupport::openLog()
{
    const QString log = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/choutes/macos-support.log");
    if (QFileInfo::exists(log))
        QDesktopServices::openUrl(QUrl::fromLocalFile(log));
}
