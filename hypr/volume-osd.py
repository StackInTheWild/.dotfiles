#!/usr/bin/python3 -I
"""Slider shown at the bottom of the screen for a moment when the volume or brightness changes.

Started by hyprland.lua as the user service "volume-osd". It follows the real volume, so it
appears for the keyboard keys, the bar and the mixer. SIGUSR1 shows it even without a change
(a volume key pressed at 0 or 100%). Display only: clicks go through it.

Brightness is shown only on SIGUSR2, sent by the brightness keys and the bar. It is not
followed, because hypridle dims the screen by itself and that should not open the slider.
"""
import pathlib
import re
import signal
import subprocess
import sys

for sig in (signal.SIGUSR1, signal.SIGUSR2):
    signal.signal(sig, signal.SIG_IGN)  # a key pressed while we start must not kill us

import cairo  # noqa: E402
import gi  # noqa: E402

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, Gio, GLib, Gtk, GtkLayerShell  # noqa: E402

SHOW_MS = 1500
HEADPHONES, MUTED, LEVELS = "\U000f02cb", "\U000f075f", ("\U000f057f", "\U000f0580", "\U000f057e")
BRIGHTNESS = ("\U000f00de", "\U000f00df", "\U000f00e0")

CSS = b"""
window { background: none; }
#card { background: rgba(30, 30, 46, 0.92); border: 1px solid #45475a; border-radius: 14px; padding: 12px 18px; }
label { color: #cdd6f4; font-family: Cantarell, "JetBrainsMono Nerd Font"; font-size: 14px; font-feature-settings: "tnum"; }
#icon { font-size: 20px; }
scale { padding: 0; min-height: 16px; }
scale trough { background: #45475a; border: none; border-radius: 3px; min-height: 6px; }
scale highlight { background: #b4befe; border: none; border-radius: 3px; min-height: 6px; }
scale slider { background: #cdd6f4; border: none; box-shadow: none; border-radius: 8px;
               min-width: 16px; min-height: 16px; margin: -5px 0; }
.muted label { color: #7f849c; }
.muted highlight { background: #7f849c; }
.muted slider { background: #7f849c; }
"""


def read_volume():
    """(percent, muted) of the current output, or None while there is none."""
    try:
        out = subprocess.run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True, text=True, timeout=2).stdout
    except subprocess.TimeoutExpired:
        return None
    match = re.match(r"Volume: ([\d.]+)( \[MUTED\])?", out)
    return (round(float(match[1]) * 100), bool(match[2])) if match else None


def read_brightness():
    """Percent of the screen's backlight, or None without one."""
    for device in pathlib.Path("/sys/class/backlight").glob("*"):
        try:
            return round(int((device / "brightness").read_text()) * 100 / int((device / "max_brightness").read_text()))
        except (OSError, ValueError, ZeroDivisionError):
            continue
    return None


def on_bluetooth():
    try:
        out = subprocess.run(["pactl", "get-default-sink"], capture_output=True, text=True, timeout=2).stdout
    except subprocess.TimeoutExpired:
        return False
    return out.startswith("bluez_output")


class Osd(Gtk.Window):
    def __init__(self):
        super().__init__()
        self.set_app_paintable(True)
        self.set_visual(self.get_screen().get_rgba_visual())
        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_namespace(self, "volume-osd")
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.BOTTOM, True)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.BOTTOM, 60)

        self.card = Gtk.Box(name="card", spacing=14)
        self.icon = Gtk.Label(name="icon", width_request=24)
        self.scale = Gtk.Scale(adjustment=Gtk.Adjustment(upper=100), draw_value=False, width_request=220, valign=Gtk.Align.CENTER)
        self.value = Gtk.Label(width_request=42, xalign=1)
        for widget in (self.icon, self.scale, self.value):
            self.card.pack_start(widget, False, False, 0)
        self.add(self.card)
        self.card.show_all()
        self.connect("map-event", lambda *_: self.input_shape_combine_region(cairo.Region()))
        self.timer = 0
        self.state = read_volume()

    def update(self, force=False):
        state = read_volume()
        if state is None or (state == self.state and not force):
            return
        # The first reading after an output (re)appears is not a change someone made
        first, self.state = self.state is None, state
        if first and not force:
            return
        percent, muted = state
        level = HEADPHONES if on_bluetooth() else LEVELS[min(percent * 3 // 100, 2)]
        self.present_level(MUTED if muted else level, percent, muted)

    def show_brightness(self):
        percent = read_brightness()
        if percent is not None:
            self.present_level(BRIGHTNESS[min(percent * 3 // 100, 2)], percent)

    def present_level(self, icon, percent, muted=False):
        self.icon.set_label(icon)
        self.scale.set_value(percent)
        self.value.set_label(f"{percent}%")
        context = self.card.get_style_context()
        (context.add_class if muted else context.remove_class)("muted")
        self.show()
        if self.timer:
            GLib.source_remove(self.timer)
        self.timer = GLib.timeout_add(SHOW_MS, self.expire)

    def expire(self):
        self.timer = 0
        self.hide()
        return GLib.SOURCE_REMOVE


def main():
    provider = Gtk.CssProvider()
    provider.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER)
    osd = Osd()
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, lambda: osd.update(force=True) or True)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR2, lambda: osd.show_brightness() or True)

    events = Gio.Subprocess.new(["pactl", "subscribe"], Gio.SubprocessFlags.STDOUT_PIPE)
    lines = Gio.DataInputStream.new(events.get_stdout_pipe())

    def on_line(stream, result):
        line, _ = stream.read_line_finish_utf8(result)
        if line is None:  # the sound server went away: exit, and systemd starts us again
            Gtk.main_quit()
            return
        if " on sink #" in line or " on server" in line:
            osd.update()
        stream.read_line_async(GLib.PRIORITY_DEFAULT, None, on_line)

    lines.read_line_async(GLib.PRIORITY_DEFAULT, None, on_line)
    Gtk.main()
    return 1


if __name__ == "__main__":
    sys.exit(main())
