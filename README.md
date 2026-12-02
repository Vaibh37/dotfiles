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

### Waybar

Run these from the repository root on the Arch laptop:

```sh
bash scripts/waybar.sh capture
git status --short
```

This copies only the existing preview's `config.jsonc` and `style.css` into `config/waybar/`. Logs and other preview artifacts are excluded. An optional source directory may be passed to capture a different version. Review the copied files for personal data, absolute paths and external includes before committing.

After the theme is reviewed:

```sh
bash scripts/waybar.sh install          # preview changes only
bash scripts/waybar.sh install --apply  # install, preserving a backup
```

The installer only writes the two Waybar files. It refuses linked destinations or a competing extensionless config. It does not restart Waybar, edit Hyprland startup bindings or touch Hyprlock, Hypridle, lid-close behavior, or system power configuration. The actual desktop launch and theme must be tested on the laptop.

Other components are not yet imported. Never overwrite a live configuration without a backup.

The current laptop is dual-booted. Do not boot Windows while Arch is hibernated.
