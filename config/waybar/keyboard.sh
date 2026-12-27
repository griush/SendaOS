#!/bin/bash
# Keyboard layout in use, such as "es" or "us intl". Sway says when it changes, so no polling
list=/usr/share/X11/xkb/rules/evdev.lst

# Sway only gives the long name ("Spanish"): find its short one in the list of layouts
short() {
	awk -v name="$1" '
		/^!/ { section = $2; next }
		section == "layout"  { code = $1; sub(/^ *[^ ]+ +/, ""); if ($0 == name) { print code; exit } }
		section == "variant" { code = $1; layout = $2; sub(/:$/, "", layout)
		                       sub(/^ *[^ ]+ +[^ ]+: /, ""); if ($0 == name) { print layout, code; exit } }
	' "$list" 2>/dev/null
}

# Listen before asking for the current one, so that no change is missed
{ swaymsg -r -m -t subscribe '["input"]' & swaymsg -r -t get_inputs; wait; } |
	grep --line-buffered -o '"xkb_active_layout_name": *"[^"]*"' |
	while IFS='"' read -r _ _ _ name _; do
		[[ -z $name || $name = "$shown" ]] && continue
		shown=$name
		code=$(short "$name")
		printf '{"text": "%s", "tooltip": "Keyboard: %s"}\n' "${code:-$name}" "$name"
	done
