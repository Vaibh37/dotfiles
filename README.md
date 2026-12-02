# Dotfiles

Personal Arch Linux / Hyprland desktop configuration.

> Status: bootstrapping from the existing working desktop. The live configurations are not yet imported.

## Desktop

- Arch Linux with the LTS kernel
- Hyprland (Lua configuration)
- Waybar, Kitty, Rofi, Thunar, Dunst, Hyprpaper
- Hyprlock and Hypridle
- PipeWire / WirePlumber
- Grim, Slurp and Cliphist

## Principles

- Keep the working desktop and existing bindings intact.
- Use a consistent visual language and maintainable configuration.
- Import and review user-space configuration before applying changes.
- Keep credentials, browser profiles, caches, histories and personal data out of Git.
- Keep machine-specific boot, NVIDIA, storage and hibernation settings separate from user-space dotfiles. Do not install or modify them automatically.

## Inventory

`bash scripts/doctor.sh` reports installed desktop packages, relevant processes, and configuration file paths without reading their contents or changing the system.

## Installation

An installer will be added after the live configuration is imported and verified. Until then, this repository is not a replacement for the working desktop. Never overwrite a live configuration without a backup.

The current laptop is dual-booted. Do not boot Windows while Arch is hibernated.
