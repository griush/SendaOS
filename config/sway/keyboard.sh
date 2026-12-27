#!/bin/bash
# keyboard.sh           : use the layout chosen in the menu again (at login and after a reload)
# keyboard.sh list      : the names of the layouts, the one in use first
# keyboard.sh set NAME  : change to that layout, now and for the next logins
# The layout in ~/.config/senda/settings is the default. Changing it there forgets the choice
# made in the menu.
file=~/.config/senda/keyboard              # default layout, then the chosen one
default='@keyboard_layout@|@keyboard_variant@'

# desktop layout | desktop variant | name. The same ones as in install.sh
layouts='us||English (US)
us|intl|English (US, international)
gb||English (UK)
es||Spanish
es|cat|Catalan
latam||Spanish (Latin America)
fr|oss|French
de||German
it||Italian
pt||Portuguese
br||Portuguese (Brazil)
be||Belgian
ch|fr|Swiss (French)
ch||Swiss (German)
ca||French (Canada)
nl||Dutch
dk||Danish
no||Norwegian
se||Swedish
fi||Finnish
is||Icelandic
ie||Irish
ee||Estonian
pl||Polish
cz||Czech
sk||Slovak
hu||Hungarian
si||Slovenian
hr||Croatian
ro||Romanian
tr||Turkish
jp||Japanese
us|dvorak|English (Dvorak)
us|colemak|English (Colemak)'
# A default that is not in the list, such as "us,es", goes by its own name
grep -qF "$default|" <<<"$layouts" || layouts="$default|${default/%|/}"$'\n'$layouts

chosen=
{ read -r base && read -r chosen; } 2>/dev/null <"$file"
[[ $chosen && $base = "$default" ]] || chosen=

# use LAYOUT|VARIANT: the variant is emptied first, as the old one may not exist in the new layout
use() {
	swaymsg -q "input type:keyboard xkb_variant \"\"; input type:keyboard xkb_layout \"${1%%|*}\"; input type:keyboard xkb_variant \"${1#*|}\""
}

case ${1-} in
	'')   [[ -z $chosen ]] || use "$chosen" ;;
	list) now=${chosen:-$default}
	      { grep -F "$now|" <<<"$layouts"; grep -vF "$now|" <<<"$layouts"; } | cut -d'|' -f3 ;;
	set)  new=$(awk -F'|' -v name="${2-}" '$3 == name { print $1 "|" $2; exit }' <<<"$layouts")
	      [[ $new ]] || { echo "keyboard.sh: no layout called \"${2-}\"" >&2; exit 1; }
	      if [[ $new = "$default" ]]; then rm -f "$file"
	      else mkdir -p "${file%/*}" && printf '%s\n' "$default" "$new" >"$file"; fi
	      use "$new" ;;
	*)    echo "usage: keyboard.sh [list | set NAME]" >&2; exit 2 ;;
esac
