#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/running-bin" "$tmp/restricted"

# Obsidian not running by default; a second bin dir reports it running.
cat > "$tmp/bin/pgrep" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
cat > "$tmp/running-bin/pgrep" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
chmod +x "$tmp/bin/pgrep" "$tmp/running-bin/pgrep"

# A restricted PATH without Obsidian, to prove the helper stays quiet.
for tool in grep sed mkdir cp cat readlink ln rm; do
  ln -s "$(command -v "$tool")" "$tmp/restricted/$tool"
done
cp "$tmp/bin/pgrep" "$tmp/restricted/pgrep"

printf '%s\n' '/* fixture obsidian theme */' > "$tmp/fixture.css"

run() {
  HOME="$1" OLIKUB_OBSIDIAN_CSS="$tmp/fixture.css" PATH="$2" \
    /bin/bash -c 'source "$1/themes/set-obsidian-theme.sh"' _ "$root"
}

# Obsidian absent: nothing is created.
mkdir -p "$tmp/absent-home"
run "$tmp/absent-home" "$tmp/restricted"
[[ ! -e "$tmp/absent-home/.config/obsidian" ]]
[[ ! -e "$tmp/absent-home/.local/state/olikub" ]]

# Registry and config file vaults, with duplicates and ~ expansion.
home="$tmp/home"
mkdir -p "$home/.config/obsidian" "$home/.config/olikub"
for name in one two three four; do
  mkdir -p "$home/vaults/$name/.obsidian"
done
cat > "$home/.config/obsidian/obsidian.json" <<EOF
{"vaults":{"a":{"path":"$home/vaults/one","ts":1,"open":true},"b":{"path":"$home/vaults/two","ts":2}}}
EOF
cat > "$home/.config/olikub/obsidian-vaults" <<EOF
# extra vaults, one per line
$home/vaults/three

~/vaults/four
$home/vaults/one
EOF

# An existing appearance with a different theme keeps its other settings.
printf '%s\n' '{"cssTheme":"Omarchy","theme":"system"}' > "$home/vaults/two/.obsidian/appearance.json"

# A theme directory Olikub did not create is left untouched.
mkdir -p "$home/vaults/one/.obsidian/themes/Olikub"
printf '%s\n' 'user theme' > "$home/vaults/one/.obsidian/themes/Olikub/theme.css"

# A theme Olikub created on an earlier run is refreshed in place.
mkdir -p "$home/vaults/three/.obsidian/themes/Olikub"
cat > "$home/vaults/three/.obsidian/themes/Olikub/manifest.json" <<'JSON'
{
  "name": "Olikub",
  "author": "Olikub"
}
JSON
printf '%s\n' 'stale theme' > "$home/vaults/three/.obsidian/themes/Olikub/theme.css"

# A vault linked to the old shared theme is migrated to a real directory.
mkdir -p "$home/.local/state/olikub/obsidian" "$home/vaults/four/.obsidian/themes"
ln -s "$home/.local/state/olikub/obsidian" "$home/vaults/four/.obsidian/themes/Olikub"

# A vault listed but never opened by Obsidian is skipped.
mkdir -p "$home/vaults/not-a-vault"
printf '%s\n' "$home/vaults/not-a-vault" >> "$home/.config/olikub/obsidian-vaults"

run "$home" "$tmp/bin:/usr/bin:/bin"

# Vault one had a real theme dir Olikub did not create: left alone.
[[ -d "$home/vaults/one/.obsidian/themes/Olikub" && ! -L "$home/vaults/one/.obsidian/themes/Olikub" ]]
grep -Fx 'user theme' "$home/vaults/one/.obsidian/themes/Olikub/theme.css" >/dev/null
[[ ! -e "$home/vaults/one/.obsidian/themes/Olikub/manifest.json" ]]

# Vaults two, three and four get a real directory with the theme written in.
for name in two three four; do
  link="$home/vaults/$name/.obsidian/themes/Olikub"
  [[ -d "$link" && ! -L "$link" ]]
  grep -F '"name": "Olikub"' "$link/manifest.json" >/dev/null
  cmp "$tmp/fixture.css" "$link/theme.css"
done

# cssTheme set where missing, and replaced without losing other keys.
grep -F '"cssTheme": "Olikub"' "$home/vaults/two/.obsidian/appearance.json" >/dev/null
grep -F '"theme":"system"' "$home/vaults/two/.obsidian/appearance.json" >/dev/null
grep -F '"cssTheme": "Olikub"' "$home/vaults/three/.obsidian/appearance.json" >/dev/null

# The unopened directory is not themed.
[[ ! -e "$home/vaults/not-a-vault/.obsidian/themes/Olikub" ]]

# Switching theme rewrites the theme inside each vault.
printf '%s\n' '/* second fixture */' > "$tmp/second.css"
HOME="$home" OLIKUB_OBSIDIAN_CSS="$tmp/second.css" PATH="$tmp/bin:/usr/bin:/bin" \
  /bin/bash -c 'source "$1/themes/set-obsidian-theme.sh"' _ "$root" >/dev/null
cmp "$tmp/second.css" "$home/vaults/two/.obsidian/themes/Olikub/theme.css"
cmp "$tmp/second.css" "$home/vaults/four/.obsidian/themes/Olikub/theme.css"

# Obsidian running: theme files update, appearance is left alone.
run_home="$tmp/running-home"
mkdir -p "$run_home/.config/obsidian" "$run_home/vaults/six/.obsidian"
printf '%s\n' "{\"vaults\":{\"a\":{\"path\":\"$run_home/vaults/six\",\"ts\":1}}}" \
  > "$run_home/.config/obsidian/obsidian.json"
output=$(run "$run_home" "$tmp/running-bin:/usr/bin:/bin")
[[ -d "$run_home/vaults/six/.obsidian/themes/Olikub" ]]
cmp "$tmp/fixture.css" "$run_home/vaults/six/.obsidian/themes/Olikub/theme.css"
[[ ! -e "$run_home/vaults/six/.obsidian/appearance.json" ]]
grep -F 'Obsidian is running' <<<"$output" >/dev/null

# A user's own symlink is not replaced.
link_home="$tmp/link-home"
mkdir -p "$link_home/.config/obsidian" "$link_home/vaults/seven/.obsidian/themes" "$tmp/elsewhere"
printf '%s\n' "{\"vaults\":{\"a\":{\"path\":\"$link_home/vaults/seven\",\"ts\":1}}}" \
  > "$link_home/.config/obsidian/obsidian.json"
ln -s "$tmp/elsewhere" "$link_home/vaults/seven/.obsidian/themes/Olikub"
run "$link_home" "$tmp/bin:/usr/bin:/bin" >/dev/null
[[ -L "$link_home/vaults/seven/.obsidian/themes/Olikub" ]]

echo 'Obsidian theme checks passed.'
