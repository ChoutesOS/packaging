// SPDX-License-Identifier: GPL-2.0-or-later
// The taskbar styles of ChoutesOS (choutes-plasma-theme 0.22.0), run by choutes-taskbar-style
// after choutes-taskbar.js. The ChoutesOS taskbar of every screen is taken down and made again in
// the chosen style. The favourites of the menu (and their order), the pinned apps, the clock
// settings and the menu shortcut stay. Panels with widgets the user added stay as they are.
//
//   islands  three round glass bars: Start and search, apps, tray and clock (Dynamic)
//   horizon  one glass bar along the whole bottom: Start, search and apps in the middle, tray
//            and clock at the right (Horizon)
//   bar      one glass bar along the whole bottom: Start and search, apps, tray and clock
//            (Mosaic; "classic" and "seven" of earlier releases are this one now)

choutesMenusOff();   // before the bars are made: Plasma reads their menus then
choutesUnlock();     // the bars are made again: the desktop may be locked

var choutesStyleWidgets = ["org.choutes.menu", "org.kde.plasma.kickoff", "org.choutes.search",
    "org.choutes.start", "org.choutes.quicksettings", "org.choutes.clock",
    "org.kde.plasma.icontasks", "org.kde.plasma.taskmanager", "org.kde.plasma.systemtray",
    "org.kde.plasma.digitalclock", "org.kde.plasma.showdesktop", "org.choutes.power",
    "org.kde.plasma.notifications", "org.kde.plasma.panelspacer", "org.kde.plasma.marginsseparator", "org.kde.plasma.appmenu"];
var choutesClockKeys = ["showDate", "dateDisplayFormat", "dateFormat", "customDateFormat", "use24hFormat",
    "showSeconds", "displayTimezoneFormat", "showLocalTimezone", "selectedTimeZones", "lastSelectedTimezone",
    "wheelChangesTimezone", "firstDayOfWeek", "autoFontAndSize", "fontFamily", "boldText", "italicText",
    "fontSize", "fontWeight"];

// Reads one setting of a widget, or "" when it has none.
function choutesStyleRead(widget, group, key) {
    widget.currentConfigGroup = [group];
    var value = widget.readConfig(key, "");
    return value === undefined || value === null ? "" : String(value);
}

// Takes down the ChoutesOS taskbar of every screen and returns what stays: the screens it was
// on, the menu (its settings, favourites and shortcut), the pinned apps and the clock settings.
function choutesStyleTakeDown() {
    var saved = { screens: [], menu: null, kickoffId: "", shortcut: "", launchers: "", clock: null, found: false };
    var bars = panels();
    for (var p = 0; p < bars.length; p++) {
        var bar = bars[p], widgets = bar.widgets(), ours = widgets.length > 0;
        for (var w = 0; w < widgets.length; w++) {
            if (choutesStyleWidgets.indexOf(widgets[w].type) < 0)
                ours = false;
        }
        if (!ours)
            continue;
        for (var v = 0; v < widgets.length; v++) {
            var widget = widgets[v], type = widget.type;
            if ((type === "org.choutes.menu" || type === "org.kde.plasma.kickoff") && saved.menu === null) {
                saved.menu = {};
                for (var k = 0; k < choutesMenuKeys.length; k++)
                    saved.menu[choutesMenuKeys[k]] = choutesStyleRead(widget, "General", choutesMenuKeys[k]);
                saved.kickoffId = type === "org.kde.plasma.kickoff" ? String(widget.id)
                    : (choutesStyleRead(widget, "General", "choutesKickoffId") || String(widget.id));
                saved.shortcut = widget.globalShortcut || "";
            } else if (type === "org.choutes.start" && !saved.shortcut) {
                saved.shortcut = widget.globalShortcut || "";
            } else if ((type === "org.kde.plasma.icontasks" || type === "org.kde.plasma.taskmanager") && !saved.launchers) {
                saved.launchers = choutesStyleRead(widget, "General", "launchers");
            } else if (type === "org.kde.plasma.digitalclock" && saved.clock === null) {
                saved.clock = {};
                for (var c = 0; c < choutesClockKeys.length; c++)
                    saved.clock[choutesClockKeys[c]] = choutesStyleRead(widget, "Appearance", choutesClockKeys[c]);
            }
        }
        if (saved.screens.indexOf(bar.screen) < 0)
            saved.screens.push(bar.screen);
        saved.found = true;
        bar.remove();
    }
    if (saved.screens.length === 0)
        saved.screens.push(0);
    return saved;
}

function choutesStyleMenu(bar, saved, searchField) {
    var menu = bar.addWidget("org.choutes.menu");
    menu.currentConfigGroup = ["General"];
    if (saved.menu !== null) {
        for (var key in saved.menu) {
            if (saved.menu[key] !== "")
                menu.writeConfig(key, saved.menu[key]);
        }
    }
    if (saved.kickoffId)
        menu.writeConfig("choutesKickoffId", saved.kickoffId);
    menu.writeConfig("choutesSearchField", searchField ? "true" : "false");
    var icon = String(saved.menu !== null ? saved.menu.icon : "");
    if (icon === "" || icon === "undefined" || icon.indexOf("start-here") === 0)
        menu.writeConfig("icon", choutesMenuIcon);
    if (saved.shortcut && !choutesStyleShortcutSet) {
        menu.globalShortcut = saved.shortcut;
        choutesStyleShortcutSet = true;
    }
    return menu;
}
var choutesStyleShortcutSet = false;

function choutesStyleApps(bar, saved, fill) {
    var tasks = bar.addWidget("org.kde.plasma.icontasks");
    tasks.currentConfigGroup = ["General"];
    if (saved.launchers)
        tasks.writeConfig("launchers", saved.launchers);
    tasks.writeConfig("fill", fill ? "true" : "false");
    return tasks;
}

// With choutes-shell the ChoutesOS widgets go on the bars straight away, in their order (the tray,
// the quick settings, then the clock with the notifications), as in layout.js: swapped in later,
// the clock landed before the tray.
function choutesStyleShell() {
    var known = typeof knownWidgetTypes !== "undefined" ? knownWidgetTypes : [];
    return known.indexOf("org.choutes.start") >= 0 && known.indexOf("org.choutes.quicksettings") >= 0
        && known.indexOf("org.choutes.clock") >= 0;
}

// The tray, without its own bell: the bell of the taskbar sits after the clock.
function choutesStyleTray(bar) {
    var tray = bar.addWidget("org.kde.plasma.systemtray");
    choutesTrayNoBell(tray);
    if (choutesStyleShell()) {
        bar.addWidget("org.choutes.quicksettings");
        try {
            choutesTrayDrop(tray, choutesTrayShellItems);
        } catch (error) {
            print("ChoutesOS: tray " + error);
        }
    }
}

// The notifications (the bell), when the clock does not have them.
function choutesStyleBell(bar) {
    if (!choutesStyleShell())
        bar.addWidget("org.kde.plasma.notifications");
}

function choutesStyleClock(bar, saved) {
    if (choutesStyleShell())
        return bar.addWidget("org.choutes.clock");
    var clock = bar.addWidget("org.kde.plasma.digitalclock");
    clock.currentConfigGroup = ["Appearance"];
    if (saved.clock !== null) {
        for (var key in saved.clock) {
            if (saved.clock[key] !== "")
                clock.writeConfig(key, saved.clock[key]);
        }
    }
    choutesClockLook(clock);
    return clock;
}

// A bar that runs the whole length of one side of the screen.
function choutesStyleLongBar(location, screen, height, floating) {
    var bar = new Panel;
    if (screen >= 0)
        bar.screen = screen;
    bar.location = location;
    bar.floating = floating;
    bar.lengthMode = "fill";
    bar.alignment = "center";
    bar.height = height > 0 ? height : choutesBarHeight(bar);
    bar.hiding = choutesHiding();
    bar.opacity = choutesOpacity();
    return bar;
}

// The search bar of the taskbar (every style has it: the menu has no search field of its own).
function choutesStyleSearch(bar) {
    choutesSearchShortcut(bar.addWidget("org.choutes.search"));
}

// The three ChoutesOS layouts. None puts Start, search or the apps against the left edge.
//  Dynamic (islands): one floating glass island in the bottom middle, as wide as what is in it:
//    Start, search, the apps, then the tray, quick settings and clock after a gap.
//  Horizon (horizon): a thin status line across the top (Start and search, the clock in the
//    middle, tray and quick settings) and a floating dock of apps in the bottom middle.
//  Mosaic (bar): separate tiles: Start, search and the apps in the bottom middle, and the tray,
//    quick settings and clock in a tile of their own in the top right corner.
function choutesStyleBuild(style, saved, screen) {
    if (style === "horizon") {
        var line = choutesStyleLongBar("top", screen, choutesStyleThin(screen), false);
        choutesStyleMenu(line, saved, false);
        choutesStyleSearch(line);
        line.addWidget("org.kde.plasma.panelspacer");
        choutesStyleClock(line, saved);
        line.addWidget("org.kde.plasma.panelspacer");
        choutesStyleTray(line);
        choutesStyleBell(line);
        var dock = choutesBar("center", "bottom", line.screen);
        choutesStyleApps(dock, saved, false);
    } else if (style === "bar" || style === "classic" || style === "seven") {
        var tiles = choutesBar("center", "bottom", screen);
        choutesStyleMenu(tiles, saved, false);
        choutesStyleSearch(tiles);
        choutesStyleApps(tiles, saved, false);
        var corner = choutesBar("right", "top", tiles.screen, choutesStyleThin(tiles.screen));
        choutesStyleTray(corner);
        choutesStyleClock(corner, saved);
        choutesStyleBell(corner);
    } else {
        var island = choutesBar("center", "bottom", screen);
        choutesStyleMenu(island, saved, false);
        choutesStyleSearch(island);
        choutesStyleApps(island, saved, false);
        island.addWidget("org.kde.plasma.marginsseparator");
        choutesStyleTray(island);
        choutesStyleClock(island, saved);
        choutesStyleBell(island);
    }
}

// The height of a bar at the top: lower than the taskbar, so windows keep their room.
function choutesStyleThin(screen) {
    var screenHeight = 1080;
    try {
        screenHeight = screenGeometry(screen >= 0 ? screen : 0).height;
    } catch (error) {
        print("ChoutesOS: " + error);
    }
    return screenHeight <= 800 ? 32 : screenHeight <= 1440 ? 34 : 38;
}

function choutesStyle(style) {
    choutesStyleShortcutSet = false;
    var saved = choutesStyleTakeDown();
    for (var s = 0; s < saved.screens.length; s++)
        choutesStyleBuild(style, saved, saved.screens[s]);
    choutesShell();
    choutesLock();
    print("ChoutesOS: taskbar style " + style + " on " + saved.screens.length + " screen(s)"
          + (saved.found ? "" : " (no ChoutesOS taskbar was found, a new one was made)"));
}
