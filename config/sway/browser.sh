#!/bin/sh
# browser.sh         : open the browser
# browser.sh preload : at login, read the browser's program files into memory, so every
#                      browser window opens faster. Linux frees that memory again if a
#                      program needs it. Runs at the lowest priority, so login is not slower
browser='@browser@'
if [ "$1" = preload ]; then
    path=$(command -v "${browser%% *}") || exit 0
    dir=$(dirname "$(readlink -f "$path")")
    # Only programs with a folder of their own in /opt, like Brave: never a shared one like /usr/lib
    case $dir in /opt/?*) ;; *) exit 0 ;; esac
    exec nice -n 19 ionice -c 3 find "$dir" -type f -exec cat {} + >/dev/null 2>&1
fi
exec $browser
