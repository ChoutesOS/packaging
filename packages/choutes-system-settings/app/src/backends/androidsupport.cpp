// SPDX-License-Identifier: GPL-3.0-or-later
#include "androidsupport.h"

#include <KLocalizedString>

#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QProcess>
#include <QStandardPaths>

namespace {
const QString helper = QStringLiteral(CHOUTES_LIBEXECDIR "/android");
const QString rootHelper = QStringLiteral(CHOUTES_LIBEXECDIR "/android-support");
} // namespace

AndroidSupport::AndroidSupport(QObject *parent)
    : QObject(parent)
{
    refresh();
}

AndroidSupport::~AndroidSupport()
{
    // the root helper cannot be killed from here; without its input it cancels and cleans up
    if (m_process) {
        disconnect(m_process, nullptr, this, nullptr);
        m_process->closeWriteChannel();
    }
}

void AndroidSupport::refresh()
{
    if (m_lister)
        return;
    auto *process = new QProcess(this);
    m_lister = process;
    connect(process, &QProcess::finished, this, [this, process] {
        process->deleteLater();
        m_lister.clear();
        m_info = QJsonDocument::fromJson(process->readAllStandardOutput()).toVariant().toMap();
        m_loaded = true;
        Q_EMIT changed();
    });
    process->start(helper, {QStringLiteral("info")});
}

void AndroidSupport::install()
{
    run(QStringLiteral("install"), {QStringLiteral("install")}, true);
}

void AndroidSupport::uninstall(bool deleteFiles)
{
    run(QStringLiteral("uninstall"), {deleteFiles ? QStringLiteral("remove-data") : QStringLiteral("remove")}, true);
}

void AndroidSupport::cancel()
{
    if (m_busy == QLatin1String("install") && m_process)
        m_process->closeWriteChannel();
}

void AndroidSupport::clearResult()
{
    m_result.clear();
    Q_EMIT changed();
}

void AndroidSupport::run(const QString &task, const QStringList &arguments, bool root)
{
    if (!m_busy.isEmpty())
        return;
    m_busy = task;
    m_result.clear();
    m_why.clear();
    m_step.clear();
    m_part = 0;
    m_received = m_total = 0;
    Q_EMIT changed();
    Q_EMIT progressChanged();

    auto *process = new QProcess(this);
    m_process = process;
    connect(process, &QProcess::readyReadStandardOutput, this, [this, process] {
        while (process->canReadLine())
            readLine(QString::fromUtf8(process->readLine()).trimmed());
    });
    connect(process, &QProcess::finished, this, [this, process, task](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        finish(task, status == QProcess::NormalExit && code == 0, code);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process, task](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        finish(task, false, 127);
    });
    if (root)
        process->start(QStringLiteral("pkexec"), QStringList{rootHelper} + arguments);
    else
        process->start(helper, arguments);
}

void AndroidSupport::finish(const QString &task, bool ok, int code)
{
    m_busy.clear();
    if (ok)
        m_result = QStringLiteral("done:") + task;
    else if (code != 126 || !m_why.isEmpty()) // 126: the password prompt was closed, nothing to say
        m_result = QStringLiteral("failed:%1:%2").arg(task, m_why);
    // the Start menu entries of the Android apps belong to the user
    if (ok && task == QLatin1String("uninstall"))
        QProcess::startDetached(helper, {QStringLiteral("tidy")});
    Q_EMIT changed();
    refresh();
}

void AndroidSupport::readLine(const QString &line)
{
    const QStringList words = line.split(QLatin1Char(':'));
    if (words.first() == QLatin1String("error")) {
        m_why = words.value(1);
        return;
    }
    if (words.first() == QLatin1String("step")) {
        m_step = words.value(1);
    } else if (words.first() == QLatin1String("progress") && words.size() == 4) {
        m_step = QStringLiteral("download");
        m_part = words.at(1).toInt();
        m_received = words.at(2).toDouble();
        m_total = words.at(3).toDouble();
    } else {
        return;
    }
    Q_EMIT progressChanged();
}

void AndroidSupport::chooseApp()
{
    auto *dialog = new QProcess(this);
    connect(dialog, &QProcess::finished, this, [this, dialog](int code) {
        dialog->deleteLater();
        const QString path = QString::fromUtf8(dialog->readAllStandardOutput()).trimmed();
        if (code == 0 && QFileInfo(path).isFile())
            run(QStringLiteral("add"), {QStringLiteral("install"), path});
    });
    QString folder = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    if (!QFileInfo(folder).isDir())
        folder = QDir::homePath();
    dialog->start(QStringLiteral("kdialog"),
                  {QStringLiteral("--title"), i18nc("@title:window", "Choose an Android app"),
                   QStringLiteral("--getopenfilename"), folder,
                   QStringLiteral("*.apk *.APK|%1 (*.apk)").arg(i18nc("@item:inlistbox file type", "Android apps"))});
}
