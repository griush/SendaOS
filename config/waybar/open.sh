#!/bin/sh
# open.sh audio|bluetooth|wifi : open the settings for it
case $1 in
    audio)     exec pavucontrol ;;
    bluetooth) exec foot bluetui ;;
    wifi)      exec foot impala ;;
    *)         echo "usage: $0 audio|bluetooth|wifi" >&2; exit 2 ;;
esac
