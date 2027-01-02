// SPDX-License-Identifier: GPL-3.0-or-later
// System > Performance options: the visual effects that cost the most on
// a slow PC, one by one, and the four choices Windows offers (let ChoutesOS
// choose, best appearance, best performance, custom).
//
//   animations     kdeglobals [KDE] AnimationDurationFactor (0 = off);
//                  everything that moves follows it, window manager too
//   window-open    kwinrc [Plugins] choutes_windowsEnabled (ChoutesOS's own effect;
//                  the stock scale one is shipped off)
//   minimize       kwinrc [Plugins] choutes_minimizeEnabled, choutes_maximizeEnabled,
//                  magiclampEnabled (the stock squash one is shipped off)
//   menus          kwinrc [Plugins] choutes_popupsEnabled (the stock sliding
//                  and fading ones are shipped off)
//   desktops       kwinrc [Plugins] slideEnabled
//   transparency   kdeglobals [ChoutesOS] TransparencyEffects, kwinrc [Plugins]
//                  blurEnabled, contrastEnabled (the same as Colours)
//   shadows        choutesrc [Common] ShadowSize=ShadowNone (window borders
//                  and the menus of the ChoutesOS style)
//
//   wobbly windows kwinrc [Plugins] wobblywindowsEnabled; the one effect that
//                  is off until the user turns it on (not part of "best
//                  appearance"), and off again with animations or in
//                  "best performance". KDE Plasma only.
//
// "On" puts the system's own value back (the user's key is removed), so a
// later ChoutesOS update can still tune it. The choice made is kept in
// kdeglobals [ChoutesOS] VisualEffectsMode; what is shown is worked out from
// the files, so a switch flipped on another page reads as Custom.
//
// A slow PC (isLowEnd) gets the effects turned off by itself at sign-in, as
// long as the user has not chosen: any switch or choice of the user wins.
#pragma once

#include <KSharedConfig>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QtQml/qqmlregistration.h>

class PerformanceSettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // "auto", "appearance", "performance" or "custom"
    Q_PROPERTY(QString mode READ mode NOTIFY changed)
    // this PC has little memory, an older processor or graphics too basic for
    // the effects: "auto" turns them off
    Q_PROPERTY(bool lowEnd READ lowEnd NOTIFY changed)
    Q_PROPERTY(bool animations READ animations NOTIFY changed)
    Q_PROPERTY(bool windowOpen READ windowOpen NOTIFY changed)
    Q_PROPERTY(bool minimize READ minimize NOTIFY changed)
    Q_PROPERTY(bool menus READ menus NOTIFY changed)
    Q_PROPERTY(bool desktops READ desktops NOTIFY changed)
    Q_PROPERTY(bool transparency READ transparency NOTIFY changed)
    Q_PROPERTY(bool shadows READ shadows NOTIFY changed)
    // wobbly windows: off by default, KDE Plasma only
    Q_PROPERTY(bool wobblyWindows READ wobblyWindows NOTIFY changed)
    Q_PROPERTY(bool wobblyAvailable READ wobblyAvailable CONSTANT)
    // KWin can draw the effect: without a graphics card it can use (the
    // software renderer) it says no, and the switch is gchoutesd out
    Q_PROPERTY(bool wobblySupported READ wobblySupported NOTIFY changed)

public:
    explicit PerformanceSettings(QObject *parent = nullptr);

    // the effects, in the order the page lists them
    static const QStringList effectIds;
    // below this much memory ChoutesOS picks speed; a "4 GB" PC reports a
    // little less than 4 GiB, so it counts
    static constexpr qint64 lowMemoryKiB = 4000 * 1024;
    // this many processor threads or fewer: a 2-core PC without more threads
    static constexpr int lowThreads = 2;

    QString mode() const;
    bool lowEnd() const { return m_lowEnd; }
    bool animations() const { return effect(QStringLiteral("animations")); }
    bool windowOpen() const { return effect(QStringLiteral("window-open")); }
    bool minimize() const { return effect(QStringLiteral("minimize")); }
    bool menus() const { return effect(QStringLiteral("menus")); }
    bool desktops() const { return effect(QStringLiteral("desktops")); }
    bool transparency() const { return effect(QStringLiteral("transparency")); }
    bool shadows() const { return effect(QStringLiteral("shadows")); }

    bool wobblyWindows() const;
    bool wobblyAvailable() const { return m_wobblyAvailable; }
    bool wobblySupported() const { return m_wobblySupported; }
    // KWin's answer (tests; the window asks KWin)
    void setWobblySupported(bool supported);
    // on or off; the choice becomes Custom. Does nothing off Plasma.
    Q_INVOKABLE void setWobblyWindows(bool on);
    // KWin's effect exists only in the Plasma session
    static bool isPlasmaSession(const QString &currentDesktop);

    Q_INVOKABLE bool effect(const QString &id) const;
    // one effect on or off; the choice becomes Custom
    Q_INVOKABLE void setEffect(const QString &id, bool on);
    // "auto", "appearance" or "performance" set every effect; "custom"
    // only remembers the choice
    Q_INVOKABLE void setMode(const QString &mode);
    Q_INVOKABLE void reload();
    // at sign-in: a slow PC gets the effects turned off, unless the user has
    // chosen already. compositorKnown: the window manager told what draws the
    // desktop; without its answer nothing is ever turned back on.
    void applyAutomatic(bool compositorKnown);

    // --- the parts the tests drive ---
    // the choice to show, from the one kept and how many effects are on
    static QString effectiveMode(const QString &stored, int on, int total, bool lowEnd);
    // KWin's support information, MemTotal from /proc/meminfo and the number of
    // processor threads (0: not known)
    static bool isLowEnd(const QString &supportInfo, qint64 memoryKiB, int threads);
    // the user flipped a switch: ChoutesOS no longer chooses for them
    static void recordOwnChoice();
    // Transparency effects, written the same way from every page
    static void writeTransparency(bool on);
    // set the low-end answer (tests; the window asks KWin)
    void setLowEnd(bool lowEnd);

Q_SIGNALS:
    void changed();
    // the window manager answered (or did not): lowEnd() is final
    void measured(bool compositorKnown);

private:
    void write(const QString &id, bool on);
    void tell();
    void askCompositor();
    void askWobblySupport();
    static qint64 memoryKiB();

    KSharedConfigPtr m_globals;
    KSharedConfigPtr m_kwin;
    KSharedConfigPtr m_choutes;
    bool m_lowEnd = false;
    bool m_wobblyAvailable = true;
    bool m_wobblySupported = true;
};
