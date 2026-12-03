# Robin V1 · Arch Linux dotfiles

Personal barless Hyprland desktop: Robin artwork, a summon-only Pocket dashboard, AER launcher and clipboard, Moji emoji/GIF picker, native compositor motion, Kitty, and Gargantua login.

**Status:** Robin V1 captured on December 3, 2026. The 149-file source snapshot and package inventories are versioned in [`v1/`](v1/), at capture commit [`2530711`](https://github.com/Vaibh37/dotfiles/commit/253071180bb8adac4c16dab14ff94c53c83b8bec). This is a reviewed source archive, not a ready-to-run reinstall script.

The separate private local recovery archive contains selected assets, compiled Moji binary, system configuration, and other non-Git files. The capture reported no missing expected paths, with 65 symlink-target warnings and one nonzero diagnostic command pending local review. Do not assume a complete disaster recovery until those are checked and an independent backup is secured.

- [Complete component inventory and recovery notes](docs/ROBIN-V1.md)
- [Read-only desktop capture tool](scripts/capture-robin-v1.py)
- [Earlier preview branch](https://github.com/Vaibh37/dotfiles/tree/robin-summon-preview)

## Archive the working laptop

Run from a local checkout of the `robin-v1` branch as the regular desktop user:

```sh
python3 scripts/capture-robin-v1.py
```

The utility saves a private recovery archive and a SHA-256 checksum under `~/Robin-backups/`, inventories installed packages and live session state, and produces a review-only source candidate alongside the archive. The optional `--stage` flag refuses to overwrite the existing `v1/` directory. It never modifies the running desktop or commits/pushes files. Review all candidates before publishing any of them, particularly scripts and settings that may contain personal information. Do not commit the raw private archive, notes, clipboard history or credentials.

Earlier Waybar and dashboard experiments are retained for historical reference; don't run their installers over the finished V1 system. Keep machine-specific boot, power, NVIDIA, login and authentication changes separate. The laptop is dual-booted: do not boot Windows while Arch is hibernated.
