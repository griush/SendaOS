#!/bin/bash
# Installs or updates Brave Origin in /opt, from Brave's official GitHub releases.
# Runs as root, from setup.sh and "senda update". Nothing is unpacked before its
# signature and checksum are verified; if anything fails, the installed version stays.
set -euo pipefail
umask 022

here=$(dirname "$(readlink -f "$0")")
keys=$here/release-keys.asc        # from https://brave.com/signing-keys, "GitHub Checksums - Release Channel"
releases=https://github.com/brave/brave-browser/releases
app=/opt/brave-origin

die() { echo "brave: $*" >&2; exit 1; }
get() { curl -fL --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 "$@"; }

(( EUID == 0 )) || die "run this as root"

# 1. Newest version: GitHub redirects "latest" to .../tag/v1.2.3
version=$(get -sSI -o /dev/null -w '%{url_effective}' "$releases/latest") || die "could not reach GitHub"
version=${version##*/v}
[[ $version =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "did not understand the newest version: $version"
current=$(cat $app/SENDAOS_VERSION 2>/dev/null || true)
if [[ $version = "$current" ]]; then echo "Brave Origin $version is up to date"; exit 0; fi

# 2. Download
echo "Brave Origin: ${current:-not installed} -> $version"
tmp=$(mktemp -d /opt/.brave-origin.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
zip=brave-origin-$version-linux-amd64.zip
get -sS -o "$tmp/sum" "$releases/download/v$version/$zip.sha256" || die "there is no Brave Origin $version for Linux yet"
get -sS -o "$tmp/sum.asc" "$releases/download/v$version/$zip.sha256.asc" || die "the signature is missing"
get -# -o "$tmp/$zip" "$releases/download/v$version/$zip" || die "the download failed"

# 3. Verify: Brave signed the checksum, and the checksum is of this file
gpg --homedir "$tmp" --batch --quiet --dearmor -o "$tmp/keys.gpg" "$keys"
gpgv --keyring "$tmp/keys.gpg" "$tmp/sum.asc" "$tmp/sum" 2>"$tmp/log" ||
	{ cat "$tmp/log" >&2; die "WRONG SIGNATURE, not installing it"; }
read -r sum name <"$tmp/sum" || true      # the file has no newline at the end
[[ $name = "$zip" ]] || die "the checksum is for another file: $name"
echo "$sum  $tmp/$zip" | sha256sum --check --quiet || die "WRONG CHECKSUM, not installing it"

# 4. Unpack, then swap it in
mkdir "$tmp/new"
unzip -q "$tmp/$zip" -d "$tmp/new"
[[ -x $tmp/new/brave-origin && -x $tmp/new/brave ]] || die "the download has an unexpected layout"
rm -rf "$tmp/new/cron" "$tmp/new/apparmor.d"      # only for Debian and Ubuntu
echo "$version" >"$tmp/new/SENDAOS_VERSION"
chown -R root:root "$tmp/new"
[[ -e $app ]] && mv $app "$tmp/old"
mv "$tmp/new" $app

# 5. Command, menu entry and icons
mkdir -p /usr/local/bin
ln -sfn $app/brave-origin /usr/local/bin/brave-origin
install -Dm644 "$here/brave-origin.desktop" /usr/local/share/applications/brave-origin.desktop
for size in 16 24 32 48 64 128 256; do
	[[ -e $app/product_logo_$size.png ]] || continue
	install -Dm644 $app/product_logo_$size.png /usr/local/share/icons/hicolor/${size}x$size/apps/brave-origin.png
done
echo "Brave Origin $version installed"
[[ -z $current ]] || echo "If it is open, restart it"
