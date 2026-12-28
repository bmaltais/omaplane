"""A GTK 4 window with a menu button: the second kind of app, and the way to try popups. It prints where its
button is (x y w h in the window) when the menu opens, and which item was chosen. A test tool."""
import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gio, Gtk


def chosen(action, _):
    print("chose", action.get_name(), flush=True)


def activate(app):
    menu = Gio.Menu()
    for name, label in (("open", "Open"), ("save", "Save as"), ("quit", "Quit")):
        action = Gio.SimpleAction.new(name, None)
        action.connect("activate", chosen)
        app.add_action(action)
        menu.append(label, "app." + name)
    button = Gtk.MenuButton(label="Menu", menu_model=menu, halign=Gtk.Align.START, valign=Gtk.Align.START)
    window = Gtk.ApplicationWindow(application=app, title="menu", default_width=320, default_height=200)
    window.set_child(button)

    def toggled(*_):
        if button.get_active():
            _, box = button.compute_bounds(window)
            print(f"button {box.get_x():.0f} {box.get_y():.0f} {box.get_width():.0f} {box.get_height():.0f}", flush=True)

    button.connect("notify::active", toggled)
    window.present()


app = Gtk.Application(flags=Gio.ApplicationFlags.NON_UNIQUE)
app.connect("activate", activate)
app.run()
