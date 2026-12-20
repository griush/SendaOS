#!/bin/sh
# Shows "off" in Waybar when there is a Wi-Fi card but no connection at all.
# Prints nothing, which hides it, on PCs without Wi-Fi or when a cable is connected.
wifi=
for dir in /sys/class/net/*; do
    [ -e "$dir/device" ] || continue          # real network cards only
    [ "$(cat "$dir/carrier" 2>/dev/null)" = 1 ] && exit 0
    [ -d "$dir/wireless" ] && wifi=1
done
[ -n "$wifi" ] && echo off
exit 0
