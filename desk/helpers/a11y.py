#!/usr/bin/env python3
"""What is inside another program's window, by the accessibility bus (AT-SPI), for `omaplane see window NAME`
(src/agent_link_inside.blood). A process of its own, so that a program that hangs holds up only this; the desk kills
it after a few seconds. It only reads and acts on what it is told to: it turns nothing on.

  a11y.py see PID TITLE W H
  a11y.py press PID TITLE W H PATH KIND NAME [point]
  a11y.py type PID TITLE W H PATH KIND NAME TEXT

PID TITLE W H: the window's client, what it is called and its size. PATH KIND NAME: a part as `see` told it.
Answers on its output: `ok` and a line a part (PATH KIND FLAGS X Y W H NAME VALUE, tabs between, the place within
the window), `done`, `pointer X Y W H` (press it there), or `no` and why. A program's words are a stranger's: they
are cut short, stripped of control characters and counted."""
import signal
import sys

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi  # noqa: E402

PARTS = 200
LOOKED_AT = 1500
DEEP = 30
CHILDREN = 200
WORDS = 80
LONG = 10000

# roles told though they have no words; the rest are told only for what they say
CONTROLS = {
    "button": "button", "push button": "button", "toggle button": "toggle", "check box": "check",
    "radio button": "radio", "link": "link", "menu item": "menuitem", "check menu item": "menuitem",
    "radio menu item": "menuitem", "menu": "menu", "combo box": "choice", "page tab": "tab", "slider": "slider",
    "spin button": "field", "entry": "field", "password text": "password", "switch": "toggle",
    "list item": "item", "tree item": "item", "table cell": "cell",
}
SAYS = {"label", "static", "heading", "text", "paragraph", "status bar", "alert", "document web", "notification"}
# what a press does, in the order wanted
ACTIONS = ("click", "press", "toggle", "check", "uncheck", "switch", "jump", "dodefault", "select", "open")


def clean(text):
    text = "".join(c if c.isprintable() else " " for c in (text or "")[:4 * WORDS] if c != "\ufffc")
    return " ".join(text.split())[:WORDS]


def kind_of(node, states):
    role = node.get_role_name()
    if role == "password text":
        return "password"
    if states.contains(Atspi.StateType.EDITABLE) and role in ("text", "entry", "spin button", "paragraph", "section"):
        return "field"
    if role in CONTROLS:
        return CONTROLS[role]
    return "words" if role in SAYS else ""


def text_of(node):
    if node.get_text_iface() is None:
        return ""
    return clean(Atspi.Text.get_text(node, 0, min(Atspi.Text.get_character_count(node), WORDS)))


def told(node, states):
    """The kind, name and value of a node, or None where it tells nothing."""
    kind = kind_of(node, states)
    if not kind:
        return None
    name = clean(node.get_name())
    value = ""
    if kind == "field":
        value = text_of(node)
    elif kind == "words" and not name:
        name = text_of(node)
    if kind == "words" and (not name or node.get_role_name() == "document web"):
        return None
    return kind, name, value


def box(node):
    if node.get_component_iface() is None:
        return None
    r = Atspi.Component.get_extents(node, Atspi.CoordType.WINDOW)
    return r.x, r.y, r.width, r.height


def children(node):
    for i in range(min(node.get_child_count(), CHILDREN)):
        child = node.get_child_at_index(i)
        if child is not None:
            yield i, child


def say_no(why):
    print("no\t" + why)
    sys.exit(0)


def window(pid, title):
    """The path to and the node of the window's frame."""
    try:
        desktop = Atspi.get_desktop(0)
        apps = [a for _, a in children(desktop) if a.get_process_id() == pid]
    except Exception:
        say_no("the accessibility bus does not answer")
    frames = [(a, i, f) for a in apps for i, f in children(a)]
    if not frames:
        say_no("it tells nothing or does not answer (Chrome: --force-renderer-accessibility)")
    named = [f for f in frames if clean(f[2].get_name()) == clean(title)]
    if len(named) != 1 and len(frames) != 1:
        say_no("which of its windows this is cannot be told: two have this title")
    return (named or frames)[0]


def walk(frame, w, h):
    """Every part that tells something, and where the window begins within what the program draws: a program that
    draws its own shadow counts it in its places."""
    parts = []
    origin = [(0, 0)]
    looked = [0]

    def visit(node, path, over, deep):
        looked[0] += 1
        if looked[0] > LOOKED_AT or len(parts) >= PARTS or deep > DEEP:
            return
        try:
            states = node.get_state_set()
            if deep and not states.contains(Atspi.StateType.SHOWING):
                return
            at = box(node)
            if origin[0] == (0, 0) and at and at[2] == w and at[3] == h:
                origin[0] = (at[0], at[1])
            said = told(node, states) if deep else None
            # a button's label says what the button says
            if said and not (said[0] == "words" and said[1] == over) and at and at[2] > 0 and at[3] > 0:
                flags = []
                if states.contains(Atspi.StateType.CHECKED):
                    flags.append("on")
                if states.contains(Atspi.StateType.FOCUSED):
                    flags.append("focused")
                if not states.contains(Atspi.StateType.SENSITIVE) and said[0] != "words":
                    flags.append("disabled")
                parts.append((path, said, ",".join(flags), at))
                over = said[1]
            for i, child in children(node):
                visit(child, path + [i], over, deep + 1)
        except Exception:
            # a part that went away while it was read
            return

    visit(frame, [], "", 0)
    return parts, origin[0]


def main():
    signal.alarm(5)
    Atspi.set_timeout(800, 1500)
    ask, pid, title, w, h = sys.argv[1], int(sys.argv[2]), sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
    app, index, frame = window(pid, title)
    if ask == "see":
        parts, (ox, oy) = walk(frame, w, h)
        print("ok")
        for path, (kind, name, value), flags, (x, y, bw, bh) in parts:
            fields = [".".join(map(str, path)), kind, flags, str(x - ox), str(y - oy), str(bw), str(bh), name, value]
            print("\t".join(fields))
        return
    path, kind, name = sys.argv[6], sys.argv[7], sys.argv[8]
    node = frame
    try:
        for i in path.split("."):
            node = node.get_child_at_index(int(i))
        states = node.get_state_set()
        said = told(node, states)
    except Exception:
        said = None
    if not said or said[0] != kind or (kind != "words" and said[1] != name):
        say_no("it has changed: see window again")
    if kind == "password":
        say_no("a password field takes nothing from a connection")
    if ask == "type":
        if kind != "field" or node.get_editable_text_iface() is None:
            say_no("it takes no text that way: press it, then type")
        # put in where the caret is, as typing does; the field is set whole, for programs count an insert's length
        # in different ways
        count = Atspi.Text.get_character_count(node)
        if count > LONG:
            say_no("the field holds too much to set: press it, then type")
        have = Atspi.Text.get_text(node, 0, count)
        caret = min(max(Atspi.Text.get_caret_offset(node), 0), count)
        if not Atspi.EditableText.set_text_contents(node, have[:caret] + sys.argv[9] + have[caret:]):
            say_no("the program did not take the text: press it, then type")
        Atspi.Text.set_caret_offset(node, caret + len(sys.argv[9]))
        print("done")
        return
    # a field is pressed with the pointer, which gives it the keys: its own action is its Enter
    if kind != "field" and sys.argv[9:] != ["point"] and node.get_action_iface() is not None:
        have = [Atspi.Action.get_action_name(node, i).lower() for i in range(min(Atspi.Action.get_n_actions(node), 12))]
        for wanted in ACTIONS:
            if wanted in have and Atspi.Action.do_action(node, have.index(wanted)):
                print("done")
                return
    _, (ox, oy) = walk(frame, w, h)
    at = box(node)
    if not at or at[2] <= 0:
        say_no("it has no place to press")
    print("pointer\t%d\t%d\t%d\t%d" % (at[0] - ox, at[1] - oy, at[2], at[3]))


if __name__ == "__main__":
    main()
