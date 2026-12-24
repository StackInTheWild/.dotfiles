#!/usr/bin/python3 -I
"""Calendar dropdown for Waybar's clock. Running it again closes it.

Scroll, arrow keys or the chevrons change month; click the month name (or press Home)
to come back to today; Escape or a click outside closes.
"""
import calendar
import datetime
import fcntl
import os
import signal
import sys

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, GtkLayerShell  # noqa: E402

FIRST_WEEKDAY = calendar.SUNDAY  # calendar.MONDAY for weeks starting on Monday

CSS = b"""
* { font-family: Cantarell, "JetBrainsMono Nerd Font"; font-size: 14px; font-feature-settings: "tnum";
    color: #cdd6f4; background: none; border: none; box-shadow: none; text-shadow: none; outline: none; }
#card { background: rgba(30, 30, 46, 0.95); border: 1px solid #45475a; border-radius: 10px; padding: 10px; }
button { padding: 5px 10px; border-radius: 7px; min-height: 0; min-width: 0; }
button:hover { background: rgba(69, 71, 90, 0.5); }
#title label { font-weight: 600; }
.weekday { color: #7f849c; font-size: 12px; padding: 6px 0; }
.day { border-radius: 7px; padding: 6px 0; }
.other { color: #585b70; }
.today { color: #b4befe; background: rgba(180, 190, 254, 0.15); font-weight: 600; }
"""


def month_start(date, offset=0):
    index = date.year * 12 + date.month - 1 + offset
    index = min(max(index, 12 * 2), 12 * 9998)  # stay inside the years Python can represent
    return datetime.date(index // 12, index % 12 + 1, 1)


class Calendar(Gtk.Window):
    def __init__(self):
        super().__init__()
        self.set_app_paintable(True)
        self.set_visual(self.get_screen().get_rgba_visual())
        # A transparent layer over the whole screen, so a click anywhere outside closes the card
        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_namespace(self, "calendar")
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_exclusive_zone(self, -1)
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.EXCLUSIVE)
        for edge in ("TOP", "BOTTOM", "LEFT", "RIGHT"):
            GtkLayerShell.set_anchor(self, getattr(GtkLayerShell.Edge, edge), True)

        self.card = Gtk.EventBox(name="card", halign=Gtk.Align.CENTER, valign=Gtk.Align.START, margin_top=38)
        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.card.add(self.box)
        self.add(self.card)

        header = Gtk.Box()
        self.title = Gtk.Button(name="title")
        self.title.connect("clicked", lambda *_: self.go(None))
        for label, step, pack in (("\U000f0141", -1, header.pack_start), ("\U000f0142", 1, header.pack_end)):
            button = Gtk.Button(label=label)
            button.connect("clicked", lambda _, s=step: self.go(s))
            pack(button, False, False, 0)
        header.set_center_widget(self.title)
        self.box.pack_start(header, False, False, 0)
        self.grid = None
        self.scrolled = 0.0

        self.add_events(Gdk.EventMask.SCROLL_MASK | Gdk.EventMask.SMOOTH_SCROLL_MASK | Gdk.EventMask.BUTTON_PRESS_MASK)
        self.connect("button-press-event", lambda *_: Gtk.main_quit())
        self.card.connect("button-press-event", lambda *_: True)
        self.connect("scroll-event", self.on_scroll)
        self.connect("key-press-event", self.on_key)
        self.connect("destroy", Gtk.main_quit)
        self.go(None)

    def go(self, step):
        """Move by `step` months, or back to the current month when it is None."""
        today = datetime.date.today()
        self.month = month_start(today) if step is None else month_start(self.month, step)
        self.title.set_label(self.month.strftime("%B %Y"))
        if self.grid:
            self.grid.destroy()
        self.grid = Gtk.Grid(column_homogeneous=True, row_spacing=2, column_spacing=2)
        cal = calendar.Calendar(FIRST_WEEKDAY)
        for col, weekday in enumerate(cal.iterweekdays()):
            self.cell(calendar.day_abbr[weekday][:2], col, 0, "weekday")
        # Always six rows, so the card keeps its size from month to month
        first = next(iter(cal.itermonthdates(self.month.year, self.month.month)))
        for i in range(42):
            day = first + datetime.timedelta(days=i)
            style = "today" if day == today else "other" if day.month != self.month.month else "current"
            self.cell(str(day.day), i % 7, i // 7 + 1, "day", style)
        self.box.pack_start(self.grid, False, False, 0)
        self.grid.show_all()

    def cell(self, text, col, row, *classes):
        label = Gtk.Label(label=text, width_request=36)
        for name in classes:
            label.get_style_context().add_class(name)
        self.grid.attach(label, col, row, 1, 1)

    def on_scroll(self, _, event):
        ok, _dx, dy = event.get_scroll_deltas()
        if not ok:
            dy = {Gdk.ScrollDirection.UP: -1, Gdk.ScrollDirection.DOWN: 1}.get(event.direction, 0)
        self.scrolled += dy
        if abs(self.scrolled) >= 1:  # one month per notch; touchpads add up small steps
            self.go(1 if self.scrolled > 0 else -1)
            self.scrolled = 0.0
        return True

    def on_key(self, _, event):
        steps = {"Left": -1, "h": -1, "Right": 1, "l": 1, "Up": -12, "k": -12, "Down": 12, "j": 12, "Home": None}
        key = Gdk.keyval_name(event.keyval)
        if key == "Escape":
            Gtk.main_quit()
        elif key in steps:
            self.go(steps[key])
        return True


def main():
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "waybar-calendar.lock")
    lock = os.fdopen(os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600), "r+")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:  # already open: close it
        pid = lock.read().strip()
        if pid.isdigit():
            os.kill(int(pid), signal.SIGTERM)
        return
    lock.truncate(0)
    lock.write(str(os.getpid()))
    lock.flush()

    provider = Gtk.CssProvider()
    provider.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, Gtk.main_quit)
    Calendar().show_all()
    Gtk.main()


if __name__ == "__main__":
    sys.exit(main())
