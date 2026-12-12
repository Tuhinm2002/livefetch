#!/bin/sh
# livefetch installer / uninstaller (POSIX sh - run it from bash, zsh or fish)
#   ./install.sh              install to ~/.local/bin/livefetch
#   ./install.sh --uninstall  remove the command (keeps your logo)
#   ./install.sh --purge      remove the command AND ~/.config/livefetch

set -eu

BIN_DIR="$HOME/.local/bin"
CFG_DIR="$HOME/.config/livefetch"
TARGET="$BIN_DIR/livefetch"
HERE=$(cd "$(dirname "$0")" && pwd)
PATH_LINE='export PATH="$HOME/.local/bin:$PATH"'

say() { printf '%s\n' "$*"; }

case "${1:-}" in
  --uninstall|--purge)
    rm -f "$TARGET"
    say "Removed $TARGET"
    if [ "$1" = "--purge" ]; then rm -rf "$CFG_DIR"; say "Removed $CFG_DIR"; fi
    say "(PATH lines added to your shell config were left in place; they are harmless.)"
    exit 0 ;;
  ""|--install) ;;
  *) say "Usage: $0 [--uninstall|--purge]"; exit 1 ;;
esac

# --- requirements -----------------------------------------------------------
if ! command -v bash >/dev/null 2>&1; then
  say "Error: bash is required (the dashboard runs under bash even if you use fish/zsh)."; exit 1
fi
BASH_OK=$(bash -c 'echo $(( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 402 ))')
if [ "$BASH_OK" != "1" ]; then
  say "Error: bash 4.2 or newer is required. Found: $(bash --version | head -n 1)"; exit 1
fi
if [ "$(uname -s)" != "Linux" ]; then
  say "Warning: livefetch reads /proc and /sys, so it only works on Linux."
fi

# --- install ----------------------------------------------------------------
mkdir -p "$BIN_DIR" "$CFG_DIR"
cp "$HERE/livefetch-dash.sh" "$TARGET"
chmod 755 "$TARGET"
say "Installed:  $TARGET"
say "Logo dir:   $CFG_DIR   (put logo.txt here for a custom logo)"

# --- PATH setup (only if ~/.local/bin is not already on PATH) ----------------
case ":$PATH:" in
  *":$BIN_DIR:"*) say "PATH:       already contains $BIN_DIR"; ;;
  *)
    shell_name=$(basename "${SHELL:-sh}")
    case "$shell_name" in
      bash) rc="$HOME/.bashrc" ;;
      zsh)  rc="${ZDOTDIR:-$HOME}/.zshrc" ;;
      fish) rc="" ;;
      *)    rc="$HOME/.profile" ;;
    esac
    if [ "$shell_name" = "fish" ]; then
      if command -v fish >/dev/null 2>&1; then
        fish -c 'fish_add_path -U $HOME/.local/bin'
        say "PATH:       added with fish_add_path (permanent)"
      fi
    else
      touch "$rc"
      if ! grep -qF "$PATH_LINE" "$rc" 2>/dev/null; then
        printf '\n# added by livefetch installer\n%s\n' "$PATH_LINE" >> "$rc"
      fi
      say "PATH:       added to $rc"
    fi
    say ""
    say "Open a NEW terminal (or run the line below) so the PATH change applies:"
    case "$shell_name" in
      fish) say "  fish_add_path \$HOME/.local/bin" ;;
      *)    say "  $PATH_LINE" ;;
    esac
    ;;
esac

say ""
say "Done. Start it with:  livefetch"
