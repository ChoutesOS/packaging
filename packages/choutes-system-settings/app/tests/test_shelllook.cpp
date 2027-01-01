// SPDX-License-Identifier: GPL-3.0-or-later
// Personalization > Taskbar style: only Dynamic, Horizon and Mosaic are offered, and an account
// that still has a style that is gone shows the style that took its place.
#include "shelllook.h"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QStandardPaths>
#include <QTest>

class TestShellLook : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    void onlyThreeStyles()
    {
        const QString out = QStringLiteral(
            "islands\tDynamic\tThree round glass bars\n"
            "classic\tChoutesOS Classic\tOne long bar\n"
            "horizon\tHorizon\tOne glass bar\n"
            "bar\tMosaic\tA Start of tiles\n"
            "dock\tDock\tA floating dock\n"
            "side\tSide Bar\tOne bar on the left\n");
        const QVariantList styles = ShellLook::parseList(out);
        QCOMPARE(styles.size(), 3);
        QCOMPARE(styles[0].toMap().value(QStringLiteral("text")).toString(), QStringLiteral("Dynamic"));
        QCOMPARE(styles[1].toMap().value(QStringLiteral("text")).toString(), QStringLiteral("Horizon"));
        QCOMPARE(styles[2].toMap().value(QStringLiteral("text")).toString(), QStringLiteral("Mosaic"));
    }

    void goneStylesMove_data()
    {
        QTest::addColumn<QString>("saved");
        QTest::addColumn<QString>("shown");
        QTest::newRow("none") << QString() << QStringLiteral("islands");
        QTest::newRow("dock") << QStringLiteral("dock") << QStringLiteral("islands");
        QTest::newRow("side") << QStringLiteral("side") << QStringLiteral("islands");
        QTest::newRow("classic") << QStringLiteral("classic") << QStringLiteral("bar");
        QTest::newRow("seven") << QStringLiteral("seven") << QStringLiteral("bar");
        QTest::newRow("horizon") << QStringLiteral("horizon") << QStringLiteral("horizon");
        QTest::newRow("bar") << QStringLiteral("bar") << QStringLiteral("bar");
    }
    void goneStylesMove()
    {
        QFETCH(QString, saved);
        QFETCH(QString, shown);
        auto config = KSharedConfig::openConfig(QStringLiteral("choutesrc"));
        KConfigGroup group = config->group(QStringLiteral("Taskbar"));
        if (saved.isEmpty())
            group.deleteEntry("Style");
        else
            group.writeEntry("Style", saved);
        config->sync();
        ShellLook look;
        QCOMPARE(look.look(), shown);
    }
};

QTEST_MAIN(TestShellLook)
#include "test_shelllook.moc"
