#!/bin/bash

if ! command -v ghostty &>/dev/null; then
  return 0
fi

# The user's ghostty config (`config`, `config.ghostty`, ...) stays untouched.
# Olikub owns only this file, which the user's config pulls in with:
#   config-file = ?olikub-theme-override.ghostty
GHOSTTY_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty"
GHOSTTY_THEME_CONFIG="$GHOSTTY_CONFIG_DIR/olikub-theme-override.ghostty"

mkdir -p "$GHOSTTY_CONFIG_DIR"
printf 'theme = %s\n' "$OLIKUB_GHOSTTY_THEME" > "$GHOSTTY_THEME_CONFIG"

# Ghostty does not watch its config, so ask the running instance to reload.
# Every window shares one process, so one reload updates them all. systemd
# signals the instance it manages (ReloadSignal=SIGUSR2); fall back to
# signalling a process that was started by hand.
systemctl --user reload app-com.mitchellh.ghostty.service >/dev/null 2>&1 ||
  pkill -SIGUSR2 -x ghostty >/dev/null 2>&1 || true
