#!/bin/sh
# Show the keybind cheat sheet, or close it if it is already open
swaymsg -q '[app_id="^cheatsheet$"] kill' 2>/dev/null && exit 0
exec foot -a cheatsheet -T "Keybinds" -W 58x33 bash -c \
    'printf "\033[?25l"; cat ~/.local/share/senda/sway/cheatsheet.txt; read -rsn1'
