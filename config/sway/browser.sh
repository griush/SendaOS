#!/bin/sh
# browser.sh preload : start the browser at login and hide its window
# browser.sh         : show/hide that window, or start the browser if it was closed
browser='@browser@'
name=${browser%% *} name=${name##*/} name=${name%%-*}     # brave-origin -> brave, part of its window id
win='[con_mark="^browser$"]'
if [ "$1" = preload ]; then
    command -v "${browser%% *}" >/dev/null || exit 1
    $browser >/dev/null 2>&1 &
    for _ in $(seq 300); do
        swaymsg -q "[app_id=\"(?i)$name\"] mark browser, move scratchpad" 2>/dev/null && exit 0
        sleep 0.1
    done
    exit 1
fi
# State of the marked window: focused, hidden, visible elsewhere, or missing
state=$(swaymsg -rt get_tree | python3 -c '
import json, sys
def find(n, ws=None):
    if n["type"] == "workspace": ws = n["name"]
    if "browser" in n.get("marks", []):
        return "focused" if n["focused"] else "hidden" if ws == "__i3_scratch" else "elsewhere"
    for c in n["nodes"] + n["floating_nodes"]:
        r = find(c, ws)
        if r: return r
print(find(json.load(sys.stdin)) or "missing")')
case $state in
    focused)   swaymsg -q "$win move scratchpad" ;;
    hidden)    swaymsg -q "$win scratchpad show, floating disable" ;;
    elsewhere) swaymsg -q "$win focus" ;;
    *)         exec $browser ;;
esac
