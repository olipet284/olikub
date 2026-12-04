#!/bin/bash

# OpenCode 2 keeps its terminal theme in the global CLI config, cli.json, under
# `theme.name`. Olikub owns only that key: the rest of the file (plugins,
# keybinds, and anything the user or another tool put there) is left alone.
# OpenCode ships a theme for most Olikub themes; a theme without a matching
# built-in falls back to "system", which follows the terminal palette Olikub
# sets.
#
# The per-theme hook sets OLIKUB_OPENCODE_THEME and sources this file.

if ! command -v opencode >/dev/null 2>&1; then
  return 0
fi

[[ -n ${OLIKUB_OPENCODE_THEME:-} ]] || {
  printf 'OLIKUB_OPENCODE_THEME is not set\n' >&2
  return 1
}

OPENCODE_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
OPENCODE_CLI_CONFIG="$OPENCODE_CONFIG_DIR/cli.json"

mkdir -p "$OPENCODE_CONFIG_DIR" || {
  printf 'Cannot create %s\n' "$OPENCODE_CONFIG_DIR" >&2
  return 1
}

# cli.json is strict JSON, so merge it as JSON rather than with a line edit.
# python3 is part of the Ubuntu base Olikub targets.
if ! python3 - "$OPENCODE_CLI_CONFIG" "$OLIKUB_OPENCODE_THEME" <<'PY'
import json, os, sys, tempfile

path, name = sys.argv[1], sys.argv[2]

try:
    with open(path, encoding="utf-8") as handle:
        config = json.load(handle)
except FileNotFoundError:
    config = {}
except (OSError, ValueError) as error:
    print(f"opencode: cannot read {path}: {error}", file=sys.stderr)
    sys.exit(1)

if not isinstance(config, dict):
    print(f"opencode: {path} is not a JSON object", file=sys.stderr)
    sys.exit(1)

theme = config.get("theme")
if not isinstance(theme, dict):
    theme = {}
theme["name"] = name
config["theme"] = theme

# Write through a symlink so a config linked out of a dotfiles repository stays
# linked, and keep the file's mode.
target = os.path.realpath(path) if os.path.islink(path) else path
directory = os.path.dirname(target) or "."
mode = os.stat(target).st_mode & 0o777 if os.path.exists(target) else 0o600

handle, temporary = tempfile.mkstemp(dir=directory, prefix=".cli.json.")
try:
    with os.fdopen(handle, "w", encoding="utf-8") as stream:
        json.dump(config, stream, indent=2)
        stream.write("\n")
    os.chmod(temporary, mode)
    os.replace(temporary, target)
except BaseException:
    os.unlink(temporary)
    raise
PY
then
  printf 'Cannot update %s\n' "$OPENCODE_CLI_CONFIG" >&2
  return 1
fi
