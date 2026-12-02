#!/usr/bin/env bash
# Manage only Waybar's two configuration files. Never change the compositor,
# lock screen, idle daemon, or power management settings.
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
live="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
managed="$repo/config/waybar"
files=(config.jsonc style.css)

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }
check_source() {
  local dir=$1 name
  for name in "${files[@]}"; do
    [[ -f "$dir/$name" && ! -L "$dir/$name" ]] || fail "Missing or linked source: $dir/$name"
  done
}
check_destination() {
  local dir=$1 name
  [[ ! -L "$dir" ]] || fail "Refusing linked destination: $dir"
  for name in "${files[@]}"; do
    [[ ! -L "$dir/$name" ]] || fail "Refusing linked destination: $dir/$name"
    [[ ! -e "$dir/$name" || -f "$dir/$name" ]] || fail "Not a regular file: $dir/$name"
  done
}

case "${1:-}" in
  capture)
    [[ $# -le 2 ]] || fail 'Usage: waybar.sh capture [source-directory]'
    source_dir="${2:-$live/preview}"
    check_source "$source_dir"
    check_destination "$managed"
    mkdir -p -- "$managed"
    for name in "${files[@]}"; do
      install -m 0644 -- "$source_dir/$name" "$managed/$name"
    done
    printf 'Captured only config.jsonc and style.css in %s\n' "$managed"
    printf '%s\n' 'Review the files for private commands, paths and external includes before committing. No live settings or Git history changed.'
    ;;
  preview)
    [[ $# -eq 1 ]] || fail 'Usage: waybar.sh preview'
    check_source "$managed"
    command -v waybar >/dev/null || fail 'Waybar is not installed.'
    mapfile -t running < <(pgrep -x waybar || :)
    (( ${#running[@]} <= 1 )) || fail 'Multiple Waybar processes are running; preview aborted.'
    original=""
    candidate=""
    restore_bar() {
      if [[ -n "$candidate" ]]; then
        kill -TERM "$candidate" 2>/dev/null || :
        wait "$candidate" 2>/dev/null || :
        candidate=""
      fi
      if [[ -n "$original" ]]; then
        kill -USR1 "$original" 2>/dev/null || :
        original=""
      fi
    }
    trap restore_bar EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    if (( ${#running[@]} == 1 )); then
      # Default Waybar USR1 action toggles visibility, preserving the process.
      kill -USR1 "${running[0]}"
      original="${running[0]}"
    fi
    printf '%s\n' 'Preview running. Press Ctrl+C in this terminal to restore the previous bar.'
    waybar -c "$managed/config.jsonc" -s "$managed/style.css" &
    candidate=$!
    wait "$candidate"
    candidate=""
    ;;
  install)
    [[ $# -le 2 && ( $# -eq 1 || ${2:-} == --apply ) ]] || fail 'Usage: waybar.sh install [--apply]'
    check_source "$managed"
    check_destination "$live"
    [[ ! -e "$live/config" && ! -L "$live/config" ]] || fail "An extensionless Waybar config exists; review it before installing config.jsonc."
    for name in "${files[@]}"; do
      if [[ -f "$live/$name" ]]; then
        diff -u -- "$live/$name" "$managed/$name" || [[ $? -eq 1 ]]
      else
        printf 'New file: %s\n' "$live/$name"
      fi
    done
    if [[ ${2:-} != --apply ]]; then
      printf '%s\n' 'Dry run only. Add --apply to install after reviewing the changes.'
      exit 0
    fi
    state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
    mkdir -p -- "$state" "$live"
    backup=$(mktemp -d "$state/waybar.XXXXXX")
    stage=$(mktemp -d "$live/.dotfiles-stage.XXXXXX")
    changed=()
    cleanup() {
      status=$?
      if (( status != 0 )); then
        printf 'Installation failed; restoring changed files from %s\n' "$backup" >&2
        for name in "${changed[@]}"; do
          if [[ -f "$backup/$name" ]]; then
            cp -a -- "$backup/$name" "$live/$name" || printf 'Restore failed: %s\n' "$name" >&2
          else
            rm -f -- "$live/$name" || printf 'Restore failed: %s\n' "$name" >&2
          fi
        done
      fi
      rm -f -- "$stage/config.jsonc" "$stage/style.css"
      rmdir -- "$stage"
    }
    trap cleanup EXIT
    for name in "${files[@]}"; do
      if [[ -f "$live/$name" ]]; then cp -a -- "$live/$name" "$backup/$name"; fi
      install -m 0644 -- "$managed/$name" "$stage/$name"
    done
    for name in "${files[@]}"; do
      mv -fT -- "$stage/$name" "$live/$name"
      changed+=("$name")
    done
    printf 'Installed Waybar files. Backup directory: %s\n' "$backup"
    printf '%s\n' 'Waybar was not restarted. Test or reload it separately after confirming its startup command.'
    ;;
  *)
    printf '%s\n' 'Usage: bash scripts/waybar.sh capture [source-directory]' '       bash scripts/waybar.sh preview' '       bash scripts/waybar.sh install [--apply]'
    exit 2
    ;;
esac
