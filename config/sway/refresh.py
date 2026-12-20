#!/usr/bin/env python3
# Laptop screen refresh rate follows the power profile: in power-saver the lowest rate
# the screen offers (60 Hz or more), otherwise the highest. Other screens are left alone.
import json, subprocess
from gi.repository import Gio, GLib

INTERNAL = ("eDP", "LVDS", "DSI")          # connector names of built-in screens

def apply(*_):
    value = proxy.get_cached_property("ActiveProfile")
    if value is None:                       # service not running: leave the screen alone
        return
    outs = json.loads(subprocess.run(["swaymsg", "-r", "-t", "get_outputs"], capture_output=True, text=True).stdout or "[]")
    for o in outs:
        now = o.get("current_mode")
        if not o["name"].startswith(INTERNAL) or not now:
            continue
        # rates (in mHz) at the current resolution; 59.9 Hz counts as 60
        rates = [m["refresh"] for m in o["modes"]
                 if (m["width"], m["height"]) == (now["width"], now["height"]) and m["refresh"] >= 59000]
        if not rates:
            continue
        rate = min(rates) if value.unpack() == "power-saver" else max(rates)
        if abs(now["refresh"] - rate) > 1000:
            subprocess.run(["swaymsg", "-q", "output", o["name"], "mode",
                            f"{now['width']}x{now['height']}@{rate / 1000:.3f}Hz"])

proxy = Gio.DBusProxy.new_for_bus_sync(Gio.BusType.SYSTEM, 0, None, "net.hadess.PowerProfiles",
    "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles", None)
proxy.connect("g-properties-changed", apply)

# A config reload resets the screen mode, so apply again; quit when Sway does.
loop = GLib.MainLoop()
events = subprocess.Popen(["swaymsg", "-r", "-m", "-t", "subscribe", '["workspace"]'], stdout=subprocess.PIPE, text=True)
def on_event(*_):
    line = events.stdout.readline()
    if not line:
        loop.quit()
        return False
    if '"reload"' in line:
        GLib.timeout_add(500, lambda: apply() or False)
    return True
GLib.io_add_watch(events.stdout, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, on_event)
apply()
loop.run()
