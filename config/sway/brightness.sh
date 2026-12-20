#!/bin/sh
# brightness.sh up|down : change screen brightness by 5% through logind (no root needed)
# First backlight found (intel_backlight, amdgpu_bl1...). None on desktop PCs: do nothing
for dir in /sys/class/backlight/*; do break; done
[ -e "$dir/brightness" ] || exit 0
dev=${dir##*/}
cur=$(cat /sys/class/backlight/$dev/brightness)
max=$(cat /sys/class/backlight/$dev/max_brightness)
step=$((max / 20))
case $1 in
    up)   new=$((cur + step)) ;;
    down) new=$((cur - step)) ;;
    *)    echo "usage: $0 up|down" >&2; exit 2 ;;
esac
[ "$new" -gt "$max" ] && new=$max
[ "$step" -lt 1 ] && step=1
[ "$new" -lt "$step" ] && new=$step   # never fully dark
exec busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
    org.freedesktop.login1.Session SetBrightness ssu backlight $dev "$new"
