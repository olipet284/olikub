#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/empty"

cat > "$tmp/bin/opencode" <<'MOCK'
#!/bin/bash
exit 0
MOCK
chmod +x "$tmp/bin/opencode"

run() {
  HOME="$1" OLIKUB_OPENCODE_THEME="$2" PATH="$3" \
    /bin/bash -c 'source "$1/themes/set-opencode-theme.sh"' _ "$root"
}

config() {
  printf '%s/.config/opencode/cli.json' "$1"
}

theme_name() {
  python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["theme"]["name"])' "$1"
}

# OpenCode absent: nothing is written.
mkdir -p "$tmp/noopencode"
run "$tmp/noopencode" tokyonight "$tmp/empty"
[[ ! -e "$(config "$tmp/noopencode")" ]]

# Fresh setup writes cli.json with only the theme, at mode 600.
mkdir -p "$tmp/fresh"
run "$tmp/fresh" tokyonight "$tmp/bin:/usr/bin:/bin"
[[ "$(theme_name "$(config "$tmp/fresh")")" == tokyonight ]]
[[ "$(stat -c '%a' "$(config "$tmp/fresh")")" == 600 ]]

# The rest of the config survives: plugins, keybinds, the picked mode, and the
# file mode.
mkdir -p "$tmp/merge/.config/opencode"
cat > "$(config "$tmp/merge")" <<'JSON'
{
  "plugins": ["./herdr-opencode"],
  "theme": {
    "name": "catppuccin",
    "mode": "dark"
  },
  "keybinds": {
    "app.exit": "ctrl+c"
  }
}
JSON
chmod 600 "$(config "$tmp/merge")"
run "$tmp/merge" rosepine "$tmp/bin:/usr/bin:/bin"
[[ "$(theme_name "$(config "$tmp/merge")")" == rosepine ]]
grep -F '"./herdr-opencode"' "$(config "$tmp/merge")" >/dev/null
grep -F '"app.exit": "ctrl+c"' "$(config "$tmp/merge")" >/dev/null
grep -F '"mode": "dark"' "$(config "$tmp/merge")" >/dev/null
[[ "$(stat -c '%a' "$(config "$tmp/merge")")" == 600 ]]

# A config symlinked out of a dotfiles repository stays linked.
mkdir -p "$tmp/link/.config/opencode" "$tmp/dotfiles/opencode"
printf '%s\n' '{}' > "$tmp/dotfiles/opencode/cli.json"
ln -s "$tmp/dotfiles/opencode/cli.json" "$(config "$tmp/link")"
run "$tmp/link" nord "$tmp/bin:/usr/bin:/bin"
[[ -L "$(config "$tmp/link")" ]]
[[ "$(readlink "$(config "$tmp/link")")" == "$tmp/dotfiles/opencode/cli.json" ]]
[[ "$(theme_name "$tmp/dotfiles/opencode/cli.json")" == nord ]]

# An unreadable config is left alone rather than clobbered.
mkdir -p "$tmp/invalid/.config/opencode"
printf '%s\n' '{ not json' > "$(config "$tmp/invalid")"
if run "$tmp/invalid" nord "$tmp/bin:/usr/bin:/bin"; then
  printf 'invalid config should fail\n' >&2
  exit 1
fi
grep -Fx '{ not json' "$(config "$tmp/invalid")" >/dev/null

# theme.sh reaches OpenCode through the per-theme hook.
fixture="$tmp/fixture"
mkdir -p "$fixture/themes/tokyo-night" "$fixture/bin/olikub-sub"
cp "$root/themes/set-opencode-theme.sh" "$fixture/themes/"
cp "$root/themes/tokyo-night/opencode.sh" "$fixture/themes/tokyo-night/"
for asset in alacritty.toml zellij.kdl neovim.lua ghostty.sh herdr.sh gnome.sh tophat.sh vscode.sh obsidian.sh; do
  : > "$fixture/themes/tokyo-night/$asset"
done
: > "$fixture/bin/olikub-sub/menu.sh"
cat > "$tmp/bin/gum" <<'MOCK'
#!/bin/bash
printf '%s\n' 'Tokyo Night'
MOCK
chmod +x "$tmp/bin/gum"

home="$tmp/switch"
mkdir -p "$home/.config/alacritty" "$home/.config/zellij/themes" "$home/.config/opencode"
: > "$home/.config/zellij/config.kdl"
HOME="$home" OLIKUB_PATH="$fixture" PATH="$tmp/bin:/usr/bin:/bin" \
  bash "$root/bin/olikub-sub/theme.sh"
[[ "$(theme_name "$home/.config/opencode/cli.json")" == tokyonight ]]

# Every theme ships a hook that names an OpenCode built-in (or the "system"
# theme, used as the fallback for themes OpenCode does not ship).
builtin_themes='aura ayu carbonfox catppuccin catppuccin-frappe catppuccin-macchiato cobalt2
cursor dracula everforest flexoki github gruvbox kanagawa lucent-orng material matrix mercury
monokai nightowl nord one-dark opencode opencode-classic orng osaka-jade palenight rosepine
solarized synthwave84 system tokyonight vercel vesper zenburn'
themes=0
for directory in "$root"/themes/*/; do
  [[ -f "$directory/theme.conf" ]] || continue
  theme=$(basename "$directory")
  hook="$directory/opencode.sh"
  [[ -f "$hook" ]] || {
    printf 'missing %s\n' "$hook" >&2
    exit 1
  }
  name=$(sed -n 's/^OLIKUB_OPENCODE_THEME="\(.*\)"$/\1/p' "$hook")
  [[ -n "$name" ]] || {
    printf 'no OLIKUB_OPENCODE_THEME in %s\n' "$hook" >&2
    exit 1
  }
  case " ${builtin_themes//$'\n'/ } " in
    *" $name "*) ;;
    *)
      printf 'theme %s names an unknown OpenCode theme: %s\n' "$theme" "$name" >&2
      exit 1
      ;;
  esac
  themes=$((themes + 1))
done
[[ "$themes" -eq 10 ]]

echo 'OpenCode theme checks passed.'
