#!/usr/bin/env python3
# Keyboard layout in use, such as "es" or "us intl". Sway says when it changes, so no polling
import json, subprocess

# Sway only gives the long name ("Spanish"): find its short one in the list of layouts
short = {}
try:
    section = ""
    for line in open("/usr/share/X11/xkb/rules/evdev.lst", encoding="utf-8"):
        if line.startswith("!"):
            section = line[1:].strip()
        elif section == "layout" and line.strip():
            code, name = line.strip().split(None, 1)
            short[name] = code
        elif section == "variant" and ": " in line:
            left, name = line.strip().split(": ", 1)
            variant, layout = left.split()
            short.setdefault(name, f"{layout} {variant}")
except OSError:
    pass

shown = None
def show(device):
    global shown
    name = device.get("xkb_active_layout_name")
    if device.get("type") == "keyboard" and name and name != shown:
        shown = name
        print(json.dumps({"text": short.get(name, name), "tooltip": f"Keyboard: {name}"}), flush=True)

# Listen before asking for the current one, so that no change is missed
events = subprocess.Popen(["swaymsg", "-r", "-m", "-t", "subscribe", '["input"]'], stdout=subprocess.PIPE, text=True)
inputs = subprocess.run(["swaymsg", "-r", "-t", "get_inputs"], capture_output=True, text=True).stdout
for device in json.loads(inputs or "[]"):
    show(device)
for line in events.stdout:
    show(json.loads(line).get("input", {}))
