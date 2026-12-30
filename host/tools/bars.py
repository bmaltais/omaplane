#!/usr/bin/env python3
"""bars.py TOOLKIT KIND: one window of one flat colour, for tools/bars.sh. TOOLKIT 3 or 4 (GTK) or adw
(libadwaita); KIND bare (the toolkit's own title bar, if it draws one) or header (a header bar the app brings)."""
import sys

import gi

toolkit, kind = sys.argv[1], sys.argv[2]
gi.require_version("Gtk", "3.0" if toolkit == "3" else "4.0")
from gi.repository import GLib, Gtk  # noqa: E402

# the content is this green, a header bar is not
CSS = b".body { background: #00c060; }"
style = Gtk.CssProvider()
body = Gtk.Box(hexpand=True, vexpand=True)

if toolkit == "3":
    from gi.repository import Gdk

    style.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    window = Gtk.Window(title="bars", default_width=300, default_height=200)
    if kind == "header":
        window.set_titlebar(Gtk.HeaderBar(title="bars", show_close_button=True))
    body.get_style_context().add_class("body")
    window.add(body)
    window.show_all()
else:
    if toolkit == "adw":
        gi.require_version("Adw", "1")
        from gi.repository import Adw

        Adw.init()
        window = Adw.Window(title="bars", default_width=300, default_height=200)
        column = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        column.append(Adw.HeaderBar())
        column.append(body)
        window.set_content(column)
    else:
        window = Gtk.Window(title="bars", default_width=300, default_height=200)
        if kind == "header":
            window.set_titlebar(Gtk.HeaderBar())
        window.set_child(body)
    from gi.repository import Gdk

    style.load_from_data(CSS.decode(), -1)
    Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), style, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    body.add_css_class("body")
    window.present()

loop = GLib.MainLoop()
# never left behind, whatever becomes of the check
GLib.timeout_add_seconds(20, loop.quit)
loop.run()
