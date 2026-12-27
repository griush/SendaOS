#!/bin/bash
# idle.sh          : lock the screen after a while without use, and turn it off 30 s later
# idle.sh MINUTES  : change that time, now and for the next logins. "off" never locks by itself
# idle.sh show     : print the time in use
# The screen always locks before the computer sleeps, also with "off".
file=~/.config/senda/idle                  # not in ~/.local/share/senda: senda apply empties it
lock=~/.local/share/senda/sway/lock.sh

valid() { [[ $1 = off || $1 =~ ^[1-9][0-9]{0,3}$ ]]; }

time=$(cat "$file" 2>/dev/null)
valid "$time" || time=5

case ${1-} in
	'')   ;;
	show) echo "$time"; exit 0 ;;
	*)    valid "$1" || { echo "usage: idle.sh [MINUTES|off|show]" >&2; exit 1; }
	      time=$1
	      mkdir -p "${file%/*}" && echo "$time" >"$file"
	      pkill -x -U "$UID" swayidle ;;
esac

timeouts=()
if [[ $time != off ]]; then
	timeouts=(timeout $((time * 60)) "$lock"
		timeout $((time * 60 + 30)) 'swaymsg "output * power off"' resume 'swaymsg "output * power on"')
fi
exec swayidle -w "${timeouts[@]}" before-sleep "$lock"
