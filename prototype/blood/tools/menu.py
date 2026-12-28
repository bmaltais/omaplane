#!/usr/bin/env python3
"""menu.py LOG: a GTK 4 app whose menu opens upwards over its own title bar at the key m, for tools/icons.sh.
The menu is one flat yellow, so that a check can tell it from what it lies over."""
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

log = open(sys.argv[1], "a", buffering=1)
window = Gtk.Window(title="Menu", decorated=False, default_width=360, default_height=240)
style = Gtk.CssProvider()
style.load_from_string("popover > contents { background: #ffd000; border: none; box-shadow: none; padding: 0; }")
Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
fixed = Gtk.Fixed()
anchor = Gtk.Box(width_request=40, height_request=4)
fixed.put(anchor, 0, 0)
window.set_child(fixed)
menu = Gtk.Popover(has_arrow=False, autohide=False, position=Gtk.PositionType.TOP)
menu.set_child(Gtk.Box(width_request=90, height_request=50))
menu.set_parent(anchor)


def pressed(_controller, key, _code, _state):
    if key == Gdk.KEY_m:
        menu.popup()
        log.write("menu\n")
    return True


keys = Gtk.EventControllerKey()
keys.connect("key-pressed", pressed)
window.add_controller(keys)
window.present()
log.write("window\n")
GLib.MainLoop().run()
