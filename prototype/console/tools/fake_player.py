"""Made-up MPRIS players for tools/player.sh, on the bus of DBUS_SESSION_BUS_ADDRESS, which must be the
check's own (given as the argument). Orders on stdin, a line each:
  new NAME KEY=VALUE...   set NAME KEY=VALUE...   quit NAME
Every call made of a player is printed as "NAME METHOD"."""

import os
import sys

import dbus
import dbus.bus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

address = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
if address != sys.argv[1]:
    sys.exit("fake player: not the check's own bus")
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)

PLAYER = "org.mpris.MediaPlayer2.Player"
PROPS = "org.freedesktop.DBus.Properties"


class Player(dbus.service.Object):
    def __init__(self, name, values):
        self.name = name
        self.bus = dbus.bus.BusConnection(address)
        # a track's data beside the values: passed over by the console, and never to be said
        self.values = {
            "PlaybackStatus": "Stopped",
            "CanControl": True,
            "CanPlay": True,
            "CanPause": True,
            "CanGoNext": False,
            "CanGoPrevious": False,
            "Position": dbus.Int64(5),
            "Volume": 0.5,
            "Metadata": dbus.Dictionary(
                {"xesam:title": "SECRET-TITLE", "xesam:artist": dbus.Array(["SECRET-ARTIST"], signature="s")},
                signature="sv",
            ),
        }
        self.values.update(values)
        super().__init__(self.bus, "/org/mpris/MediaPlayer2")
        self.held = dbus.service.BusName("org.mpris.MediaPlayer2." + name, self.bus)

    def set(self, values):
        self.values.update(values)
        self.PropertiesChanged(PLAYER, dbus.Dictionary(values, signature="sv"), dbus.Array([], signature="s"))

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        return dbus.Dictionary(self.values, signature="sv")

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, interface, changed, invalidated):
        pass

    def called(self, method):
        print(self.name, method, flush=True)

    @dbus.service.method(PLAYER)
    def PlayPause(self):
        self.called("PlayPause")
        self.set({"PlaybackStatus": "Paused" if self.values["PlaybackStatus"] == "Playing" else "Playing"})

    @dbus.service.method(PLAYER)
    def Next(self):
        self.called("Next")

    @dbus.service.method(PLAYER)
    def Previous(self):
        self.called("Previous")


players = {}


def order(source, condition):
    words = source.readline().split()
    if not words:
        return False
    what, name = words[0], words[1]
    values = {}
    for word in words[2:]:
        key, value = word.split("=")
        values[key] = {"true": True, "false": False}.get(value, value)
    if what == "new":
        players[name] = Player(name, values)
    elif what == "set":
        players[name].set(values)
    else:
        gone = players.pop(name)
        gone.bus.close()
    return True


GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, order)
GLib.MainLoop().run()
