#!/bin/bash
# SendaOS menu: Super+X, or the mountain in the bar. One rofi window that stays open:
# each level replaces the list in place. Left arrow or "Back" goes back one level,
# Esc closes it. Pressing Super+X again closes it too.
# SENDA_LEVEL=keyboard system-menu.sh opens it at that level.
# Its look: ~/.config/rofi/config.rasi
dir=~/.local/share/senda/sway
lock=$dir/lock.sh
idle=$dir/idle.sh
keyboard=$dir/keyboard.sh
screens=$dir/screens.sh
timezone=$dir/timezone.sh
launcher='rofi -show drun'

# Started by Super+X or the bar: open rofi with this script as its list
if [[ -z ${ROFI_RETV-} ]]; then
	pkill -x rofi && exit 0             # already open (menu or launcher): close it
	exec rofi -show senda -modi "senda:$0" -no-show-icons -kb-move-char-back Control+b -kb-custom-1 Left
fi

# From here on rofi runs this script: ROFI_RETV says why (0 opened, 1 entry chosen,
# 10 Left arrow), $1 is the chosen entry and ROFI_DATA the level being shown
level=${ROFI_DATA:-${SENDA_LEVEL:-main}}
back='󰁍  Back'
senda=$'\U000f02f5  Senda'
update=$'\U000f06b0  Update'
apply=$'\U000f012c  Apply'
autolock=$'\U000f051b  Auto lock'
layout=$'\U000f030c  Keyboard layout'
monitors=$'\U000f0379  Screens'
zone=$'\U000f01e7  Time zone'
tick=$'  \U000f012c'

# later COMMAND: runs it once rofi has closed. Printing no list closes rofi
later() { setsid -f sh -c "sleep 0.15; exec $1" >/dev/null 2>&1 </dev/null; exit 0; }

# Power modes of power-profiles-daemon, through busctl (powerprofilesctl takes 0.2 s to start)
ppd=(net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles)
mode_label() {
	case $1 in
		performance) echo "󰓅  Performance" ;;
		balanced)    echo "󰗑  Balanced" ;;
		power-saver) echo "󰌪  Saving" ;;
	esac
}

parent() {
	case $1 in
		mode|idle|keyboard|screens|zone) echo quick ;;
		*)                               echo main ;;
	esac
}

# What was chosen: an action (runs and closes) or the next level
if [[ $ROFI_RETV = 10 || ${1-} = "$back" ]]; then
	level=$(parent "$level")
elif [[ $ROFI_RETV = 1 ]]; then
	case $level:$1 in
		main:*Power)            level=power ;;
		main:*Lock)             later "$lock" ;;
		main:*"Quick settings") level=quick ;;
		main:"$senda")			level=senda ;;
		main:*Launcher)         later "$launcher" ;;
		senda:"$update")		later "foot -T 'SendaOS update' sh -c 'senda update; echo; read -p \"Press Enter to close\" x'" ;;
		senda:"$apply")			later "senda apply" ;;
		power:*"Shut down")     later "systemctl poweroff" ;;
		power:*Restart)         later "systemctl reboot" ;;
		power:*"Log out")       later "swaymsg exit" ;;
		power:*Suspend)         later "systemctl suspend" ;;   # Sway locks the screen first
		quick:*"Power mode")    level=mode ;;
		quick:"$autolock")      level=idle ;;
		quick:"$layout")        level=keyboard ;;
		quick:"$monitors")      level=screens ;;
		quick:"$zone")          level=zone ;;
		zone:Automatic*)        later "$timezone on" ;;
		zone:Keep*)             later "$timezone off" ;;
		screens:*)              mode=$("$screens" list | awk -F"|" -v name="${1%"$tick"}" '$2 == name { print $1 }')
		                        [[ $mode ]] && later "$screens set $mode"; exit 0 ;;
		keyboard:*)             "$keyboard" set "${1%"$tick"}" >/dev/null 2>&1; exit 0 ;;
		idle:Disable*)          later "$idle off" ;;
		idle:*" min"*)          later "$idle ${1%% *}" ;;
		mode:*Performance*)     busctl set-property "${ppd[@]}" ActiveProfile s performance; exit 0 ;;
		mode:*Balanced*)        busctl set-property "${ppd[@]}" ActiveProfile s balanced; exit 0 ;;
		mode:*Saving*)          busctl set-property "${ppd[@]}" ActiveProfile s power-saver; exit 0 ;;
	esac
fi

# Show the list of the level
printf '\0data\x1f%s\n\0no-custom\x1ftrue\n' "$level"
case $level in
	main)
		printf '\0prompt\x1fSendaOS\n'
		printf '%s\n' "󰀻  Launcher" "$senda" "󰘮  Quick settings" "󰌾  Lock" "󰐥  Power" ;;
	senda)
		printf '\0prompt\x1fSenda\n'
		printf '%s\n' "$update" "$apply" "$back" ;;
	power)
		printf '\0prompt\x1fPower\n'
		printf '%s\n' "󰐥  Shut down" "󰜉  Restart" "󰍃  Log out" "󰤄  Suspend" "$back" ;;
	quick)
		printf '\0prompt\x1fQuick settings\n'
		printf '%s\n' "󰓅  Power mode" "$autolock" "$layout" "$monitors" "$zone" "$back" ;;
	mode)
		printf '\0prompt\x1fPower mode\n'
		now=$(busctl get-property "${ppd[@]}" ActiveProfile 2>/dev/null | cut -d'"' -f2)
		if [[ -z $now ]]; then
			echo "Not available on this computer"
		else
			offered=$(busctl get-property "${ppd[@]}" Profiles | grep -oE '"Profile" s "[a-z-]+"' | cut -d'"' -f4)
			for name in performance balanced power-saver; do
				grep -qx "$name" <<<"$offered" || continue
				echo "$(mode_label "$name")$([[ $name = "$now" ]] && echo "  󰄬")"
			done
		fi
		echo "$back" ;;
	idle)
		printf '\0prompt\x1fAuto lock\n'
		now=$("$idle" show)
		for time in 5 10 15 off; do
			[[ $time = off ]] && name=Disable || name="$time min"
			echo "$name$([[ $time = "$now" ]] && echo "$tick")"
		done
		echo "$back" ;;
	zone)
		printf '\0prompt\x1fTime zone\n'
		now=$("$timezone" show)
		echo "Automatic$([[ $now = on ]] && echo "$tick")"
		echo "Keep $(timedatectl show -p Timezone --value)$([[ $now = off ]] && echo "$tick")"
		echo "$back" ;;
	keyboard)
		printf '\0prompt\x1fKeyboard layout\n'
		"$keyboard" list | sed "1s/\$/$tick/"   # the first one is in use
		echo "$back" ;;
	screens)
		printf '\0prompt\x1fScreens\n'
		found=$("$screens" list)
		if [[ -z $found ]]; then echo "Only one screen is connected"
		else while IFS='|' read -r _ name now; do echo "$name${now:+$tick}"; done <<<"$found"; fi
		echo "$back" ;;
esac
