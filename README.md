# Robin V1 · Arch Linux dotfiles

Personal barless Hyprland desktop: Robin artwork, a summon-only Pocket dashboard, AER launcher and clipboard, Moji emoji/GIF picker, native compositor motion, Kitty, and Gargantua login.

**Status:** customized desktop finished on December 3, 2026; live configuration capture pending. This is the V1 preparation branch, not a ready-to-run reinstall script.

- [Complete component inventory and recovery notes](docs/ROBIN-V1.md)
- [Read-only desktop capture tool](scripts/capture-robin-v1.py)
- [Earlier preview branch](https://github.com/Vaibh37/dotfiles/tree/robin-summon-preview)

## Archive the working laptop

Run from a local checkout of the `robin-v1` branch as the regular desktop user:

```sh
python3 scripts/capture-robin-v1.py --stage "$PWD"
```

The utility saves a private recovery archive and a SHA-256 checksum under `~/Robin-backups/`, inventories installed packages and live session state, and creates a review-only `v1/` source tree in the checkout. It never modifies the running desktop or commits/pushes files. Review all candidates before publishing any of them, particularly scripts and settings that may contain personal information. Do not commit the raw private archive, notes, clipboard history or credentials.

Earlier Waybar and dashboard experiments are retained for historical reference; don't run their installers over the finished V1 system. Keep machine-specific boot, power, NVIDIA, login and authentication changes separate. The laptop is dual-booted: do not boot Windows while Arch is hibernated.
