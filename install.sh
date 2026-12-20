#!/bin/bash
# Installs SendaOS on a computer, from the official Arch Linux USB:
#
#   pacman -Sy git
#   git clone https://github.com/griush/SendaOS
#   SendaOS/install.sh
#
# The first part only asks questions. Nothing is written to a disk until the summary
# screen is confirmed. The second part (from "Installation" on) does the work.
set -uo pipefail
umask 022

here=$(dirname "$(readlink -f "$0")")
log=/tmp/sendaos-install.log
title=SendaOS

die() { printf '\n\033[1;31minstall: %s\033[0m\n' "$*" >&2; exit 1; }
step() { printf '\n\033[1;33m==>\033[0;1m %s\033[0m\n' "$*"; }

### Checks
(( EUID == 0 )) || die "run this as root"
command -v pacstrap >/dev/null && command -v arch-chroot >/dev/null || die "start this from the official Arch Linux USB"
[[ $(uname -m) = x86_64 ]] || die "only 64-bit PCs are supported"
[[ $(cat /sys/firmware/efi/fw_platform_size 2>/dev/null) = 64 ]] ||
	die "this PC started in the old BIOS mode. Turn on UEFI in its setup and start the USB again"
git -c safe.directory='*' -C "$here" rev-parse -q --verify HEAD >/dev/null || die "download SendaOS with git clone, see the top of this file"
if ! curl -sfI -m 15 -o /dev/null https://archlinux.org; then
	die "no internet connection. Connect a cable, or for Wi-Fi:
    iwctl station list                         shows the name of the card, like wlan0
    iwctl station wlan0 get-networks           shows the networks
    iwctl station wlan0 connect \"NETWORK\"      asks for the password
Then run this again"
fi
if ! command -v dialog >/dev/null; then
	echo "Preparing the installer..."
	systemctl start pacman-init.service 2>/dev/null     # the keys that verify the packages
	pacman -Sy --noconfirm --needed dialog >"$log" 2>&1 || { tail "$log"; die "could not download dialog"; }
fi

### Screens
export DIALOGRC=$here/branding/dialogrc
[[ $TERM = linux ]] && printf '\033]P3ff8c00\033]PBffb347'      # yellow becomes the SendaOS orange

# ask OPTIONS...: shows a screen and leaves the reply in $answer. Fails when the user goes back
ask() {
	exec 3>&1
	answer=$(dialog --backtitle "$title" --no-collapse --cancel-label Back "$@" 2>&1 1>&3)
	local code=$?
	exec 3>&-
	return $code
}
say() { dialog --backtitle "$title" --no-collapse --title "${2:-Please check}" --msgbox "\n$1" 12 66; }
# ask_password TITLE TEXT: asks twice
ask_password() {
	local first
	while true; do
		ask --title "$1" --insecure --passwordbox "\n$2" 13 66 || return 1
		first=$answer
		if [[ -z $first ]]; then say "The password cannot be empty."; continue; fi
		ask --title "$1" --insecure --passwordbox "\nType it again:" 13 66 || continue
		[[ $first = "$answer" ]] && return 0
		say "The two passwords are different. Try again."
	done
}

# console name | desktop layout | desktop variant | description
keyboards='us|us||English (US)
us-acentos|us|intl|English (US, international)
uk|gb||English (UK)
es|es||Spanish
es|es|cat|Catalan
la-latin1|latam||Spanish (Latin America)
fr-latin9|fr|oss|French
de-latin1|de||German
it|it||Italian
pt-latin1|pt||Portuguese
br-abnt2|br||Portuguese (Brazil)
be-latin1|be||Belgian
fr_CH-latin1|ch|fr|Swiss (French)
de_CH-latin1|ch||Swiss (German)
cf|ca||French (Canada)
nl|nl||Dutch
dk-latin1|dk||Danish
no-latin1|no||Norwegian
sv-latin1|se||Swedish
fi|fi||Finnish
is-latin1|is||Icelandic
ie|ie||Irish
et|ee||Estonian
pl2|pl||Polish
cz-qwertz|cz||Czech
sk-qwertz|sk||Slovak
hu|hu||Hungarian
slovene|si||Slovenian
croat|hr||Croatian
ro|ro||Romanian
trq|tr||Turkish
jp106|jp||Japanese
dvorak|us|dvorak|English (Dvorak)
colemak|us|colemak|English (Colemak)'

languages=(en_US "English (US)" en_GB "English (UK)" es_ES Español ca_ES Català gl_ES Galego eu_ES Euskara
	fr_FR Français de_DE Deutsch it_IT Italiano pt_PT Português pt_BR "Português (Brasil)" nl_NL Nederlands
	da_DK Dansk nb_NO Norsk sv_SE Svenska fi_FI Suomi pl_PL Polski cs_CZ Čeština ro_RO Română tr_TR Türkçe
	other "Another one...")

keyboard=1 language=en_US zone=UTC computer=sendaos user= password= disk= encrypt= luks_password= swap=4

screen_keyboard() {
	local items=() line n=0
	while IFS= read -r line; do items+=($((++n)) "${line##*|}"); done <<<"$keyboards"
	ask --title "Keyboard" --cancel-label Exit --default-item "$keyboard" \
		--menu "\nIt is used from now on, also for passwords." 22 66 13 "${items[@]}" || return 1
	keyboard=$answer
	IFS='|' read -r console_keyboard layout variant keyboard_name < <(sed -n "${keyboard}p" <<<"$keyboards")
	loadkeys -q "$console_keyboard" 2>/dev/null || true
}

screen_language() {
	local items=() name
	ask --title "Language" --default-item "$language" --menu "\nLanguage of the programs." 22 66 13 "${languages[@]}" || return 1
	if [[ $answer = other ]]; then
		for name in $(sed -nE 's/^#? *([a-z]{2,3}_[A-Z]{2}(@[a-z]+)?)(\.UTF-8)?[ /]+UTF-8.*/\1/p' /etc/locale.gen | sort -u); do
			items+=("$name" "")
		done
		ask --title "Language" --menu "\nLanguage and country." 22 66 13 "${items[@]}" || { screen_language; return; }
	fi
	language=$answer
}

zones() { awk '!/^#/ { print $3 } END { print "UTC" }' /usr/share/zoneinfo/zone.tab; }
screen_zone() {
	local items=() name region
	while true; do
		items=()
		for name in $(zones | sed 's|/.*||' | sort -u); do items+=("$name" ""); done
		ask --title "Time zone" --default-item "${zone%%/*}" --menu "\nPart of the world." 22 66 13 "${items[@]}" || return 1
		region=$answer
		[[ -e /usr/share/zoneinfo/$region && ! -d /usr/share/zoneinfo/$region ]] && { zone=$region; return 0; }
		items=()
		for name in $(zones | sed -n "s|^$region/||p" | sort); do items+=("$name" ""); done
		ask --title "Time zone" --default-item "${zone#*/}" --menu "\nCity." 22 66 13 "${items[@]}" || continue
		zone=$region/$answer
		return 0
	done
}

screen_computer() {
	while true; do
		ask --title "Computer name" --inputbox "\nThe name of this computer on the network. Letters, numbers and dashes." 13 66 "$computer" || return 1
		computer=$answer
		[[ $computer =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$ ]] && return 0
		say "\"$computer\" cannot be used. Use only letters, numbers and dashes."
	done
}

screen_user() {
	while true; do
		ask --title "User name" --inputbox "\nYour user name. Lowercase letters, numbers, - and _" 13 66 "$user" || return 1
		user=$answer
		if [[ ! $user =~ ^[a-z_][a-z0-9_-]{0,30}$ ]]; then
			say "\"$user\" cannot be used. Start with a lowercase letter, then lowercase letters, numbers, - and _"
		elif getent passwd "$user" >/dev/null || getent group "$user" >/dev/null || [[ $user = greeter ]]; then
			say "The system already uses the name \"$user\". Choose another one."
		else
			return 0
		fi
	done
}

screen_password() {
	ask_password "Password" "Password for $user. It is also the one of the root account." || return 1
	password=$answer
}

# The disk that holds the running USB is never offered
live_disk() {
	local source
	source=$(findmnt -no SOURCE /run/archiso/bootmnt 2>/dev/null) || return 0
	lsblk -snpo NAME,TYPE -l "$source" 2>/dev/null | awk '$2 == "disk" || $2 == "rom" { print $1 }'
}
screen_disk() {
	local items=() name size type ro live
	live=$(live_disk)
	while read -r name size type ro; do
		[[ $type = disk && $ro = 0 && $name != /dev/zram* ]] || continue
		(( size >= 16 * 1000 ** 3 )) || continue
		grep -qxF "$name" <<<"$live" && continue
		items+=("${name#/dev/}" "$(disk_info "$name")")
	done < <(lsblk -dpnbo NAME,SIZE,TYPE,RO)
	items+=(manual "Use partitions that I prepare myself")
	ask --title "Disk" --default-item "${disk:-}" --menu "\nThe chosen disk is ERASED completely, but not before the summary." 18 76 8 "${items[@]}" || return 1
	disk=$answer
}
disk_info() {
	local model content
	model=$(lsblk -dno MODEL "$1" | xargs) content=$(lsblk -no FSTYPE "$1" | sort -u | xargs)
	echo "$(lsblk -dno SIZE "$1" | xargs)  ${model:-unknown model}  (${content:-empty})"
}

# What is missing to install on /mnt, empty when all is right
manual_problem() {
	local fs
	mountpoint -q /mnt || { echo "Nothing is mounted at /mnt."; return; }
	fs=$(findmnt -no FSTYPE /mnt)
	[[ $fs = ext4 || $fs = xfs || $fs = btrfs ]] || { echo "/mnt is $fs. Use ext4, xfs or btrfs."; return; }
	[[ ! -e /mnt/usr && ! -e /mnt/etc ]] || { echo "There is already a system in /mnt."; return; }
	mountpoint -q /mnt/boot || { echo "The EFI partition is not mounted at /mnt/boot."; return; }
	[[ $(findmnt -no FSTYPE /mnt/boot) = vfat ]] || { echo "The partition at /mnt/boot is not FAT32."; return; }
	[[ $(lsblk -dno PARTTYPE "$(findmnt -no SOURCE /mnt/boot)") = c12a7328-f81f-11d2-ba4b-00a0c93ec93b ]] ||
		{ echo "The partition at /mnt/boot does not have the type \"EFI System\"."; return; }
	[[ ! -e /mnt/boot/vmlinuz-linux && ! -e /mnt/boot/limine.conf ]] ||
		{ echo "/mnt/boot already has the boot files of another system. Use another EFI partition."; return; }
	(( $(df --output=avail -B1M /mnt/boot | tail -1) >= 300 )) || { echo "/mnt/boot needs 300 MB free."; return; }
	(( $(df --output=avail -B1G /mnt | tail -1) >= 8 )) || { echo "/mnt needs 8 GB free."; return; }
}
screen_manual() {
	[[ $disk = manual ]] || return 2
	local problem
	while true; do
		problem=$(manual_problem)
		[[ -z $problem ]] && return 0
		ask --title "Your own partitions" --menu "\n$problem\n\nPrepare this, then choose Check:\n\
  /mnt        the system: ext4, xfs or btrfs, encrypted or not\n\
  /mnt/boot   the EFI partition, FAT32, 300 MB free\n\
  swapon      on a swap partition, if you want swap" 20 72 2 \
			shell "Open a shell. Type exit to come back" check "Check again" || return 1
		if [[ $answer = shell ]]; then
			clear
			echo "Useful: lsblk, cfdisk, mkfs.ext4, mkfs.fat -F32, cryptsetup, mount, swapon. Type exit to come back."
			bash
		fi
	done
}

screen_encryption() {
	[[ $disk != manual ]] || return 2
	local default=()
	[[ $encrypt = no ]] && default=(--defaultno)
	ask --title "Encryption" "${default[@]}" --extra-button --extra-label Back --yes-label Encrypt --no-label "Do not encrypt" --yesno "
Encrypt the disk? Without the password, nobody can read your files if the computer is lost or stolen.

It asks for this password at every start. IF YOU FORGET IT, YOUR FILES ARE LOST: nobody can recover them." 14 70
	case $? in
		0) ask_password "Encryption password" "Password to unlock the disk at every start. It can be the same as the one of your user." || { screen_encryption; return; }
		   luks_password=$answer encrypt=yes ;;
		1) encrypt=no luks_password= ;;
		*) return 1 ;;
	esac
}

screen_swap() {
	[[ $disk != manual ]] || return 2
	local max default=$swap
	max=$(( $(lsblk -dnbo SIZE "/dev/$disk") / 1024 ** 3 - 12 ))
	[[ $swap = 4 || $swap = 8 || $swap = 16 || $swap = 0 ]] || default=other
	while true; do
		ask --title "Swap" --default-item "$default" --menu "\nDisk space to use when the memory is full." 16 66 5 \
			4 "4 GB, enough for most computers" 8 "8 GB" 16 "16 GB" other "Another size" 0 "No swap" || return 1
		if [[ $answer = other ]]; then
			ask --title "Swap" --inputbox "\nSize in GB, 4 or more:" 13 66 || continue
			[[ $answer =~ ^[1-9][0-9]{0,3}$ ]] && (( answer >= 4 )) || { say "Type a number of 4 or more."; continue; }
		fi
		(( answer <= max )) || { say "That does not fit on this disk."; continue; }
		swap=$answer
		return 0
	done
}

screen_summary() {
	local text
	text="
Keyboard      $keyboard_name
Language      $language
Time zone     $zone
Computer      $computer
User          $user
Graphics      $(detect_graphics; echo "$graphics")
"
	if [[ $disk = manual ]]; then
		text+="Disk          your partitions: $(findmnt -no SOURCE /mnt) and $(findmnt -no SOURCE /mnt/boot)
Swap          $(swapon --show=NAME --noheadings | grep -v zram | xargs | grep . || echo none)

Nothing is formatted. The system is installed on these partitions."
		ask --title "Summary" --extra-button --extra-label Back --yes-label Install --no-label Exit --yesno "$text" 20 76
		case $? in 0) return 0 ;; 1) leave ;; *) return 1 ;; esac
	fi
	text+="Disk          $disk  $(disk_info "/dev/$disk")
Encryption    $encrypt
Swap          $( ((swap)) && echo "$swap GB" || echo none)

EVERYTHING ON $disk WILL BE ERASED.
To install, type the name of the disk: $disk"
	while true; do
		ask --title "Summary" --ok-label Install --inputbox "$text" 22 76 || return 1
		[[ $answer = "$disk" ]] && return 0
		say "That is not \"$disk\". Nothing was changed." "Not installed"
	done
}

leave() { clear; echo "Nothing was changed."; exit 0; }

### Hardware. Sets $graphics (for the summary), $drivers and $firmware (packages), $nvidia_main
detect_graphics() {
	local dev vendor id
	graphics= drivers=(mesa) nvidia_main=
	firmware=(linux-firmware-amd linux-firmware-atheros linux-firmware-broadcom linux-firmware-cirrus
		linux-firmware-mediatek linux-firmware-other linux-firmware-realtek linux-firmware-ti)
	for dev in /sys/bus/pci/devices/*; do
		vendor=$(<"$dev/vendor") id=$(<"$dev/device")
		case $(<"$dev/class") in
			0x03*)
				case $vendor in
					0x8086) graphics+="Intel, "; drivers+=(vulkan-intel intel-media-driver) ;;
					0x1002) graphics+="AMD, "; drivers+=(vulkan-radeon); firmware+=(linux-firmware-amdgpu linux-firmware-radeon) ;;
					0x10de)
						# NVIDIA's driver supports the GTX 16, RTX 20 and later
						if (( id >= 0x1e00 )); then
							graphics+="NVIDIA, "; drivers+=(nvidia-open nvidia-utils)
							[[ $(cat "$dev/boot_vga" 2>/dev/null) = 1 ]] && nvidia_main=yes
						else
							graphics+="NVIDIA (older card, free driver), "; drivers+=(vulkan-nouveau); firmware+=(linux-firmware-nvidia)
						fi ;;
				esac ;;
			0x0401* | 0x0403*) [[ $vendor = 0x8086 || $vendor = 0x1022 ]] && firmware+=(sof-firmware alsa-ucm-conf) ;;
		esac
		[[ $vendor = 0x8086 ]] && firmware+=(linux-firmware-intel)
	done
	graphics=${graphics%, }; graphics=${graphics:-standard}
	systemd-detect-virt -q --vm && firmware=()
	case $(awk -F': ' '/^vendor_id/ { print $2; exit }' /proc/cpuinfo) in
		GenuineIntel) firmware+=(intel-ucode) ;;
		AuthenticAMD) firmware+=(amd-ucode) ;;
	esac
	# Several devices can ask for the same package
	mapfile -t drivers < <(printf '%s\n' "${drivers[@]}" | sort -u)
	mapfile -t firmware < <(printf '%s\n' "${firmware[@]}" | sed '/^$/d' | sort -u)
}

### Installation
part() { [[ $disk =~ [0-9]$ ]] && echo "/dev/${disk}p$1" || echo "/dev/$disk$1"; }

prepare_disk() {
	local dev=/dev/$disk name root
	step "Preparing $dev"
	# Leftovers of an earlier attempt
	umount -R /mnt 2>/dev/null || true
	for name in $(lsblk -lnpo NAME "$dev"); do swapoff "$name" 2>/dev/null || true; done
	for name in $(lsblk -lnpo NAME,TYPE "$dev" | awk '$2 == "crypt" { print $1 }'); do cryptsetup close "${name##*/}"; done
	[[ -z $(lsblk -no MOUNTPOINTS "$dev" | xargs) ]] || die "$dev is in use"

	for name in $(lsblk -lnpo NAME "$dev" | tac); do wipefs -qaf "$name"; done
	sgdisk --zap-all "$dev" >/dev/null || true
	sgdisk -n 1:0:+1G -t 1:ef00 -c 1:boot "$dev" >/dev/null
	(( swap == 0 )) || sgdisk -n "2:0:+${swap}G" -t 2:8200 -c 2:swap "$dev" >/dev/null
	sgdisk -n 3:0:0 -t 3:8304 -c 3:root "$dev" >/dev/null
	partprobe "$dev"; udevadm settle

	root=$(part 3)
	if [[ $encrypt = yes ]]; then
		printf %s "$luks_password" | cryptsetup -q luksFormat --type luks2 --key-file - "$root"
		printf %s "$luks_password" | cryptsetup open --allow-discards --persistent --key-file - "$root" root
		root=/dev/mapper/root
	fi
	mkfs.ext4 -qF -L sendaos "$root"
	mkfs.fat -F 32 -n BOOT "$(part 1)" >/dev/null
	mount "$root" /mnt
	mount --mkdir -o umask=0077 "$(part 1)" /mnt/boot
	if (( swap )) && [[ $encrypt = no ]]; then mkswap -q "$(part 2)"; swapon "$(part 2)"; fi
}

install_base() {
	local hooks=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block filesystems fsck) packages
	step "Installing Arch Linux"
	packages=(base linux limine efibootmgr dosfstools e2fsprogs git "${firmware[@]}" "${drivers[@]}")

	# The disk that holds /, below the encryption if there is any
	root_source=$(findmnt -no SOURCE /mnt | sed 's/\[.*//')
	root_fs=$(findmnt -no FSTYPE /mnt)
	if [[ $(lsblk -dno TYPE "$root_source") = crypt ]]; then
		packages+=(cryptsetup)
		hooks=("${hooks[@]/#block/block sd-encrypt}")
	fi
	case $root_fs in btrfs) packages+=(btrfs-progs) ;; xfs) packages+=(xfsprogs) ;; esac

	# These come first, because the start-up image is built when the kernel is installed
	mkdir -p /mnt/etc/mkinitcpio.conf.d
	echo "KEYMAP=$console_keyboard" >/mnt/etc/vconsole.conf
	{
		echo "# Written by the SendaOS installer"
		if [[ -n $nvidia_main ]]; then
			echo "MODULES=(nvidia nvidia_modeset nvidia_uvm nvidia_drm)"
			hooks=("${hooks[@]/#kms/}")
		fi
		echo "HOOKS=($(echo ${hooks[*]}))"
	} >/mnt/etc/mkinitcpio.conf.d/sendaos.conf

	pacstrap -K /mnt "${packages[@]}"
}

configure_system() {
	step "Configuring the system"
	genfstab -U /mnt >>/mnt/etc/fstab
	if [[ $disk != manual && $encrypt = yes ]] && (( swap )); then
		# A new random key at every start, so it needs no password
		echo "swap PARTUUID=$(lsblk -dno PARTUUID "$(part 2)") /dev/urandom swap,cipher=aes-xts-plain64,size=512" >>/mnt/etc/crypttab
		echo "/dev/mapper/swap none swap defaults 0 0" >>/mnt/etc/fstab
	fi
	ln -sf "/usr/share/zoneinfo/$zone" /mnt/etc/localtime
	arch-chroot /mnt hwclock --systohc || true
	local base=${language%@*} modifier=
	[[ $language = *@* ]] && modifier=@${language#*@}
	printf '%s\n' "en_US.UTF-8 UTF-8" "$base.UTF-8$modifier UTF-8" | sort -u >>/mnt/etc/locale.gen
	arch-chroot /mnt locale-gen
	# Some languages are only listed without ".UTF-8"
	if ! arch-chroot /mnt env LC_ALL="$base.UTF-8$modifier" locale charmap 2>/dev/null | grep -qx UTF-8; then die "the language $language does not work"; fi
	echo "LANG=$base.UTF-8$modifier" >/mnt/etc/locale.conf
	echo "$computer" >/mnt/etc/hostname

	arch-chroot /mnt useradd -m -G wheel "$user"
	printf '%s:%s\n' "$user" "$password" root "$password" | arch-chroot /mnt chpasswd
	# The Wi-Fi networks used during the installation
	if compgen -G '/var/lib/iwd/*.*' >/dev/null; then
		install -dm700 /mnt/var/lib/iwd
		cp -p /var/lib/iwd/*.* /mnt/var/lib/iwd/
	fi
}

install_boot() {
	local options disk_uuid esp parent number entry
	step "Boot menu"
	options="root=UUID=$(findmnt -no UUID /mnt) rw"
	if [[ $(lsblk -dno TYPE "$root_source") = crypt ]]; then
		disk_uuid=$(lsblk -snpo UUID,FSTYPE -l "$root_source" | awk '$2 == "crypto_LUKS" { print $1; exit }')
		options="rd.luks.name=$disk_uuid=root root=/dev/mapper/root rw"
	fi
	[[ $(findmnt -no FSROOT /mnt) = / ]] || options+=" rootflags=subvol=$(findmnt -no FSROOT /mnt)"
	{
		echo "timeout: 3"
		cat "$here/branding/limine-colours.conf"
		printf '\n/SendaOS\n    protocol: linux\n    path: boot():/vmlinuz-linux\n    module_path: boot():/initramfs-linux.img\n    cmdline: %s\n' "$options quiet loglevel=3"
		printf '\n/SendaOS (text mode, for repairs)\n    protocol: linux\n    path: boot():/vmlinuz-linux\n    module_path: boot():/initramfs-linux.img\n    cmdline: %s\n' "$options systemd.unit=multi-user.target nomodeset"
		[[ ! -e /mnt/boot/EFI/Microsoft/Boot/bootmgfw.efi ]] ||
			printf '\n/Windows\n    protocol: efi\n    path: boot():/EFI/Microsoft/Boot/bootmgfw.efi\n'
	} >/mnt/boot/limine.conf
	mkdir -p /mnt/boot/EFI/sendaos
	[[ -e /mnt/boot/EFI/BOOT/BOOTX64.EFI ]] || install -D /mnt/usr/share/limine/BOOTX64.EFI /mnt/boot/EFI/BOOT/BOOTX64.EFI
	arch-chroot /mnt /usr/local/bin/senda-boot

	# Add it to the start-up list of the PC. Without it, most PCs still find EFI/BOOT
	esp=$(findmnt -no SOURCE /mnt/boot) parent=$(lsblk -dnpo PKNAME "$esp") number=$(lsblk -dno PARTN "$esp" | xargs)
	for entry in $(efibootmgr 2>/dev/null | sed -nE 's/^Boot([0-9A-F]{4})\*? SendaOS(\t.*)?$/\1/p'); do efibootmgr -q -b "$entry" -B || true; done
	efibootmgr -q -c -d "$parent" -p "$number" -L SendaOS -l '\EFI\sendaos\limine.efi' ||
		echo "The PC did not accept the new start-up entry. If it does not start, choose the disk in its boot menu"
}

install_sendaos() {
	local settings=/mnt/home/$user/.config/senda/settings
	git -c safe.directory='*' clone -q --no-hardlinks "$here" /mnt/var/tmp/sendaos
	git -C /mnt/var/tmp/sendaos remote set-url origin "$(git -c safe.directory='*' -C "$here" remote get-url origin)"
	arch-chroot /mnt /var/tmp/sendaos/setup.sh "$user"
	rm -rf /mnt/var/tmp/sendaos
	ln -sf ../run/systemd/resolve/stub-resolv.conf /mnt/etc/resolv.conf
	sed -i "s/^KEYBOARD_LAYOUT=.*/KEYBOARD_LAYOUT=\"$layout\"/; s/^KEYBOARD_VARIANT=.*/KEYBOARD_VARIANT=\"$variant\"/" "$settings"
}

install_all() {
	set -e
	[[ $disk = manual ]] || prepare_disk
	detect_graphics
	install_base
	configure_system
	install_sendaos
	install_boot
}

### Run the screens in order. Each one returns 0 to go on, 1 to go back and 2 when it does not apply
screens=(keyboard language zone computer user password disk manual encryption swap summary)
i=0 direction=1
while (( i < ${#screens[@]} )); do
	"screen_${screens[i]}"
	case $? in 0) direction=1 ;; 2) ;; *) direction=-1 ;; esac
	(( i += direction ))
	if (( i < 0 )); then
		dialog --backtitle "$title" --defaultno --yesno "\nLeave the installer?" 8 50 && leave
		i=0 direction=1
	fi
done

clear
(install_all) 2>&1 | tee "$log"
if (( PIPESTATUS[0] )); then
	die "the installation did not finish. The last lines above say why, and everything is in $log.
Run install.sh again to start over"
fi
install -m600 "$log" /mnt/var/log/sendaos-install.log
sync
if dialog --backtitle "$title" --title "SendaOS is installed" --yes-label Restart --no-label "Stay here" \
	--yesno "\nRemove the USB when the screen goes black.\n\nThe new system is still at /mnt if you want to look at it." 11 66; then
	swapoff -a; umount -R /mnt
	reboot
fi
clear
