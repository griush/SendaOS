#!/bin/bash
# timezone.sh watch  : set the time zone of the place you are in, at login and on every new network
# timezone.sh on|off : do that, or leave the time zone alone, now and for the next logins
# timezone.sh show   : print "on" or "off"
# The place comes from the internet address: geoip.kde.org, run by KDE, sees only that.
# With a VPN nothing changes, as the address is the one of the VPN.
# By hand: timezone.sh off, then timedatectl set-timezone Europe/Paris
# Setting it without a password: /etc/polkit-1/rules.d/50-sendaos-timezone.rules
file=~/.config/senda/timezone              # not in ~/.local/share/senda: senda apply empties it
vpn=~/.local/share/senda/waybar/vpn.sh

state=$(cat "$file" 2>/dev/null)
[[ $state = off ]] || state=on

# The network in use: its router and the router's hardware address, as many share 192.168.1.1
network() {
	local family via dev
	for family in -4 -6; do
		read -r via dev < <(ip "$family" route show default | awk '$2 == "via" { print $3, $5; exit }')
		[[ -z $via ]] || echo "$via $dev $(ip neigh show "$via" dev "$dev" | grep -oE 'lladdr [0-9a-f:]+')"
	done
}

# Fails when it has to be tried again later: no internet yet, or a Wi-Fi that asks to sign in first
update() {
	local zone
	[[ $(cat "$file" 2>/dev/null) != off ]] || return 0
	[[ -z $("$vpn") ]] || return 0
	zone=$(curl -sf -m 10 https://geoip.kde.org/v1/timezone | jq -er .time_zone 2>/dev/null) || return 1
	[[ $zone =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ && -f /usr/share/zoneinfo/$zone ]] || return 1
	[[ $zone = "$(timedatectl show -p Timezone --value)" ]] || timedatectl --no-ask-password set-timezone "$zone"
}

watch() {
	local before= now wait=1 retry=60 code
	while true; do
		# Wait for a change in the network, or for the next try. Several changes come together
		read -r -t "$wait" _; code=$?
		(( code == 0 || code > 128 )) || return     # ip has ended
		(( code )) || retry=60
		while read -r -t 3 _; do :; done
		now=$(network)/$("$vpn")
		wait=86400
		[[ $now != "$before" ]] || continue
		before=$now
		[[ $now != / ]] || continue                 # no network
		# Less and less often, up to once an hour
		update || { before= wait=$retry retry=$(( retry < 1800 ? retry * 2 : 3600 )); }
	done < <(exec ip monitor route address)
}

case ${1-} in
	watch)  watch ;;
	show)   echo "$state" ;;
	on|off) mkdir -p "${file%/*}" && echo "$1" >"$file" && update ;;
	*)      echo "usage: timezone.sh watch | on | off | show" >&2; exit 2 ;;
esac
