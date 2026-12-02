# Robin — summon-only shell preview

An original Quickshell prototype, not a full Ambxst installation. It is hidden at rest and only appears on an explicit IPC call; the center is inspired by the selected expandable dashboard reference.

## Try it

From the repository root, run:

    bash scripts/robin-summon.sh

Run the same command to toggle it again. Escape or a click outside the panel dismisses it. Click Navigate or System to reveal their panels; the center opens by default. To summon a specific panel:

    bash scripts/robin-summon.sh navigation
    bash scripts/robin-summon.sh system

Stop only this preview:

    bash scripts/robin-summon.sh quit

Diagnostics: `bash scripts/robin-summon.sh status` and `~/.cache/robin-summon-preview/preview.log`. Set `XDG_CACHE_HOME` if desired, or run `bash scripts/robin-summon.sh foreground` to see live logs.

Requires Quickshell 0.3.2 with Hyprland and MPRIS integration, Python 3, and a running Hyprland session. The optional launcher uses Vicinae if installed, otherwise Rofi. Audio uses WirePlumber's wpctl; absent data is shown as unavailable. Media works with an active MPRIS player.

## Scope and safety

No installation into ~/.config, no autostart or keybinding edits, no Waybar replacement, notification-server registration, Hyprlock, Hypridle, suspend or power-management changes. It reserves no screen space. The original Waybar remains available while testing. The preview intentionally dims the desktop and takes keyboard focus only while summoned; hide or quit releases it. The eventual summon hotkey will be reviewed separately to avoid binding conflicts.

Navigation switches existing or numbered Hyprland workspaces; media and volume buttons act only on clicks. System readings are read-only and sampled only while the shell is up. No NVIDIA polling (to avoid waking a sleeping GPU), mock metrics, or notification daemon takeover.

The QML needs live testing on the target laptop. Static review and helper/script checks do not establish actual rendering or compositor behavior.
