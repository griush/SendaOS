#!/bin/bash
# screens.sh           : arrange the screens as last chosen for these monitors (login and reload)
# screens.sh list      : the arrangements, as mode|name|1 when it is the one in use
# screens.sh set MODE  : right, left, up, down, duplicate, main or others, now and the next time
#                        that these monitors are connected
# screens.sh watch     : arrange them again whenever a screen is connected or disconnected
# Monitors without a choice are left as Sway puts them: extended to the right.
file=~/.config/senda/screens                          # one line per set of monitors: mode|monitors
touched=${XDG_RUNTIME_DIR:-/tmp}/senda-screens$WAYLAND_DISPLAY   # exists once something was arranged
copy=duplicate                                        # workspace that shows the copy

outputs() { swaymsg -r -t get_outputs | jq -c 'map(select(.non_desktop != true))'; }
sway() { swaymsg -q -- "$1"; }

# The main screen is the built-in one, or the first one on a desktop computer
look() {
	local all; all=$(outputs)
	mapfile -t names < <(jq -r 'sort_by((.name | test("^(eDP|LVDS|DSI)") | not), .name)[].name' <<<"$all")
	main=${names[0]-} others=("${names[@]:1}")
	monitors=$(jq -r --arg main "$main" '[.[] | select(.name != $main) | "\(.make) \(.model) \(.serial)"] | sort | join(" + ")' <<<"$all")
	monitors=${monitors//|/ }
}
saved() { awk -F'|' -v m="$monitors" '$2 == m { print $1; exit }' "$file" 2>/dev/null; }

# place X|Y NAME...: puts the screens in a row or a column, in that order
place() {
	local axis=$1 at=0 name size; shift
	for name; do
		size=$(outputs | jq -r --arg name "$name" --arg axis "$axis" \
			'.[] | select(.name == $name).rect | if $axis == "x" then .width else .height end')
		[[ $axis = x ]] && sway "output \"$name\" position $at 0" || sway "output \"$name\" position 0 $at"
		at=$((at + size))
	done
}

stop_copy() {
	local free
	pkill -U "$UID" -f '^wl-mirror --fullscreen-output' || return 0
	sleep 0.3
	# Its workspace becomes a normal one, with the first free number
	free=$(swaymsg -r -t get_workspaces | jq '[.[].num] as $used | first(range(1; 100) | select(IN($used[]) | not))')
	sway "rename workspace $copy to $free" 2>/dev/null
}

start_copy() {
	local name id n=0
	for name in "${others[@]}"; do
		# What was open there moves to the main screen, so that nothing is left behind the copy
		while IFS= read -r id; do
			sway "[con_id=$id] move workspace to output \"$main\""
		done < <(swaymsg -r -t get_tree | jq --arg name "$name" \
			'.nodes[] | select(.name == $name).nodes[] | first(.. | objects | select(.pid? != null and .type != "workspace").id)')
		((n++))
		sway "focus output \"$name\"; workspace $copy$( ((n > 1)) && echo "$n")"
		setsid -f wl-mirror --fullscreen-output "$name" "$main" >/dev/null 2>&1 </dev/null
		sleep 0.7                                     # its window takes the focus when it opens
	done
	sway "focus output \"$main\""
}

arrange() {
	local name
	touch "$touched"
	stop_copy
	# First turn on, then off: there is always one screen on
	for name in "${names[@]}"; do
		[[ $1 = main && $name != "$main" || $1 = others && $name = "$main" ]] || sway "output \"$name\" enable"
	done
	case $1 in
		right)     place x "$main" "${others[@]}" ;;
		left)      place x "${others[@]}" "$main" ;;
		down)      place y "$main" "${others[@]}" ;;
		up)        place y "${others[@]}" "$main" ;;
		duplicate) place x "$main" "${others[@]}"; start_copy ;;
		main)      for name in "${others[@]}"; do sway "output \"$name\" disable"; done ;;
		others)    place x "${others[@]}"; sway "output \"$main\" disable" ;;
	esac
}

again() {
	local mode
	look
	[[ $main ]] || return
	if (( ! ${#others[@]} )); then mode=right         # one screen left: make sure it is on
	else mode=$(saved); fi
	if [[ $mode && ${#others[@]} -gt 0 ]]; then arrange "$mode"
	# Undo what an earlier choice did, such as turning a screen off
	elif [[ -e $touched ]]; then arrange right; fi
}

case ${1-} in
	'')   again ;;
	list) look
	      (( ${#others[@]} )) || exit 0
	      now=$(saved)
	      [[ $main =~ ^(eDP|LVDS|DSI) ]] && only="Only the laptop screen" || only="Only $main"
	      copies="Duplicate"; command -v wl-mirror >/dev/null || copies="Duplicate (install wl-mirror first)"
	      (( ${#others[@]} == 1 )) && rest="Only the other screen" || rest="Only the other screens"
	      for entry in "right|Extend right" "left|Extend left" "up|Extend up" "down|Extend down" \
	      	"duplicate|$copies" "main|$only" "others|$rest"; do
	      	echo "$entry|$([[ ${entry%%|*} = "${now:-right}" ]] && echo 1)"
	      done ;;
	set)  [[ ${2-} =~ ^(right|left|up|down|duplicate|main|others)$ ]] || { echo "screens.sh: unknown mode \"${2-}\"" >&2; exit 2; }
	      [[ $2 != duplicate ]] || command -v wl-mirror >/dev/null || { echo "screens.sh: wl-mirror is not installed" >&2; exit 1; }
	      look
	      (( ${#others[@]} )) || { echo "screens.sh: only one screen is connected" >&2; exit 1; }
	      mkdir -p "${file%/*}"
	      { awk -F'|' -v m="$monitors" '$2 != m' "$file" 2>/dev/null; echo "$2|$monitors"; } >"$file.new" && mv "$file.new" "$file"
	      arrange "$2" ;;
	watch)
	      look; before=${names[*]}/$monitors
	      swaymsg -r -m -t subscribe '["output"]' | while read -r _; do
	      	sleep 1; while read -r -t 0.1 _; do :; done     # several events come together
	      	look
	      	[[ ${names[*]}/$monitors = "$before" ]] && continue
	      	before=${names[*]}/$monitors
	      	again
	      done ;;
	*)    echo "usage: screens.sh [list | set MODE | watch]" >&2; exit 2 ;;
esac
