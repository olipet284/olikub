#!/bin/bash

# Obsidian has no system-wide theme file. Olikub installs one theme named
# "Olikub" into every vault and points the vault at it.
#
# The theme is written into each vault's own `.obsidian/themes/Olikub/` rather
# than linked in from a shared directory: Obsidian only reloads a theme when a
# file changes inside the vault, so a theme linked in from outside the vault is
# never watched and a switch would not show until Obsidian restarted.
#
# The per-theme hook sets OLIKUB_OBSIDIAN_CSS and sources this file.

[[ -n ${OLIKUB_OBSIDIAN_CSS:-} ]] || {
  printf 'OLIKUB_OBSIDIAN_CSS is not set\n' >&2
  return 1
}

OBSIDIAN_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/obsidian"

# Only act when Obsidian has been used on this machine.
if [[ ! -d $OBSIDIAN_CONFIG_DIR ]] && ! command -v obsidian &>/dev/null; then
  return 0
fi

# Where an older Olikub kept the shared theme. A vault still linked to it is
# replaced with a real directory below.
OBSIDIAN_LEGACY_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/olikub/obsidian"

# Print every vault Olikub should theme: the vaults Obsidian has registered,
# plus any listed in ~/.config/olikub/obsidian-vaults.
olikub_obsidian_vaults() {
  local vault registry="${OBSIDIAN_CONFIG_DIR}/obsidian.json"
  local extra="${XDG_CONFIG_HOME:-$HOME/.config}/olikub/obsidian-vaults"
  declare -A seen=()

  if [[ -f $registry ]]; then
    while IFS= read -r vault; do
      [[ -n $vault && -z ${seen[$vault]:-} ]] || continue
      seen[$vault]=1
      printf '%s\n' "$vault"
    done < <(grep -o '"path"[[:space:]]*:[[:space:]]*"[^"]*"' "$registry" 2>/dev/null |
      sed -e 's/.*"path"[[:space:]]*:[[:space:]]*"//' -e 's/".*//')
  fi

  if [[ -f $extra ]]; then
    while IFS= read -r vault || [[ -n $vault ]]; do
      vault=${vault#"${vault%%[![:space:]]*}"}
      vault=${vault%"${vault##*[![:space:]]}"}
      [[ -n $vault && $vault != \#* ]] || continue
      vault=${vault/#\~/$HOME}
      [[ -z ${seen[$vault]:-} ]] || continue
      seen[$vault]=1
      printf '%s\n' "$vault"
    done <"$extra"
  fi
}

# Write the theme into a vault. A directory Olikub did not create is left
# alone; a directory Olikub linked in from its old shared location is replaced
# with a real one.
olikub_obsidian_theme() {
  local vault=$1 themes="$1/.obsidian/themes" dir="$1/.obsidian/themes/Olikub"

  mkdir -p "$themes" || return 1

  if [[ -L $dir ]]; then
    if [[ "$(readlink "$dir")" != "$OBSIDIAN_LEGACY_DIR" ]]; then
      printf 'Leaving existing theme in place: %s\n' "$dir" >&2
      return 0
    fi
    rm -f -- "$dir" || return 1
  elif [[ -e $dir ]]; then
    if ! grep -q '"author": "Olikub"' "$dir/manifest.json" 2>/dev/null; then
      printf 'Leaving existing theme in place: %s\n' "$dir" >&2
      return 0
    fi
  fi

  mkdir -p "$dir" || {
    printf 'Cannot create %s\n' "$dir" >&2
    return 1
  }

  cat >"$dir/manifest.json" <<'EOF'
{
  "name": "Olikub",
  "version": "1.0.0",
  "minAppVersion": "0.16.0",
  "description": "Automatically follows your current Olikub system theme",
  "author": "Olikub",
  "authorUrl": "https://github.com/olipet284/olikub"
}
EOF

  cp "$OLIKUB_OBSIDIAN_CSS" "$dir/theme.css" || {
    printf 'Cannot write %s\n' "$dir/theme.css" >&2
    return 1
  }
}

# Point a vault's appearance at the Olikub theme without disturbing its other
# settings. Skipped while Obsidian runs, since it would rewrite the file on
# exit.
olikub_obsidian_select() {
  local appearance="$1/.obsidian/appearance.json"

  if [[ -f $appearance ]]; then
    if grep -q '"cssTheme"' "$appearance"; then
      sed -i 's/"cssTheme"[[:space:]]*:[[:space:]]*"[^"]*"/"cssTheme": "Olikub"/' "$appearance"
    else
      sed -i '0,/{/s//{\n  "cssTheme": "Olikub",/' "$appearance"
    fi
  else
    printf '{\n  "cssTheme": "Olikub"\n}\n' >"$appearance"
  fi
}

olikub_obsidian_running() {
  command -v pgrep &>/dev/null && pgrep -x obsidian &>/dev/null
}

OBSIDIAN_RUNNING=false
olikub_obsidian_running && OBSIDIAN_RUNNING=true

OBSIDIAN_THEMED=0
while IFS= read -r vault; do
  [[ -d $vault/.obsidian ]] || continue
  olikub_obsidian_theme "$vault" || continue
  $OBSIDIAN_RUNNING || olikub_obsidian_select "$vault"
  OBSIDIAN_THEMED=$((OBSIDIAN_THEMED + 1))
done < <(olikub_obsidian_vaults)

if [[ $OBSIDIAN_THEMED -gt 0 && $OBSIDIAN_RUNNING == true ]]; then
  printf 'Obsidian is running; the theme is written but pick "Olikub" under Appearance > Themes if it is not selected.\n'
fi

unset -f olikub_obsidian_vaults olikub_obsidian_theme olikub_obsidian_select olikub_obsidian_running
