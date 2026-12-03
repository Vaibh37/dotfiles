# Robin V1 — Arch Linux, December 2026

**Release status:** customization and live source capture completed December 3, 2026. Commit `253071180bb8adac4c16dab14ff94c53c83b8bec` contains 149 files in `v1/` (144 source candidates, four package inventories, and the candidate README). The separate local capture reported 725 entries, 821 archive members, no missing expected paths, 65 symlink-target warnings and one diagnostic command exit 1; recovery verification remains pending. This branch preserves earlier preview history; the tool does not reinstall experimental configurations.

## Implemented desktop inventory

| Area | Final/retained setup |
| --- | --- |
| Compositor | Hyprland Lua configuration, originally 0.57.2; native workspace/app animations and native Alt+Tab. Barless desktop, no persistent Waybar. |
| Launcher | AER, Win+R / Win+Space. Blue-glass Robin artwork, launch pulse, smart ranking/context suggestions, workflows (`!`), quick notes (`;`). |
| Dashboard | Pocket, Win+D, summon-only capsule and smooth repeatable expansion, click-outside dismissal, page transitions, live media spectrum, CPU/RAM/storage telemetry, NVIDIA RTX GPU graphs and VRAM/temp/power. Upstream Pocket Dots with local patches. |
| Clipboard | AER clipboard, Win+Shift+V. Clipboard history is personal data; it is not exported intentionally. |
| Emoji/GIF | Robin Moji, Win+period, Carmenta-based picker with AER-style motion and context-aware aliases. The user-provided installation log confirmed Complete v14 with four passing unit tests; later context-upgrade installers were located, but their exact current installation status was not established by the capture. |
| Screenshots | Print and Shift+Print copy PNG with grim, slurp and wl-clipboard. Satty shortcut/installation was changed during customization; check the live binding and executable rather than applying a new one. |
| OSD | Robin Pulse for volume/brightness using Quickshell. |
| File manager | Luciole, Win+E, default directory handler; portal settings are captured if present. |
| Terminal | Kitty lavender/navy Robin flower artwork, prompt/autocomplete integration, cursor animation, tabs/splits/workspaces. |
| Theme | Orchis-Purple-Dark GTK 3/4, dark preference, Robin wallpaper. |
| Login | Gargantua password-only SDDM theme; existing Hyprland session. |
| Lock | Tested Robin Hyprlock/Hypridle configuration, Win+L; lid lock-only policy. Leave power and authentication untouched. |
| Notifications | Dunst and existing notification integration; preserve live files instead of guessing the final panel implementation. |
| Development | VS Code, Recordly, Python/uv, Node/npm, Rust/Cargo, Docker Compose/buildx, GitHub CLI and Codex CLI. Robin ML virtual environment with CUDA-enabled PyTorch was verified earlier. Capture current package manifests instead of pinning guessed versions. |

Earlier state included 61 active bindings without duplicate conflicts, no failed services, no Hyprland errors. Those were point-in-time checks; the capture reports fresh values.

## Capture on the actual Arch laptop

Run as the regular desktop user, with Hyprland running:

```sh
python3 scripts/capture-robin-v1.py
```

For the original capture only, before `v1/` existed, the following command prepared a review-only copy in the branch checkout:

```sh
python3 scripts/capture-robin-v1.py --stage "$PWD"
```

For subsequent captures, run without `--stage`; the committed `v1/` is deliberately protected from replacement.

The command creates `~/Robin-backups/V1-.../` with a private archive, SHA-256 checksum, readable payload, package manifests, fresh session diagnostics, file hashes, missing-path and skipped-file reports, and a conservative source-only candidate. With `--stage`, it also creates `v1/` in the checkout, refusing to overwrite an existing tree. It does **not** run sudo, install packages, change configurations, start/stop services, or add/commit/push files in Git.

The local private snapshot includes selected user files, explicit system configuration and SDDM theme when readable, artwork, the existing Moji binary, and retained custom installer scripts. The script reports missing or unreadable files; it is not a disk image. Files not included in the allowlist cannot be recovered from it. Private notes, clipboard history, browser profiles, SSH keys, package caches, credentials stores, personal query history, and general user data are not intentionally copied. Some user configuration or scripts may still contain embedded secrets or personal material, so do not share the raw snapshot. Permissions are private, but it is not encrypted.

The candidate filters common secrets and only copies selected text configuration files. **A pattern scan cannot guarantee that a file is safe to publish.** Review the candidate and the local capture report before committing, especially JSON settings, launcher scripts, hardcoded account names/paths, and third-party license obligations. Artwork, compiled binaries, original shell startup files, preview backups, system configuration and runtime diagnostics remain local. Some candidate configs reference these excluded assets; this is not yet a self-contained installer.

Read the report and check the checksum:

```sh
cd ~/Robin-backups/V1-<timestamp>
sha256sum -c SHA256SUMS
python3 -m json.tool capture-report.json | less
```

Review the Git candidate before any push. The repository is intended to stay private unless its owner decides otherwise. Store an additional copy of the private archive on separate trusted storage; a backup on the same SSD is not protection against drive failure.

## Recovery design

1. Verify the checksum and extract the trusted archive into a **new staging directory**, not directly into the home directory. Inspect symlinks and the manifest first.
2. Install the appropriate Arch packages for the new system; review explicit and foreign package lists instead of blindly reinstalling every dependency. Use the ML package inventory to recreate the environment, not a copied virtualenv.
3. Restore and test user configs and assets individually. Adjust home paths, monitor identifiers, actual package versions, and symlink targets for the target system. Pocket's current runtime is captured via explicit paths even when the live `current` directory is a symlink. A clean restoration may need the runtime layout rebuilt or symlink recreated.
4. Rebuild any Hyprland plugins against the installed compositor. The Moji binary is version/architecture dependent; the build scripts and upstream sources must be reviewed for a reproducible rebuild.
5. Handle SDDM, lockscreen, idle policy, NVIDIA module parameters and suspend settings separately with explicit user approval. Do not blindly restore machine-specific /etc settings onto a different system.
6. Validate `hyprctl configerrors`, bindings, session startup, Quickshell components, and login/lock behavior before declaring recovery complete.

## Known compatibility concern

Earlier Quickshell 0.3.2 builds reported Qt 6.12.0 at compile time versus installed Qt 6.12.1. No final successful ABI-aligned rebuild was verified in the available conversation history. Check the current versions and startup logs after capture. Do not perform an unrelated partial upgrade or change the working system merely to archive it.

## Not part of V1

Waybar previews, rejected Ambxst/Prism and SDDM concepts, removed Silk Switch overlay, and skipped cursor/icon theme changes are not the intended final desktop. Existing earlier repository files serve as history, not instructions to reinstall the experiments.
