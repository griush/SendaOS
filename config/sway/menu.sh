#!/bin/sh
# App launcher. Your own ~/.config/wofi/config or style.css replace the SendaOS ones
for f in config style.css; do
    [ -e ~/.config/wofi/$f ] && file=~/.config/wofi/$f || file=~/.local/share/senda/wofi/$f
    [ $f = config ] && set -- -c "$file" || set -- "$@" -s "$file"
done
exec wofi --show drun "$@"
