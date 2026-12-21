#!/bin/sh
# App launcher. Pressing the key again closes it. Its look: ~/.config/rofi/config.rasi
pkill -x rofi && exit 0
exec rofi -show drun
