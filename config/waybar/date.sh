#!/bin/sh
# Date and time for Waybar. Language: ~/.config/senda/settings
# Day and month names come from the system, the order from ~/.local/share/senda/languages
. ~/.config/senda/settings 2>/dev/null
langs=~/.local/share/senda/languages
lang=${BAR_LANGUAGE:-${LC_ALL:-${LC_TIME:-$LANG}}}
code=${lang%%[.@]*}                            # fr_FR.UTF-8 -> fr_FR
DATE_FORMAT= DATE_FIX=
for file in "$langs/$code" "$langs/${code%%_*}"; do
    [ -f "$file" ] && . "$file" && break
done
LC_ALL=$lang date "+${DATE_FORMAT:-%A %-d %B  %H:%M}" | sed "$DATE_FIX"
