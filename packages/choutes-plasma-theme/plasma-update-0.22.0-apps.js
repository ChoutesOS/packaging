// ChoutesOS: runs once for every user, when Plasma starts after the update to
// choutes-plasma-theme 0.22.0, after choutes-0.22.0.js. The apps of the taskbar become the
// ChoutesOS taskbar (org.choutes.taskbar of choutes-shell, with window previews and jump lists)
// in place of Plasma's task list: the taskbar style of the account is made again
// (choutes-taskbar-styles.js), which keeps the pinned apps, the clock settings and the menu
// shortcut. Nothing changes without choutes-shell, or when no ChoutesOS bar has Plasma's task list.

(function () {
    var known = typeof knownWidgetTypes !== "undefined" ? knownWidgetTypes : [];
    var stock = false;
    var bars = panels();
    for (var b = 0; b < bars.length; b++) {
        var types = bars[b].widgets().map(function (w) { return w.type; });
        var ours = types.indexOf("org.choutes.menu") >= 0 || types.indexOf("org.choutes.start") >= 0
            || types.indexOf("org.choutes.quicksettings") >= 0 || types.indexOf("org.choutes.clock") >= 0;
        var middle = bars[b].lengthMode === "fit" && bars[b].alignment === "center";
        if ((ours || middle) && (types.indexOf("org.kde.plasma.icontasks") >= 0
                                 || types.indexOf("org.kde.plasma.taskmanager") >= 0))
            stock = true;
    }
    if (!stock || !choutesStyleShell() || known.indexOf("org.choutes.taskbar") < 0) {
        choutesLock();
        return;
    }
    var style = String(ConfigFile("choutesrc", "Taskbar").readEntry("Style", "islands"));
    if (["islands", "horizon", "bar"].indexOf(style) < 0)
        style = "islands";   // classic, seven, dock, side of earlier releases
    choutesStyle(style);
})();
