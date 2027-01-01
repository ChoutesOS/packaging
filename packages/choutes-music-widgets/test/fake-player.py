#!/usr/bin/env python3
# A small MPRIS player for the desktop test of the music widgets: it reports a track as playing,
# with a position that moves on, and plays nothing itself.
#   fake-player.py NAME IDENTITY TITLE ARTIST ALBUM
import sys
import time

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

ROOT = "org.mpris.MediaPlayer2"
PLAYER = "org.mpris.MediaPlayer2.Player"
PROPS = "org.freedesktop.DBus.Properties"

name, identity, title, artist, album = sys.argv[1:6]
start = time.monotonic()


class Player(dbus.service.Object):
    def props(self, iface):
        if iface == ROOT:
            return {"Identity": identity, "DesktopEntry": "", "CanQuit": False, "CanRaise": False,
                    "HasTrackList": False, "SupportedUriSchemes": dbus.Array([], "s"),
                    "SupportedMimeTypes": dbus.Array([], "s")}
        meta = {"mpris:trackid": dbus.ObjectPath("/org/choutes/track/1"), "xesam:title": title,
                "xesam:artist": dbus.Array([artist], "s"), "mpris:length": dbus.Int64(180 * 10**6)}
        if album:
            meta["xesam:album"] = album
        return {"PlaybackStatus": "Playing", "LoopStatus": "None", "Rate": 1.0, "Shuffle": False,
                "Metadata": dbus.Dictionary(meta, "sv"), "Volume": 1.0,
                "Position": dbus.Int64(int((time.monotonic() - start) * 10**6) % (180 * 10**6)),
                "MinimumRate": 1.0, "MaximumRate": 1.0, "CanGoNext": True, "CanGoPrevious": True,
                "CanPlay": True, "CanPause": True, "CanSeek": False, "CanControl": True}

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, prop):
        return self.props(iface)[prop]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return self.props(iface)

    @dbus.service.method(PROPS, in_signature="ssv")
    def Set(self, iface, prop, value):
        pass

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, iface, changed, invalidated):
        pass

    @dbus.service.signal(PLAYER, signature="x")
    def Seeked(self, position):
        pass

    @dbus.service.method(ROOT)
    def Raise(self):
        pass

    @dbus.service.method(ROOT)
    def Quit(self):
        pass

    @dbus.service.method(PLAYER)
    def Play(self):
        pass

    @dbus.service.method(PLAYER)
    def Pause(self):
        pass

    @dbus.service.method(PLAYER)
    def PlayPause(self):
        pass

    @dbus.service.method(PLAYER)
    def Stop(self):
        pass

    @dbus.service.method(PLAYER)
    def Next(self):
        pass

    @dbus.service.method(PLAYER)
    def Previous(self):
        pass


DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
keep = dbus.service.BusName("org.mpris.MediaPlayer2." + name, bus)
Player(bus, "/org/mpris/MediaPlayer2")
GLib.MainLoop().run()
