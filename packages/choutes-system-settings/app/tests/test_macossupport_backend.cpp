// SPDX-License-Identifier: GPL-3.0-or-later
// Apps > macOS Support: what its helpers say, read the way the page needs it,
// and the Mac file another program hands over.
#include "macopenrequest.h"
#include "macossupport.h"

#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

class TestMacosSupport : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void lines()
    {
        MacosSupport mac;
        mac.read(QStringLiteral("step:download"));
        QCOMPARE(mac.step(), QStringLiteral("download"));
        mac.read(QStringLiteral("progress:12:365"));
        QCOMPARE(mac.doneMb(), 12);
        QCOMPARE(mac.totalMb(), 365);
        mac.read(QStringLiteral("step:setup"));
        QCOMPARE(mac.totalMb(), 0);
        // a name may hold the sign that parts the line
        mac.read(QStringLiteral("app:Chess: the game"));
        QCOMPARE(mac.added(), QStringList{QStringLiteral("Chess: the game")});

        QSignalSpy spy(&mac, &MacosSupport::changed);
        mac.read(QStringLiteral("anything else"));
        QCOMPARE(spy.count(), 0);
    }

    // without Darling the page still gets its answer
    void nothingInstalled()
    {
        MacosSupport mac;
        QTRY_VERIFY(mac.loaded());
        QVERIFY(!mac.info().value(QStringLiteral("installed")).toBool());
        QVERIFY(mac.busy().isEmpty());
        mac.addFile(QStringLiteral("/nonexistent.dmg"));
        QVERIFY(mac.busy().isEmpty());
    }

    void handedOver()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("My App.dmg"));
        QFile file(path);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.close();
        auto *request = MacOpenRequest::instance();
        QVERIFY(!request->request(dir.filePath(QStringLiteral("none.dmg"))));
        QVERIFY(request->request(path));
    }
};

QTEST_MAIN(TestMacosSupport)
#include "test_macossupport_backend.moc"
