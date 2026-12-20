#!/usr/bin/env python3
# Split the focused window along its longest edge, so new windows go
# right, then below, then right... Super+B / Super+V still override it once.
import json, subprocess

def sway(*args):
    return subprocess.run(["swaymsg", "-r", *args], capture_output=True, text=True).stdout

def focused(node, parent=None):
    if node["focused"]:
        return node, parent
    for child in node["nodes"]:          # tiled windows only, floating ones are skipped
        found = focused(child, node)
        if found:
            return found

def update():
    found = focused(json.loads(sway("-t", "get_tree")))
    if not found or found[0]["type"] != "con" or found[0]["nodes"]:
        return
    win, parent = found
    if win["fullscreen_mode"] or parent["layout"] not in ("splith", "splitv"):
        return                           # leave tabbed and stacked layouts alone
    # include the title bar, which Sway reports separately
    height = win["rect"]["height"] + win["deco_rect"]["height"]
    want = "splitv" if height > win["rect"]["width"] else "splith"
    if want != parent["layout"]:
        sway(f"[con_id={win['id']}] {want}")

events = subprocess.Popen(["swaymsg", "-r", "-m", "-t", "subscribe", '["window"]'],
                          stdout=subprocess.PIPE, text=True)
update()
for line in events.stdout:
    try:
        if json.loads(line).get("change") in ("focus", "close", "move", "floating", "fullscreen_mode"):
            update()
    except (ValueError, KeyError):
        pass
