#!/usr/bin/env bash
case "${1:-}" in
  battery)
    for f in /sys/class/power_supply/BAT*/capacity; do
      [[ -r "$f" ]] || continue
      printf 'BATTERY  %s%%\n' "$(cat "$f")"
      exit 0
    done
    printf 'ON AC\n';;
  title|artist)
    if [[ "$1" == title ]]; then fallback='Nothing playing'; else fallback='Your media appears here'; fi
    value=$(playerctl metadata "$1" 2>/dev/null) || value="$fallback"
    [[ -n "$value" ]] || value="$fallback"
    printf '%s\n' "$value" | head -n 1 | cut -c1-29 | sed 's/\&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g';;
  *) exit 1;;
esac
