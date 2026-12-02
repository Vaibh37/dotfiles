# Dotfiles

Personal Arch Linux / Hyprland desktop configuration.

> Status: Nightline Waybar theme available for preview. The rest of the live desktop configuration is not yet imported.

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

**Nightline** — a compact, graphite-and-violet status bar with line accents, media controls and understated system metrics. [Design mockup](docs/waybar-preview.svg) (illustrative, not a live screenshot).

From the repository root on the Arch laptop:

```sh
bash scripts/waybar.sh preview
```

This temporarily toggles the existing Waybar's visibility using its default USR1 action, starts Nightline with explicit configuration paths, and restores the original when you exit with Ctrl+C. It changes no desktop configuration files. The laptop must have Waybar, Rofi, the existing Nerd Font, and PipeWire/WirePlumber for the mute shortcut. The live rendering still requires verification.

To intentionally replace the repository theme with an existing local configuration, use `bash scripts/waybar.sh capture [source-directory]` instead. This copies only `config.jsonc` and `style.css`; review the diff and private paths before committing.

After the theme is reviewed:

```sh
bash scripts/waybar.sh install          # preview changes only
bash scripts/waybar.sh install --apply  # install, preserving a backup
```

The installer only writes the two Waybar files. It refuses linked destinations or a competing extensionless config. It does not restart Waybar, edit Hyprland startup bindings or touch Hyprlock, Hypridle, lid-close behavior, or system power configuration. The actual desktop launch and theme must be tested on the laptop.

Other components are not yet imported. Never overwrite a live configuration without a backup.

The current laptop is dual-booted. Do not boot Windows while Arch is hibernated.
