#!/usr/bin/env bash
set -euo pipefail
target="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/aer"
bin="$HOME/.local/bin/aer"
if [[ -f "$target/.aer-install" && ! -L "$target" ]]; then
  if [[ -x "$bin" && ! -L "$bin" ]] && grep -q 'AER requires Quickshell' "$bin"; then "$bin" --stop || true; fi
  backup="$target.uninstalled-$(date +%Y%m%d-%H%M%S)-$$"
  mv -- "$target" "$backup"
  echo "AER configuration preserved at $backup"
fi
if [[ -f "$bin" && ! -L "$bin" ]] && grep -q 'AER requires Quickshell' "$bin"; then rm -- "$bin"; fi
echo 'Remove your optional AER keybind if you added one. No other configuration changed.'
