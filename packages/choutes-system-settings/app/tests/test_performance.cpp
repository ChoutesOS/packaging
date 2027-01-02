// SPDX-License-Identifier: GPL-3.0-or-later
// Performance options: every effect read and written in config folders of
// the test's own, the four choices, the low-end guess, and the page loads
// with every searchable row on it.
#include "accessibility.h"
#include "performance.h"
#include "windoweffects.h"

#include <KConfig>
#include <KConfigGroup>
#include <KLocalizedContext>
#include <KLocalizedString>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickView>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

namespace {

QStringList qmlWarnings;

void collect(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
    if (type != QtDebugMsg && type != QtInfoMsg
        && (qstrcmp(context.category, "qml") == 0 || qstrncmp(context.category, "qt.qml", 6) == 0
            || message.contains(QLatin1String("qrc:")))) {
        qmlWarnings << message;
    }
    fprintf(stderr, "%s\n", qPrintable(message));
}

void writeFile(const QString &path, const QByteArray &text)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        f.write(text);
}

QString entry(const QString &path, const QString &group, const QString &key)
{
    KConfig config(path, KConfig::SimpleConfig);
    return config.group(group).readEntry(key, QStringLiteral("<unset>"));
}

// what ChoutesOS ships in /etc/xdg/kwinrc (packages/choutes-plasma-theme/kwinrc)
const QByteArray choutesKwin =
    "[Plugins]\n"
    "choutes_windowsEnabled=true\nchoutes_popupsEnabled=true\nchoutes_minimizeEnabled=true\n"
    "scaleEnabled=false\nglideEnabled=false\nsquashEnabled=false\nmagiclampEnabled=false\n"
    "slidingpopupsEnabled=false\nfadingpopupsEnabled=false\nmaximizeEnabled=true\n";

// KWin 6.8.4's support information, the lines that matter
QString kwinSays(const QString &renderer, const QString &gpuClass, const QString &gl)
{
    return QStringLiteral("Compositing Type: OpenGL ES\nOpenGL vendor string: x\nOpenGL renderer string: %1\nDriver: x\nGPU class: %2\n"
                          "OpenGL version: %3\n").arg(renderer, gpuClass, gl);
}
const QString goodGpu = kwinSays(QStringLiteral("AMD Radeon RX 6600 (radeonsi, navi23)"), QStringLiteral("Unknown"), QStringLiteral("3.2"));

struct FakeBlur : WindowEffects::Backend {
    bool lastEnable = false;
    bool available() const override { return true; }
    void setBlur(QWindow *, bool enable, const QRect &) override { lastEnable = enable; }
};

} // namespace

class TestPerformance : public QObject
{
    Q_OBJECT

    QTemporaryDir m_dir;
    QString m_home;
    QString m_system;

    QString user(const QString &file) const { return m_home + QLatin1Char('/') + file; }

private Q_SLOTS:
    void initTestCase()
    {
        KLocalizedString::setApplicationDomain("choutes-settings");
        QVERIFY(m_dir.isValid());
        m_home = m_dir.filePath(QStringLiteral("config"));
        m_system = m_dir.filePath(QStringLiteral("xdg"));
        qputenv("XDG_CONFIG_HOME", m_home.toUtf8());
        qputenv("XDG_CONFIG_DIRS", m_system.toUtf8());
        qputenv("XDG_DATA_HOME", m_dir.filePath(QStringLiteral("data")).toUtf8());
        qputenv("HOME", m_dir.filePath(QStringLiteral("home")).toUtf8());
        qputenv("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent");
    }

    void init()
    {
        for (const QString &dir : {m_home, m_system}) {
            QDir(dir).removeRecursively();
            QDir().mkpath(dir);
        }
        writeFile(m_system + QStringLiteral("/kwinrc"), choutesKwin);
        for (const char *name : {"kdeglobals", "kwinrc", "choutesrc"})
            KSharedConfig::openConfig(QString::fromLatin1(name))->reparseConfiguration();
    }

    void effectiveMode()
    {
        // nothing chosen yet: the files say it
        QCOMPARE(PerformanceSettings::effectiveMode(QString(), 7, 7, false), QStringLiteral("auto"));
        QCOMPARE(PerformanceSettings::effectiveMode(QString(), 7, 7, true), QStringLiteral("appearance"));
        QCOMPARE(PerformanceSettings::effectiveMode(QString(), 0, 7, false), QStringLiteral("performance"));
        QCOMPARE(PerformanceSettings::effectiveMode(QString(), 0, 7, true), QStringLiteral("auto"));
        QCOMPARE(PerformanceSettings::effectiveMode(QString(), 3, 7, false), QStringLiteral("custom"));
        // a choice holds while the files agree with it
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("appearance"), 7, 7, false), QStringLiteral("appearance"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("performance"), 0, 7, false), QStringLiteral("performance"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("auto"), 0, 7, true), QStringLiteral("auto"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("custom"), 7, 7, false), QStringLiteral("custom"));
        // and becomes Custom when a switch was flipped elsewhere
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("performance"), 1, 7, false), QStringLiteral("custom"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("appearance"), 6, 7, false), QStringLiteral("custom"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("auto"), 7, 7, true), QStringLiteral("custom"));
        QCOMPARE(PerformanceSettings::effectiveMode(QStringLiteral("garbage"), 7, 7, false), QStringLiteral("auto"));
    }

    void lowEnd_data()
    {
        QTest::addColumn<QString>("kwin");
        QTest::addColumn<qint64>("memoryMiB");
        QTest::addColumn<int>("threads");
        QTest::addColumn<bool>("slow");
        const QString good = goodGpu;
        QTest::newRow("gaming PC") << good << qint64(15900) << 12 << false;
        QTest::newRow("8 GB, 4 threads, Intel HD 520")
            << kwinSays(QStringLiteral("Mesa Intel(R) HD Graphics 520 (SKL GT2)"), QStringLiteral("Unknown"), QStringLiteral("3.2"))
            << qint64(7800) << 4 << false;
        QTest::newRow("Sandy Bridge, 6 GB")
            << kwinSays(QStringLiteral("Mesa Intel(R) HD Graphics 3000 (SNB GT2)"), QStringLiteral("SandyBridge"), QStringLiteral("3.0"))
            << qint64(5800) << 4 << false;
        // memory: a "4 GB" PC reports a little less
        QTest::newRow("4 GB") << good << qint64(3800) << 4 << true;
        QTest::newRow("1 GB") << good << qint64(950) << 4 << true;
        // processor
        QTest::newRow("2 threads") << good << qint64(7800) << 2 << true;
        QTest::newRow("1 thread") << good << qint64(7800) << 1 << true;
        // graphics
        QTest::newRow("llvmpipe") << kwinSays(QStringLiteral("llvmpipe (LLVM 21.1.8, 256 bits)"), QStringLiteral("Unknown"), QStringLiteral("3.2"))
                                  << qint64(15900) << 12 << true;
        QTest::newRow("softpipe") << kwinSays(QStringLiteral("softpipe"), QStringLiteral("Unknown"), QStringLiteral("3.2")) << qint64(15900) << 12 << true;
        QTest::newRow("no OpenGL") << QStringLiteral("Compositing\n===========\nSomething is really broken, no supported compositing type is used")
                                   << qint64(15900) << 12 << true;
        QTest::newRow("Intel i965") << kwinSays(QStringLiteral("Mesa Intel(R) GM45"), QStringLiteral("i965"), QStringLiteral("3.0"))
                                    << qint64(7800) << 4 << true;
        QTest::newRow("Intel i915/i945") << kwinSays(QStringLiteral("i915 (chipset: 945GM)"), QStringLiteral("i915/i945"), QStringLiteral("2.0"))
                                         << qint64(7800) << 4 << true;
        QTest::newRow("OpenGL 2") << kwinSays(QStringLiteral("ATI RV515"), QStringLiteral("R500"), QStringLiteral("2.0")) << qint64(7800) << 4 << true;
        // nothing known: not slow
        QTest::newRow("unknown") << QString() << qint64(0) << 0 << false;
    }

    void lowEnd()
    {
        QFETCH(QString, kwin);
        QFETCH(qint64, memoryMiB);
        QFETCH(int, threads);
        QFETCH(bool, slow);
        QCOMPARE(PerformanceSettings::isLowEnd(kwin, memoryMiB * 1024, threads), slow);
    }

    // sign-in on a slow PC nobody has touched: everything costly goes off
    void signInSlowPc()
    {
        PerformanceSettings p;
        p.setLowEnd(true);
        p.applyAutomatic(true);
        QVERIFY(!p.animations());
        QVERIFY(!p.transparency());
        QCOMPARE(p.mode(), QStringLiteral("auto"));
        QCOMPARE(entry(user(QStringLiteral("kdeglobals")), QStringLiteral("ChoutesOS"), QStringLiteral("TransparencyEffects")), QStringLiteral("false"));
        QCOMPARE(entry(user(QStringLiteral("kdeglobals")), QStringLiteral("KDE"), QStringLiteral("AnimationDurationFactor")), QStringLiteral("0"));
        QCOMPARE(entry(user(QStringLiteral("kwinrc")), QStringLiteral("Plugins"), QStringLiteral("blurEnabled")), QStringLiteral("false"));

        // the next sign-in, the window manager silent: nothing comes back on
        p.setLowEnd(false);
        p.applyAutomatic(false);
        QVERIFY(!p.transparency());
        // a better graphics card or more memory: the effects are back
        p.applyAutomatic(true);
        QVERIFY(p.transparency());
        QVERIFY(p.animations());
        // and slow again
        p.setLowEnd(true);
        p.applyAutomatic(true);
        QVERIFY(!p.animations());
    }

    // sign-in on a strong PC: nothing is written, everything stays on
    void signInStrongPc()
    {
        PerformanceSettings p;
        p.setLowEnd(false);
        p.applyAutomatic(true);
        QVERIFY(p.animations());
        QVERIFY(p.transparency());
        QCOMPARE(p.mode(), QStringLiteral("auto"));
        QVERIFY(!QFile::exists(user(QStringLiteral("kdeglobals"))));
        QVERIFY(!QFile::exists(user(QStringLiteral("kwinrc"))));
    }

    // the user's own choice wins at every later sign-in, whichever page it was made on
    void signInUserChose()
    {
        PerformanceSettings p;
        p.setLowEnd(true);
        p.applyAutomatic(true);
        QVERIFY(!p.transparency());

        // Performance options: glass back on
        p.setEffect(QStringLiteral("transparency"), true);
        p.applyAutomatic(true);
        QVERIFY(p.transparency());
        QVERIFY(!p.animations());

        // Accessibility > Visual effects: both back on
        p.setMode(QStringLiteral("auto"));
        QVERIFY(!p.transparency());
        VisualEffectsSettings v;
        v.setTransparency(true);
        QCOMPARE(entry(user(QStringLiteral("kdeglobals")), QStringLiteral("ChoutesOS"), QStringLiteral("VisualEffectsMode")), QStringLiteral("custom"));
        v.setAnimations(true);
        p.applyAutomatic(true);
        QVERIFY(p.transparency());
        QVERIFY(p.animations());

        // Best appearance on a slow PC, best performance on a strong one
        p.setMode(QStringLiteral("appearance"));
        p.applyAutomatic(true);
        QVERIFY(p.transparency());
        p.setLowEnd(false);
        p.setMode(QStringLiteral("performance"));
        p.applyAutomatic(true);
        QVERIFY(!p.transparency());
    }

    // a switch flipped before the choice was kept counts as the user's choice
    void signInOlderChoice()
    {
        writeFile(user(QStringLiteral("kdeglobals")), "[ChoutesOS]\nTransparencyEffects=true\n");
        PerformanceSettings p;
        p.reload();
        p.setLowEnd(true);
        p.applyAutomatic(true);
        QVERIFY(p.transparency());
        QVERIFY(p.animations());

        writeFile(user(QStringLiteral("kdeglobals")), "[KDE]\nAnimationDurationFactor=0.5\n");
        p.reload();
        p.applyAutomatic(true);
        QVERIFY(p.animations());
    }

    void effectsDefault()
    {
        PerformanceSettings p;
        for (const QString &id : PerformanceSettings::effectIds)
            QVERIFY2(p.effect(id), qPrintable(id));
        QCOMPARE(p.mode(), QStringLiteral("auto"));
        QVERIFY(!p.effect(QStringLiteral("no-such-effect")));

        // and in an account as choutes-motion leaves it at the first sign-in
        writeFile(user(QStringLiteral("kwinrc")), "[Plugins]\nscaleEnabled=false\nglideEnabled=false\nfadeEnabled=false\nsquashEnabled=false\n"
                                                  "magiclampEnabled=true\nfadingpopupsEnabled=false\nslidingpopupsEnabled=false\nmaximizeEnabled=false\n");
        p.reload();
        for (const QString &id : PerformanceSettings::effectIds)
            QVERIFY2(p.effect(id), qPrintable(id));
    }

    void effectsWrite()
    {
        PerformanceSettings p;
        QSignalSpy changed(&p, &PerformanceSettings::changed);
        const QString kwin = user(QStringLiteral("kwinrc"));
        const QString globals = user(QStringLiteral("kdeglobals"));
        const QString choutesrc = user(QStringLiteral("choutesrc"));
        const QString plugins = QStringLiteral("Plugins");

        p.setEffect(QStringLiteral("window-open"), false);
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_windowsEnabled")), QStringLiteral("false"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("scaleEnabled")), QStringLiteral("<unset>"));
        QVERIFY(!p.windowOpen());
        QCOMPARE(p.mode(), QStringLiteral("custom"));
        QCOMPARE(entry(globals, QStringLiteral("ChoutesOS"), QStringLiteral("VisualEffectsMode")), QStringLiteral("custom"));

        p.setEffect(QStringLiteral("minimize"), false);
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_minimizeEnabled")), QStringLiteral("false"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_maximizeEnabled")), QStringLiteral("false"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("magiclampEnabled")), QStringLiteral("false"));
        p.setEffect(QStringLiteral("menus"), false);
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_popupsEnabled")), QStringLiteral("false"));
        p.setEffect(QStringLiteral("desktops"), false);
        QCOMPARE(entry(kwin, plugins, QStringLiteral("slideEnabled")), QStringLiteral("false"));
        p.setEffect(QStringLiteral("shadows"), false);
        QCOMPARE(entry(choutesrc, QStringLiteral("Common"), QStringLiteral("ShadowSize")), QStringLiteral("ShadowNone"));
        QVERIFY(!p.shadows());
        p.setEffect(QStringLiteral("animations"), false);
        QCOMPARE(entry(globals, QStringLiteral("KDE"), QStringLiteral("AnimationDurationFactor")), QStringLiteral("0"));
        p.setEffect(QStringLiteral("transparency"), false);
        QCOMPARE(entry(globals, QStringLiteral("ChoutesOS"), QStringLiteral("TransparencyEffects")), QStringLiteral("false"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("blurEnabled")), QStringLiteral("false"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("contrastEnabled")), QStringLiteral("false"));
        QCOMPARE(changed.count(), 7);

        // on: back to the system's own value
        p.setEffect(QStringLiteral("shadows"), true);
        QCOMPARE(entry(choutesrc, QStringLiteral("Common"), QStringLiteral("ShadowSize")), QStringLiteral("<unset>"));
        QVERIFY(p.shadows());
        p.setEffect(QStringLiteral("minimize"), true);
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_minimizeEnabled")), QStringLiteral("<unset>"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("magiclampEnabled")), QStringLiteral("true"));
        QCOMPARE(entry(kwin, plugins, QStringLiteral("choutes_maximizeEnabled")), QStringLiteral("<unset>"));
        p.setEffect(QStringLiteral("animations"), true);
        QCOMPARE(entry(globals, QStringLiteral("KDE"), QStringLiteral("AnimationDurationFactor")), QStringLiteral("1"));
        QVERIFY(p.animations());

        // the same value again: nothing happens
        const int before = changed.count();
        p.setEffect(QStringLiteral("animations"), true);
        p.setEffect(QStringLiteral("nothing"), false);
        QCOMPARE(changed.count(), before);
    }

    // the window border's own value for "no shadow" reads as off too
    void wobblyWindows()
    {
        const QString kwin = user(QStringLiteral("kwinrc"));
        const QString plugins = QStringLiteral("Plugins");
        const QString key = QStringLiteral("wobblywindowsEnabled");
        PerformanceSettings p;
        // off until asked for, and not part of "best appearance"
        QVERIFY(p.wobblyAvailable());
        QVERIFY(!p.wobblyWindows());
        p.setMode(QStringLiteral("appearance"));
        QVERIFY(!p.wobblyWindows());
        QCOMPARE(entry(kwin, plugins, key), QStringLiteral("<unset>"));

        p.setWobblyWindows(true);
        QVERIFY(p.wobblyWindows());
        QCOMPARE(entry(kwin, plugins, key), QStringLiteral("true"));
        QCOMPARE(p.mode(), QStringLiteral("custom"));

        // animations off cuts it, and it cannot be turned on meanwhile
        p.setEffect(QStringLiteral("animations"), false);
        QVERIFY(!p.wobblyWindows());
        QCOMPARE(entry(kwin, plugins, key), QStringLiteral("<unset>"));
        p.setWobblyWindows(true);
        QCOMPARE(entry(kwin, plugins, key), QStringLiteral("<unset>"));

        // "best performance" cuts it too
        p.setEffect(QStringLiteral("animations"), true);
        p.setWobblyWindows(true);
        QVERIFY(p.wobblyWindows());
        p.setMode(QStringLiteral("performance"));
        QVERIFY(!p.wobblyWindows());
        QCOMPARE(entry(kwin, plugins, key), QStringLiteral("<unset>"));
    }

    // KWin on the software renderer cannot load the effect: the switch
    // stays off and cannot be turned on, with a sentence saying why
    void wobblyNeedsGraphicsThatCanDrawIt()
    {
        const QString kwin = user(QStringLiteral("kwinrc"));
        const QString key = QStringLiteral("wobblywindowsEnabled");
        PerformanceSettings p;
        p.setEffect(QStringLiteral("animations"), true);
        QVERIFY(p.wobblySupported());
        p.setWobblySupported(false);
        QVERIFY(!p.wobblySupported());
        p.setWobblyWindows(true);
        QVERIFY(!p.wobblyWindows());
        QCOMPARE(entry(kwin, QStringLiteral("Plugins"), key), QStringLiteral("<unset>"));
        p.setWobblySupported(true);
        p.setWobblyWindows(true);
        QVERIFY(p.wobblyWindows());
        p.setWobblyWindows(false);

        QFile page(QStringLiteral(SOURCE_DIR "/src/qml/pages/system/PerformancePage.qml"));
        QVERIFY(page.open(QIODevice::ReadOnly));
        const QString text = QString::fromUtf8(page.readAll());
        QVERIFY(text.contains(QLatin1String("perf.wobblyAvailable && perf.wobblySupported && perf.animations")));
        QVERIFY(text.contains(QLatin1String("Your PC's graphics can't show this effect")));
    }

    void wobblyNeedsPlasma()
    {
        QVERIFY(PerformanceSettings::isPlasmaSession(QStringLiteral("KDE")));
        QVERIFY(PerformanceSettings::isPlasmaSession(QString()));
        QVERIFY(!PerformanceSettings::isPlasmaSession(QStringLiteral("Hyprland")));
        QVERIFY(!PerformanceSettings::isPlasmaSession(QStringLiteral("ChoutesOS:Hyprland")));
    }

    void shadowsFromBorderSettings()
    {
        writeFile(user(QStringLiteral("choutesrc")), "[Common]\nShadowSize=0\n");
        PerformanceSettings p;
        QVERIFY(!p.shadows());
        writeFile(user(QStringLiteral("choutesrc")), "[Common]\nShadowSize=ShadowSmall\n");
        p.reload();
        QVERIFY(p.shadows());
    }

    void modes()
    {
        PerformanceSettings p;
        p.setMode(QStringLiteral("performance"));
        for (const QString &id : PerformanceSettings::effectIds)
            QVERIFY2(!p.effect(id), qPrintable(id));
        QCOMPARE(p.mode(), QStringLiteral("performance"));
        QCOMPARE(entry(user(QStringLiteral("kdeglobals")), QStringLiteral("ChoutesOS"), QStringLiteral("VisualEffectsMode")),
                 QStringLiteral("performance"));

        p.setMode(QStringLiteral("appearance"));
        for (const QString &id : PerformanceSettings::effectIds)
            QVERIFY2(p.effect(id), qPrintable(id));
        QCOMPARE(p.mode(), QStringLiteral("appearance"));
        // every key of the window manager went back to the system's
        QCOMPARE(entry(user(QStringLiteral("kwinrc")), QStringLiteral("Plugins"), QStringLiteral("blurEnabled")), QStringLiteral("<unset>"));

        // custom keeps what is there
        p.setMode(QStringLiteral("custom"));
        QCOMPARE(p.mode(), QStringLiteral("custom"));
        QVERIFY(p.transparency());

        // a PC that is slow at drawing: ChoutesOS's choice is speed
        p.setLowEnd(true);
        p.setMode(QStringLiteral("auto"));
        QVERIFY(!p.transparency());
        QVERIFY(!p.animations());
        QCOMPARE(p.mode(), QStringLiteral("auto"));
        p.setLowEnd(false);
        p.setMode(QStringLiteral("auto"));
        QVERIFY(p.transparency());
        QCOMPARE(p.mode(), QStringLiteral("auto"));

        // an unknown choice changes nothing
        p.setMode(QStringLiteral("turbo"));
        QCOMPARE(p.mode(), QStringLiteral("auto"));
    }

    // Colours and Visual effects flip the same switch the same way
    void transparencyShared()
    {
        PerformanceSettings p;
        p.setMode(QStringLiteral("appearance"));
        VisualEffectsSettings v;
        v.setTransparency(false);
        p.reload();
        QVERIFY(!p.transparency());
        QCOMPARE(p.mode(), QStringLiteral("custom"));
        QCOMPARE(entry(user(QStringLiteral("kwinrc")), QStringLiteral("Plugins"), QStringLiteral("blurEnabled")), QStringLiteral("false"));
        p.setEffect(QStringLiteral("transparency"), true);
        v.reload();
        QVERIFY(v.transparency());
        QCOMPARE(entry(user(QStringLiteral("kwinrc")), QStringLiteral("Plugins"), QStringLiteral("contrastEnabled")), QStringLiteral("<unset>"));
    }

    // the Settings window itself goes opaque with the switch
    void settingsWindow()
    {
        QWindow window;
        WindowEffects effects;
        auto *fake = new FakeBlur;
        effects.setBackend(fake);
        effects.setWindow(&window);
        effects.componentComplete();
        QVERIFY(effects.translucent());
        QVERIFY(fake->lastEnable);

        PerformanceSettings::writeTransparency(false);
        effects.refresh();
        QVERIFY(!effects.transparencyEffects());
        QVERIFY(!effects.translucent());
        QVERIFY(!fake->lastEnable);

        PerformanceSettings::writeTransparency(true);
        effects.refresh();
        QVERIFY(effects.translucent());
        QVERIFY(fake->lastEnable);
    }

    // a list set up with currentIndex: indexOfValue(...) shows the value,
    // whatever order QML sets the properties in
    void comboCardShowsValue()
    {
        QQmlEngine engine;
        engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
        QQmlComponent component(&engine);
        component.setData("import QtQuick\nimport org.choutes.settings\n"
                          "ComboCard { property string mode: \"light\"\n"
                          "  currentIndex: Math.max(0, indexOfValue(mode))\n"
                          "  textRole: \"text\"; valueRole: \"value\"\n"
                          "  model: [{ text: \"Dark\", value: \"dark\" }, { text: \"Light\", value: \"light\" }] }",
                          QUrl());
        std::unique_ptr<QObject> card(component.create());
        QVERIFY2(card, qPrintable(component.errorString()));
        QCOMPARE(card->property("currentIndex").toInt(), 1);
        card->setProperty("mode", QStringLiteral("dark"));
        QCOMPARE(card->property("currentIndex").toInt(), 0);
    }

    void page()
    {
        QFile fragment(QStringLiteral(SOURCE_DIR "/data/search/system-misc.json"));
        QVERIFY(fragment.open(QIODevice::ReadOnly));
        QStringList indexed;
        const QJsonArray entries = QJsonDocument::fromJson(fragment.readAll()).object().value(QStringLiteral("entries")).toArray();
        const QString page = QStringLiteral("system/performance");
        for (const QJsonValue &v : entries) {
            const QString id = v.toObject().value(QStringLiteral("id")).toString();
            if (id.startsWith(page + QLatin1Char('#'))) {
                QVERIFY2(!v.toObject().value(QStringLiteral("label_fr")).toString().isEmpty(), qPrintable(id));
                indexed << id.section(QLatin1Char('#'), 1);
            }
        }
        QCOMPARE(indexed.size(), PerformanceSettings::effectIds.size() + 2);
        // the list shows the choice in the files, not its first line
        PerformanceSettings().setMode(QStringLiteral("performance"));

        qmlWarnings.clear();
        const auto previous = qInstallMessageHandler(collect);
        {
            QQmlEngine engine;
            engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
            QQuickView view(&engine, nullptr);
            view.setResizeMode(QQuickView::SizeRootObjectToView);
            view.resize(1120, 760);
            view.setSource(QUrl(QStringLiteral("qrc:/qt/qml/org/choutes/settings/pages/system/PerformancePage.qml")));
            QCOMPARE(view.status(), QQuickView::Ready);
            view.show();
            QVERIFY(QTest::qWaitForWindowExposed(&view));
            QTest::qWait(300);

            auto *combo = view.rootObject()->findChild<QObject *>(QStringLiteral("visualEffectsMode"));
            QVERIFY(combo);
            QCOMPARE(combo->property("currentIndex").toInt(), 2);

            QVariant ids;
            QVERIFY(QMetaObject::invokeMethod(view.rootObject(), "searchIds", Q_RETURN_ARG(QVariant, ids)));
            const QStringList drawn = ids.toStringList();
            for (const QString &id : std::as_const(indexed))
                QVERIFY2(drawn.contains(id), qPrintable(id + QStringLiteral(" is not on the page")));
            for (const QString &id : drawn)
                QVERIFY2(indexed.contains(id), qPrintable(id + QStringLiteral(" is not in data/search")));
        }
        qInstallMessageHandler(previous);
        QVERIFY2(qmlWarnings.isEmpty(), qPrintable(qmlWarnings.join(QLatin1Char('\n'))));
    }
};

QTEST_MAIN(TestPerformance)
#include "test_performance.moc"
