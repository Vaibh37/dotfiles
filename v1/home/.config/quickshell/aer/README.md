# AER · v0.2.0

A native, standalone launcher for Arch Linux + Hyprland, built in QML with Quickshell. Original light-blue Aurora design. No Electron, no browser, no network access, no changes to your status bar or system services.

## Install and test

1. If Quickshell is not installed, run `sudo pacman -S --needed quickshell` (on a normally up-to-date Arch installation). The official package provides Qt 6 and SVG support. Targeted version: Quickshell 0.3.2; earlier compatible versions may also work.
2. From this source folder, run `bash install.sh`. Or run the downloadable self-contained `AER-v0.2-Install.sh` with `bash`. It starts a preview in your current Wayland session; `--install-only` skips that.
3. Press Escape to dismiss. Run `~/.local/bin/aer` to toggle or `~/.local/bin/aer show` to open. `~/.local/bin/aer --stop` stops only AER.

The first launch starts a single resident Quickshell process; subsequent launches use its dedicated IPC target. It keeps the desktop-entry index in memory. No video or ambient animation runs while hidden. It uses the focused Hyprland monitor, and does not reserve desktop space. Nothing is added to autostart automatically.

### Optional keyboard shortcut

Try the launcher first. Check existing `hyprctl binds` for a conflicting Super+Space shortcut. Add only the appropriate binding to your existing config (or replace only your old launcher binding).

For **Hyprland Lua** (`hyprland.lua`):

```lua
hl.bind("SUPER + SPACE", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/aer"))
```

Optional: scope animation and desktop blur rules to this launcher only. For the desktop background mode, blur needs to be enabled globally already:

```lua
hl.layer_rule({ match = { namespace = "^aer-launcher$" }, no_anim = true, blur = true, ignore_alpha = 0.01 })
```

For legacy **hyprland.conf**:

```ini
bind = SUPER, SPACE, exec, ~/.local/bin/aer
```

For Hyprland 0.54-style legacy layer rules (check your version's wiki):

```ini
layerrule = no_anim on, match:namespace ^aer-launcher$
layerrule = blur on, match:namespace ^aer-launcher$
layerrule = ignore_alpha 0.01, match:namespace ^aer-launcher$
```

Reload with `hyprctl reload`; inspect `hyprctl configerrors` if you added rules. Actual backdrop blur is compositor-managed; the default Aurora art is rendered by QML and does not require a blur rule.

## Customize

Edit `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/aer/Settings.qml`.

| Property | What it changes |
|---|---|
| `backgroundMode` | `"aurora"`, `"desktop"`, `"image"`, `"video"` |
| `backgroundImage` | Absolute URL, e.g. `"file:///home/devvaibhav37/Pictures/wallpaper.jpg"` in image mode |
| `backgroundVideo` | Absolute URL to a local MP4/WebM; video mode only. Audio muted. Install optional `qt6-multimedia` if needed. |
| `backgroundDim` / `desktopDim` | Opacity, 0–1 |
| `accent`, `accentDeep`, `panel`, `text`, `muted`, `border` | Main palette; Qt uses `#AARRGGBB` for colors with alpha. |
| `openMs`, `closeMs`, `tileStaggerMs` | Motion duration in milliseconds. |
| `searchEffects`, `typingMs`, `caretMs`, `resultMs` | Animated glyphs, caret, search edge, and result reflow. Defaults: true, 220, 110, 330. |
| `ambientMotion`, `reducedMotion` | Slow background breathing; instant/reduced motion. |
| `panelWidth`, `panelHeight`, `maxColumns` | Expanded launcher dimensions and maximum grid columns. |
| `favorites` | Preferred app IDs or exact names, displayed first. |
| `terminalCommand` | Terminal prefix for desktop entries requesting a terminal. Example `["alacritty", "-e"]`. |

After editing, run `~/.local/bin/aer --restart` followed by `~/.local/bin/aer show`. Video mode uses the Aurora image as fallback if the Qt multimedia component is missing. On a 4 GB GPU, start with Aurora or desktop mode; high-resolution video has additional decode/render cost. Avoid large videos if suspend stability or memory usage is important.

Existing Settings.qml from v0.1 is preserved on upgrade. The new effects work with their defaults even if these four properties are absent. Add the optional properties inside the Settings.qml QtObject to customize them.

## Controls

- Type to see a smooth caret, newly typed Latin glyphs glide in, a luminous search pulse, and matching results rearrange. Native Unicode and IME editing remain supported without the glyph overlay.
- Type to fuzzy-search application name, ID, generic name, keywords, and metadata.
- Up/down: move by one row; left/right: select adjacent tiles when search is empty.
- Tab / Shift+Tab: next / previous result. With an active query, left/right remain normal text cursor keys.
- Enter: launch selected app. Click a tile to launch it. Escape or click outside to close.
- Mouse wheel: scroll. Actual installed entries and system icon theme are used; missing icons display their initial (never stretch).

AER launches only desktop entries selected by you. Queries are not executed as commands. Quickshell's `DesktopEntry.execute` limitations apply (it ignores field codes); terminal entries get the configured terminal prefix. Some unusual command lines or terminal-only apps may need a different `terminalCommand`.

## Troubleshoot / remove

- `~/.local/bin/aer --status`, `~/.local/bin/aer --stop`.
- For startup errors, stop AER then use `~/.local/bin/aer --foreground`. In another terminal, run `~/.local/bin/aer show` to open the running instance. Ctrl+C stops the foreground process.
- `bash ~/.config/quickshell/aer/uninstall.sh` (adjust for XDG_CONFIG_HOME). It stops AER, moves the AER config to a dated backup instead of deleting it, and removes only its own command. Remove the optional keybind/rule if you added it.
- Reinstalling backs up the prior AER config and preserves Settings.qml. The installer refuses to overwrite unmanaged paths.

## Verification

The actual LauncherView, Settings and video component were loaded by Qt 6.8.2 in an offscreen test environment. The UI was rendered, opening and closing sampled, fuzzy search, empty results and selection verified. `node tests/search.test.cjs` covers 12 search assertions. The installer and command use Bash syntax checks and simulated IPC tests. Full Quickshell/Hyprland layer-shell behavior and real app launching require the target Linux desktop and were not tested here. The preview uses sample apps and its local icon theme.

References: https://quickshell.org/docs/v0.3.2/types/Quickshell/DesktopEntries/ ; https://quickshell.org/docs/v0.3.2/types/Quickshell.Io/IpcHandler/ ; https://wiki.hypr.land/configuring/core/binds/ ; https://wiki.hypr.land/configuring/core/rules/layer-rules/
