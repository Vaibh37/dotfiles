#!/usr/bin/env bash
# Read-only report. No file contents, authentication data or environment dump.
set -euo pipefail
config="${XDG_CONFIG_HOME:-$HOME/.config}"
printf '%s\n' '=== Kernel ==='
uname -r
printf '\n%s\n' '=== Desktop packages ==='
for package in hyprland hypridle hyprlock hyprpaper waybar kitty rofi rofi-wayland dunst thunar quickshell pipewire wireplumber grim slurp cliphist hyprpolkitagent playerctl brightnessctl; do
  pacman -Q "$package" 2>/dev/null || :
done
printf '\n%s\n' '=== Running components ==='
for name in Hyprland hypridle hyprlock hyprpaper waybar dunst quickshell; do
  if pgrep -x "$name" >/dev/null 2>&1; then printf '%s\n' "$name"; fi
done
printf '\n%s\n' '=== Configuration paths ==='
for name in hypr waybar kitty rofi dunst quickshell; do
  if [[ -d "$config/$name" ]]; then
    find "$config/$name" -maxdepth 3 \( -type f -o -type l \) -printf '%P\n' | sort | sed "s|^|$name/|"
  fi
done
printf '\n%s\n' '=== Shell configuration paths ==='
for name in .bashrc .zshrc .profile .config/fish/config.fish .config/starship.toml; do
  [[ ! -e "$HOME/$name" ]] || printf '%s\n' "$name"
done
printf '\n%s\n' '=== Hyprland configuration errors ==='
if command -v hyprctl >/dev/null 2>&1; then
  hyprctl configerrors || :
fi
