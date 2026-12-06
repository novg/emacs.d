#!/usr/bin/env bash
# Restore a complete package snapshot with Emacs stopped (Linux).
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: bash restore-packages.sh SNAPSHOT PACKAGE-DIR" >&2; exit 2; }
snapshot=$(realpath -- "$1")
target=$(realpath -m -- "$2")
[[ -d "$snapshot/packages" && ! -L "$snapshot/packages" && -f "$snapshot/package-root" ]] || { echo "Incomplete snapshot" >&2; exit 1; }
[[ "$(cat -- "$snapshot/package-root")" == "$target" && "$target" != / && "$target" != "$HOME" && -d "$target" && ! -L "$2" ]] || { echo "Snapshot target mismatch or unsafe target" >&2; exit 1; }
case "$snapshot/" in "$target/"*) echo "Snapshot is inside target" >&2; exit 1;; esac
command -v pgrep >/dev/null
if pgrep -u "$(id -u)" -x 'emacs|emacs-.*|emacs[0-9].*' >/dev/null; then
    echo "Close all Emacs processes (including daemon) first." >&2; exit 1
fi
printf 'Restore %s to %s? Type RESTORE: ' "$snapshot" "$target"
read -r answer
[[ "$answer" == RESTORE ]] || exit 1
parent=$(dirname -- "$target")
stage=$(mktemp -d -- "$parent/.package-restore.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp -a -- "$snapshot/packages" "$stage/packages"
old="$target.before-restore-$(date +%Y%m%d-%H%M%S)-$$"
[[ ! -e "$old" ]] || exit 1
# Recheck immediately before the swap; user must not launch Emacs concurrently.
if pgrep -u "$(id -u)" -x 'emacs|emacs-.*|emacs[0-9].*' >/dev/null; then
    echo "Emacs is running; aborting." >&2; exit 1
fi
mv -T -- "$target" "$old"
if ! mv -T -- "$stage/packages" "$target"; then
    mv -T -- "$old" "$target"
    exit 1
fi
printf 'Restored: %s\nPrevious tree retained: %s\n' "$target" "$old"
printf 'Start Emacs only after the restore has finished.\n'
