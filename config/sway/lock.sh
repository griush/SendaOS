#!/bin/sh
# Lock the screen. Your own ~/.config/swaylock/config replaces the SendaOS one
[ -e ~/.config/swaylock/config ] && exec swaylock -f
exec swaylock -f -C ~/.local/share/senda/swaylock/config
