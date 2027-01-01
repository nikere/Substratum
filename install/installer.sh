#!/usr/bin/env bash
set -euo pipefail

APPID="4665590"
if [[ ${#BASH_SOURCE[@]} -gt 0 && -n "${BASH_SOURCE[0]}" ]]; then
  SHIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
else
  SHIM_DIR="$PWD"
fi
FILE="https://raw.githubusercontent.com/nikere/Substratum/refs/heads/main/install/main.lua"
COMPAT_REL="steamapps/compatdata/$APPID/pfx/drive_c/users/steamuser/AppData/Roaming/apot01"
NO_STEAM=0
UNINSTALL=0
for arg in "$@"; do
  [[ "$arg" == "--no-steam" ]] && NO_STEAM=1
  [[ "$arg" == "--uninstall" ]] && UNINSTALL=1
done
CANDIDATES=(
  "$HOME/.local/share/Steam"
  "$HOME/.steam/steam"
  "$HOME/.steam/debian-installation"
  "$HOME/.steam/root"
  "$HOME/.var/app/com.valvesoftware.Steam/data/Steam"
  "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"
  "$HOME/snap/steam/common/.local/share/Steam"
  "$HOME/snap/steam/common/.steam/steam"
)
ROOTS=()
for base in "${CANDIDATES[@]}"; do
  if [[ -d "$base" ]]; then
    ROOTS+=("$base")
    for vdf in "$base/config/libraryfolders.vdf" "$base/steamapps/libraryfolders.vdf"; do
      if [[ -f "$vdf" ]]; then
        while IFS= read -r lib; do
          [[ -d "$lib" ]] && ROOTS+=("$lib")
        done < <(grep -oE '"path"[[:space:]]+"[^"]+"' "$vdf" | sed -E 's/"path"[[:space:]]+"([^"]+)"/\1/' | sed 's/\\\\/\//g')
      fi
    done
  fi
done
DEST=""
GAME_DIR=""
USING_STEAM=0
for r in "${ROOTS[@]}"; do
  if [[ -d "$r/steamapps/compatdata/$APPID" ]] || [[ -f "$r/steamapps/appmanifest_$APPID.acf" ]]; then
    DEST="$r/$COMPAT_REL"
    [[ -d "$r/steamapps/common/Apotheosis Engine" ]] && GAME_DIR="$r/steamapps/common/Apotheosis Engine"
    USING_STEAM=1
    break
  fi
done
if [[ -z "$DEST" ]]; then
  WP="${WINEPREFIX:-$HOME/.wine}"
  if [[ -d "$WP/drive_c/users" ]]; then
    if [[ -d "$WP/drive_c/users/${USER:-}" ]]; then
      DEST="$WP/drive_c/users/${USER}/AppData/Roaming/apot01"
    else
      WUSER="$(find "$WP/drive_c/users" -maxdepth 1 -mindepth 1 -type d ! -name "Public" | head -1)"
      [[ -n "$WUSER" ]] && DEST="$WUSER/AppData/Roaming/apot01"
    fi
  fi
fi
[[ -n "$DEST" ]] || { echo "[ERROR] Could not locate a Steam Proton prefix or Wine prefix (~/.wine)."; exit 1; }
if [[ "$UNINSTALL" == "1" ]]; then
  echo "[Substratum] Uninstalling shim and restoring vanilla files..."
  rm -f "$DEST/main.lua" "$DEST/substratum.stamp" "$DEST/shim.cfg" "$DEST/builder.sh" "$DEST/substratum_setup.log"
  rm -rf "$DEST/out"
  for d in "$GAME_DIR" "$SHIM_DIR"; do
    if [[ -n "$d" ]]; then
      [[ -f "$d/apotheosisEngine.exe.vanilla.bak" ]] && mv -f "$d/apotheosisEngine.exe.vanilla.bak" "$d/apotheosisEngine.exe" && echo "[OK] Restored vanilla: $d/apotheosisEngine.exe"
      rm -rf "$d/out"
    fi
  done
  echo "[OK] Uninstall complete."
  exit 0
fi
mkdir -p "$DEST"
install_file() {
  local name="$1" optional="${2:-0}"
  if [[ -f "$SHIM_DIR/$name" ]]; then
    cp -f "$SHIM_DIR/$name" "$DEST/$name"
  elif [[ "$optional" == "0" ]]; then
    echo "[Substratum] Fetching $name from GitHub..."
    curl -fsSL "$FILE" -o "$DEST/$name"
  fi
}
install_file "main.lua" 0
install_file "builder.sh" 1
install_file "shim.cfg" 1
if [[ "$USING_STEAM" == "0" ]] && ! grep -q "no_steam" "$DEST/shim.cfg" 2>/dev/null; then
  echo "no_steam=true" >> "$DEST/shim.cfg"
fi
echo "[OK] Installed Substratum shim to: $DEST"
if [[ "$USING_STEAM" == "1" ]] && [[ "$NO_STEAM" == "0" ]]; then
  read -rp "Launch Apotheosis Engine via Steam now? [Y/n]: " RUN
  if [[ "${RUN,,}" != "n" ]]; then
    (command -v xdg-open >/dev/null && xdg-open "steam://rungameid/$APPID" >/dev/null 2>&1 &) || (steam "steam://rungameid/$APPID" >/dev/null 2>&1 &)
  fi
else
  echo "Launch Apotheosis Engine via Wine to complete setup."
fi
