#!/bin/bash
# Turns an Arch Linux installation into SendaOS: packages, system files, services and the
# user's starter files. Safe to run again. Runs as root:  ./setup.sh <user>
# install.sh runs it on a new system, and "senda pull" after changing the version.
set -euo pipefail
umask 022

system=/usr/local/share/sendaos
state=/var/lib/sendaos/installed              # commit of the last complete setup
here=$(dirname "$(readlink -f "$0")")

step() { printf '\n\033[1;33m==>\033[0;1m %s\033[0m\n' "$*"; }
die() { echo "setup: $*" >&2; exit 1; }

(( EUID == 0 )) || die "run this as root"
command -v pacman >/dev/null || die "this is not Arch Linux"
user=${1:-${DOAS_USER:-${SUDO_USER:-}}}
[[ -n $user && $user != root ]] || die "say which user to prepare: ./setup.sh <user>"
home=$(getent passwd "$user" | cut -d: -f6)
[[ -n $home && -d $home ]] || die "the user $user does not exist or has no home folder"
as_user() { runuser -u "$user" -- env HOME="$home" "$@"; }

### SendaOS itself is a git clone, so it can change version later
if [[ $here != "$system" ]]; then
	[[ ! -e $system ]] || die "SendaOS is already in $system. Use \"senda pull\" to change its version"
	command -v git >/dev/null || pacman -Syu --needed --noconfirm git
	step "Copying SendaOS to $system"
	git -c safe.directory='*' -C "$here" rev-parse -q --verify HEAD >/dev/null || die "$here is not a git clone"
	origin=$(git -c safe.directory='*' -C "$here" remote get-url origin 2>/dev/null || true)
	mkdir -p "${system%/*}"
	git -c safe.directory='*' -c advice.detachedHead=false clone -q --no-hardlinks "$here" "$system.new"
	# Updates are read without an account, so use the https address
	[[ $origin =~ ^git@([^:]+):(.+)$ ]] && origin=https://${BASH_REMATCH[1]}/${BASH_REMATCH[2]}
	[[ -z $origin ]] || git -C "$system.new" remote set-url origin "$origin"
	mv "$system.new" "$system"
	exec "$system/setup.sh" "$user"
fi
cd "$system"
commit=$(git rev-parse HEAD)
last=$(cat $state 2>/dev/null || true)
git rev-parse -q --verify "$last^{commit}" >/dev/null 2>&1 || last=

### Packages. After the first time only the ones new in this version, so a package
### that the user removed does not come back
list() { sed 's/#.*//' | xargs -rn1 | sort -u; }
mapfile -t packages < <(list <packages.txt)
if [[ -n $last ]]; then
	mapfile -t packages < <(comm -13 <(git show "$last:packages.txt" | list) <(printf '%s\n' "${packages[@]}"))
fi
if (( ${#packages[@]} )); then mapfile -t packages < <(pacman -T "${packages[@]}" || true); fi
if (( ${#packages[@]} )); then
	step "Installing ${#packages[@]} packages"
	pacman -Syu --needed --noconfirm "${packages[@]}"
fi

### System files
step "System files"
for file in etc/greetd/config.toml etc/gtk-3.0/settings.ini etc/gtk-4.0/settings.ini etc/issue \
	etc/pacman.d/hooks/* etc/polkit-1/rules.d/* etc/xdg/mimeapps.list; do
	install -Dm644 "$file" "/$file"
done
install -m644 branding/os-release /usr/lib/os-release
mkdir -p /usr/local/bin
for file in bin/*; do ln -sfn "$system/$file" "/usr/local/bin/${file##*/}"; done

# doas: written once, and checked first, because a wrong file would lock everybody out of root
if [[ ! -e /etc/doas.conf ]]; then
	doas -C etc/doas.conf
	install -m600 etc/doas.conf /etc/doas.conf
fi
[[ -e /usr/bin/sudo || -e /usr/local/bin/sudo ]] || ln -s /usr/bin/doas /usr/local/bin/sudo

### Services
step "Services"
services=(greetd bluetooth power-profiles-daemon systemd-timesyncd fstrim.timer)
# NVIDIA's driver: save the card's memory before sleep, or the screen can stay black after it
pacman -Q nvidia-utils &>/dev/null && services+=(nvidia-suspend nvidia-resume nvidia-hibernate)
# Another network manager already in use stays
if systemctl -q is-enabled NetworkManager 2>/dev/null || systemctl -q is-enabled dhcpcd 2>/dev/null; then
	echo "Keeping the network manager of this system"
else
	for file in etc/systemd/network/*; do install -Dm644 "$file" "/$file"; done
	services+=(iwd systemd-networkd systemd-resolved)
	# Inside the installer this file belongs to the live USB, and install.sh creates the link
	systemd-detect-virt -q --chroot || mountpoint -q /etc/resolv.conf || ln -sfn ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
fi
systemctl -q enable "${services[@]}"
systemctl -q --global enable pipewire.socket pipewire-pulse.socket wireplumber.service

### The user
step "User $user"
usermod -aG wheel "$user"
starter() {
	if as_user test -e "$home/$1" -o -L "$home/$1"; then echo "  kept your ~/$1"; return; fi
	as_user mkdir -p "$(dirname "$home/$1")"
	as_user cp "$system/home/$1" "$home/$1"
}
if [[ ! -e $home/.config/senda/settings ]]; then
	while IFS= read -r file; do starter "${file#home/}"; done < <(git ls-files home)
	usermod -s /usr/bin/zsh "$user"
	# Documents, Downloads... in the language of the system
	as_user env "$(grep -s ^LANG= /etc/locale.conf || echo LANG=C.UTF-8)" xdg-user-dirs-update || true
	# kew's music folder has that language's name too (Música, Musik...). Only in SendaOS's
	# own copy of kewrc: a kewrc that the user already had stays as it is
	music=$(as_user xdg-user-dir MUSIC 2>/dev/null || true)
	if [[ -n $music && $music != "$home" ]] && cmp -s "$home/.config/kew/kewrc" home/.config/kew/kewrc; then
		[[ $music = "$home"/* ]] && music="~${music#"$home"}"
		music=${music//[&|\\]/\\&}
		as_user sed -i "s|^path=~/Music\$|path=$music|" "$home/.config/kew/kewrc"
	fi
	# The desktop config is ready before the first login. senda-session applies it again at each login
	as_user env -u SWAYSOCK "$system/bin/senda" apply || true
elif [[ -n $last ]]; then
	# Only the files that this version adds, so a file that the user deleted does not come back
	while IFS= read -r file; do starter "${file#home/}"; done < <(git diff --name-only --diff-filter=A "$last" HEAD -- home)
fi

### Brave. SendaOS works without it, so a failed download does not stop the setup
if [[ ! -e /opt/brave-origin ]]; then
	step "Brave Origin"
	brave/install.sh || echo "Brave is not installed. \"senda update\" tries again" >&2
fi

mkdir -p "${state%/*}"
echo "$commit" >$state
step "SendaOS $(git describe --tags --always) is ready"
