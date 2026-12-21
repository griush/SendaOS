# SendaOS

A minimal operating system based on Arch Linux.

No bloat and no built-in AI: just the essentials, like a terminal (foot), a text editor (vis), a file manager (Thunar) and a browser (Brave Origin).
Everything comes configured, so the desktop, sound, Wi-Fi and Bluetooth work out of the box.

## Install

The installer runs from the official Arch Linux USB:

1. Download the ISO from [archlinux.org/download](https://archlinux.org/download) and write it to a USB stick.
2. Start the computer from the USB, in UEFI mode with Secure Boot turned off.
3. Connect to the internet: a cable works right away, for Wi-Fi use `iwctl`.
4. Run:

```bash
pacman -Sy git
git clone --branch v0.2.0 https://github.com/griush/SendaOS
./SendaOS/install.sh
```
