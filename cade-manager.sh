#!/usr/bin/env bash
set -euo pipefail

APPID="813780"
CA_DOWNLOAD_URL="https://captureage.com/api/cade/download/prod/latest-setup"
BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
PATH_MARKER="# cade-linux-manager"

# --- Toggles (all default off unless --all is passed) ---
DO_CLEAN=0
DO_UPGRADE=0
DO_EXTRAS=0
DO_INSTALL=0
DO_REGISTER=0
DO_SCRIPTS=0
DO_URL_HANDLER=0
USE_VIRTUAL_DESKTOP=0
VDESK_RES="1920x1080"
DRY_RUN=0
ASSUME_YES=0
CUSTOM_INSTALLER=""
CUSTOM_STEAMAPPS=""
CUSTOM_PROTON=""

usage() {
  cat <<'EOF'
Usage: cade-manager.sh [TOGGLES]

Presets:
  --all                   Run --clean --upgrade-prefix --install --register --scripts

Core Toggles:
  --clean                 Detect & uninstall existing CaptureAge files, reg keys, and old scripts
  --upgrade-prefix        Set prefix to win10 + install d3dcompiler_47 via protontricks
  --extras                With --upgrade-prefix: also install corefonts
  --install               Download and run the latest CaptureAge installer in the 813780 prefix
  --installer PATH        Use a local CaptureAgeSetup.exe instead of downloading
  --register              Write Windows captureage:// protocol & App Paths registry keys
  --scripts               Install shell helpers: captureage, aoe2-explorer, aoe2-shell
  --url-handler           Install Linux aoe2de:// MIME handler (no sudo required)

Behavior Toggles:
  --virtual-desktop       Make 'captureage' launch inside Wine's virtual desktop by default
  --res WxH               Virtual desktop resolution (default: 1920x1080)
  --steamapps PATH        Override steamapps directory containing compatdata/813780
  --proton PATH           Override path to the Proton executable
  --yes                   Skip confirmation prompts
  --dry-run               Print what would run without modifying anything
  -h, --help              Show this help

Examples:
  # Clean nuke + prefix upgrade + install + Windows-like shell tools:
  cade-manager.sh --all --extras

  # Full setup including Linux aoe2de:// browser links + virtual desktop anti-freeze:
  cade-manager.sh --all --extras --url-handler --virtual-desktop

  # Only rebuild scripts and registry keys without reinstalling:
  cade-manager.sh --register --scripts
EOF
}

log()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; exit 1; }

run_cmd() {
  if (( DRY_RUN )); then
    printf '\033[0;36m[DRY-RUN]\033[0m'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

# --- Parse CLI toggles ---
if (( $# == 0 )); then
  usage
  exit 0
fi

while (( $# > 0 )); do
  case "$1" in
    --all)
      DO_CLEAN=1; DO_UPGRADE=1; DO_INSTALL=1; DO_REGISTER=1; DO_SCRIPTS=1 ;;
    --clean|--uninstall) DO_CLEAN=1 ;;
    --upgrade-prefix)    DO_UPGRADE=1 ;;
    --extras)            DO_EXTRAS=1 ;;
    --install)           DO_INSTALL=1 ;;
    --installer)         CUSTOM_INSTALLER="${2:-}"; shift ;;
    --register)          DO_REGISTER=1 ;;
    --scripts)           DO_SCRIPTS=1 ;;
    --url-handler)       DO_URL_HANDLER=1 ;;
    --virtual-desktop)   USE_VIRTUAL_DESKTOP=1 ;;
    --res)               VDESK_RES="${2:-1920x1080}"; shift ;;
    --steamapps)         CUSTOM_STEAMAPPS="${2:-}"; shift ;;
    --proton)            CUSTOM_PROTON="${2:-}"; shift ;;
    --yes|-y)            ASSUME_YES=1 ;;
    --dry-run)           DRY_RUN=1 ;;
    -h|--help)           usage; exit 0 ;;
    *)                   err "Unknown option: $1 (use --help)" ;;
  esac
  shift
done

# --- Auto-detect Steam root, library containing 813780, and active Proton ---
detect_steam_env() {
  local candidates=(
    "$HOME/.local/share/Steam"
    "$HOME/.steam/steam"
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"
  )
  STEAM_ROOT=""
  for c in "${candidates[@]}"; do
    if [[ -d "$c/steamapps" ]]; then
      STEAM_ROOT="$(readlink -f "$c")"
      break
    fi
  done
  [[ -n "$STEAM_ROOT" ]] || err "Could not find Steam root. Pass --steamapps manually."

  if [[ -n "$CUSTOM_STEAMAPPS" ]]; then
    STEAMAPPS="$(readlink -f "$CUSTOM_STEAMAPPS")"
  else
    STEAMAPPS=""
    if [[ -d "$STEAM_ROOT/steamapps/compatdata/$APPID" ]]; then
      STEAMAPPS="$STEAM_ROOT/steamapps"
    elif [[ -f "$STEAM_ROOT/steamapps/libraryfolders.vdf" ]]; then
      while IFS= read -r lib; do
        if [[ -d "$lib/steamapps/compatdata/$APPID" ]]; then
          STEAMAPPS="$lib/steamapps"
          break
        fi
      done < <(awk -F'"' '/"path"/ {print $4}' "$STEAM_ROOT/steamapps/libraryfolders.vdf")
    fi
  fi

  [[ -n "$STEAMAPPS" && -d "$STEAMAPPS/compatdata/$APPID/pfx" ]] \
    || err "AoE2:DE prefix (compatdata/$APPID/pfx) not found. Launch AoE2:DE once via Steam first, or pass --steamapps."

  COMPAT_DATA="$STEAMAPPS/compatdata/$APPID"
  WINEPREFIX="$COMPAT_DATA/pfx"

  if [[ -n "$CUSTOM_PROTON" ]]; then
    PROTON_EXEC="$CUSTOM_PROTON"
  else
    local cfg="$COMPAT_DATA/config_info"
    [[ -f "$cfg" ]] || err "Missing $cfg — run AoE2:DE once via Steam so Proton initializes."
    local hint dir
    hint="$(sed -n '2p' "$cfg")"
    dir="$hint"
    PROTON_EXEC=""
    while [[ "$dir" != "/" && -n "$dir" ]]; do
      if [[ -x "$dir/proton" ]]; then
        PROTON_EXEC="$dir/proton"
        break
      fi
      dir="$(dirname "$dir")"
    done
  fi

  [[ -x "$PROTON_EXEC" ]] || err "Could not detect Proton executable. Pass --proton PATH."

  log "Steam root  : $STEAM_ROOT"
  log "Prefix      : $WINEPREFIX"
  log "Proton      : $PROTON_EXEC"
}

run_proton() {
  run_cmd env \
    STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_ROOT" \
    STEAM_COMPAT_DATA_PATH="$COMPAT_DATA" \
    WINEPREFIX="$WINEPREFIX" \
    "$PROTON_EXEC" run "$@"
}

run_protontricks() {
  if command -v protontricks >/dev/null 2>&1; then
    run_cmd protontricks "$@"
  elif command -v flatpak >/dev/null 2>&1 && flatpak info com.github.Matoking.protontricks >/dev/null 2>&1; then
    run_cmd flatpak run com.github.Matoking.protontricks "$@"
  else
    err "protontricks not found (checked native and Flatpak). Install protontricks or skip --upgrade-prefix."
  fi
}

detect_ca_dir() {
  local base="$WINEPREFIX/drive_c/users/steamuser/AppData/Local/Programs"
  if [[ -f "$base/CADE/CaptureAge.exe" ]]; then
    CA_DIR_UNIX="$base/CADE"
    CA_DIR_WIN='C:\users\steamuser\AppData\Local\Programs\CADE'
  elif [[ -f "$base/CaptureAge/CaptureAge.exe" ]]; then
    CA_DIR_UNIX="$base/CaptureAge"
    CA_DIR_WIN='C:\users\steamuser\AppData\Local\Programs\CaptureAge'
  else
    CA_DIR_UNIX=""
    CA_DIR_WIN=""
  fi
}

# --- Step 1: Detect & Clean existing CaptureAge ---
do_clean() {
  if pgrep -fi 'AoE2DE_s\.exe' >/dev/null 2>&1; then
    err "AoE2:DE is currently running. Close the game before running --clean."
  fi

  log "Scanning for existing CaptureAge installation and stale scripts..."
  local user_dir="$WINEPREFIX/drive_c/users/steamuser/AppData"
  local found=0

  for d in \
    "$user_dir/Local/Programs/CADE" \
    "$user_dir/Local/Programs/CaptureAge" \
    "$user_dir/Local/captureage-updater" \
    "$user_dir/Roaming/CaptureAge" \
    "$user_dir/Roaming/CADE"; do
    if [[ -e "$d" ]]; then
      log "  Found prefix directory: $d"
      found=1
    fi
  done

  for f in \
    "$BIN_DIR/captureage" \
    "$BIN_DIR/aoe2url" \
    "$BIN_DIR/aoe2-explorer" \
    "$BIN_DIR/aoe2-shell" \
    "$APP_DIR/AoE2UrlHelper.desktop"; do
    if [[ -e "$f" ]]; then
      log "  Found host file: $f"
      found=1
    fi
  done

  if (( found == 0 )); then
    log "No prior CaptureAge files found. Still cleaning registry keys just in case."
  elif (( ASSUME_YES == 0 && DRY_RUN == 0 )); then
    read -r -p "Remove existing CaptureAge installation and old launcher scripts? [y/N] " reply
    [[ "${reply,,}" == "y" ]] || err "Aborted by user."
  fi

  # Run official silent uninstaller first if present
  for u in \
    "$user_dir/Local/Programs/CADE/Uninstall CaptureAge.exe" \
    "$user_dir/Local/Programs/CaptureAge/Uninstall CaptureAge.exe"; do
    if [[ -f "$u" ]]; then
      log "Running CaptureAge silent uninstaller..."
      run_proton "$u" /S || warn "Uninstaller exited non-zero; proceeding with manual cleanup."
    fi
  done

  # Remove leftover directories & old scripts
  for d in \
    "$user_dir/Local/Programs/CADE" \
    "$user_dir/Local/Programs/CaptureAge" \
    "$user_dir/Local/captureage-updater" \
    "$user_dir/Roaming/CaptureAge" \
    "$user_dir/Roaming/CADE"; do
    [[ -e "$d" ]] && run_cmd rm -rf "$d"
  done

  for f in \
    "$BIN_DIR/captureage" \
    "$BIN_DIR/aoe2url" \
    "$BIN_DIR/aoe2-explorer" \
    "$BIN_DIR/aoe2-shell" \
    "$APP_DIR/AoE2UrlHelper.desktop"; do
    [[ -e "$f" ]] && run_cmd rm -f "$f"
  done

  # Clean Windows registry keys
  for root in 'HKCU\Software\Classes' 'HKLM\Software\Classes'; do
    run_proton reg delete "$root\captureage" /f >/dev/null 2>&1 || true
  done
  for root in HKCU HKLM; do
    run_proton reg delete "$root\Software\Microsoft\Windows\CurrentVersion\App Paths\CaptureAge.exe" /f >/dev/null 2>&1 || true
  done

  # Remove PATH entry added by this script
  for rc in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.config/fish/config.fish" "$HOME/.profile"; do
    if [[ -f "$rc" ]] && grep -qF "$PATH_MARKER" "$rc"; then
      log "Removing PATH entry from $rc..."
      run_cmd sed -i "/$PATH_MARKER/d" "$rc"
    fi
  done

  log "Cleanup complete."
}

# --- Step 2: Upgrade Wine Prefix ---
do_upgrade_prefix() {
  log "Upgrading prefix $APPID (win10 + d3dcompiler_47)..."
  run_protontricks "$APPID" -q win10 d3dcompiler_47

  if (( DO_EXTRAS )); then
    log "Installing optional Windows usability extras (corefonts)..."
    run_protontricks "$APPID" -q corefonts
  fi
  log "Prefix upgrade complete."
}

# --- Step 3: Install CaptureAge ---
do_install() {
  local installer tmpfile=""
  if [[ -n "$CUSTOM_INSTALLER" ]]; then
    [[ -f "$CUSTOM_INSTALLER" ]] || err "Installer not found: $CUSTOM_INSTALLER"
    installer="$(readlink -f "$CUSTOM_INSTALLER")"
  else
    tmpfile="$(mktemp /tmp/CaptureAgeSetup-XXXXXX.exe)"
    trap '[[ -n "${tmpfile:-}" ]] && rm -f "$tmpfile"' EXIT
    log "Downloading latest CaptureAge installer..."
    run_cmd curl -fL "$CA_DOWNLOAD_URL" -o "$tmpfile"
    installer="$tmpfile"
  fi

  log "Running CaptureAge installer inside the AoE2:DE Proton environment..."
  warn "If CaptureAge shows a warning at the end about AoE2:DE not running, simply close it."
  run_proton "Z:$installer"
}

# --- Step 4: Register Windows captureage:// protocol & App Paths ---
do_register() {
  detect_ca_dir
  if [[ -z "$CA_DIR_WIN" ]]; then
    if (( DRY_RUN )); then
      CA_DIR_WIN='C:\users\steamuser\AppData\Local\Programs\CADE'
    else
      err "CaptureAge.exe not found in prefix. Run with --install first."
    fi
  fi

  log "Registering Windows protocol & App Paths for: $CA_DIR_WIN"
  local proto_cmd="\"$CA_DIR_WIN\\CaptureAge.exe\" \"%1\""

  for root in 'HKCU\Software\Classes' 'HKLM\Software\Classes'; do
    run_proton reg add "$root\captureage" /ve /d "URL:captureage" /f
    run_proton reg add "$root\captureage" /v "URL Protocol" /d "" /f
    run_proton reg add "$root\captureage\shell\open\command" /ve /d "$proto_cmd" /f
  done

  for root in HKCU HKLM; do
    run_proton reg add "$root\Software\Microsoft\Windows\CurrentVersion\App Paths\CaptureAge.exe" /ve /d "$CA_DIR_WIN\CaptureAge.exe" /f
    run_proton reg add "$root\Software\Microsoft\Windows\CurrentVersion\App Paths\CaptureAge.exe" /v "Path" /d "$CA_DIR_WIN" /f
  done

  log "Windows registry integration complete."
}

# --- Step 5.1: resolve PATH env ---
ensure_path_configured() {
  [[ ":$PATH:" == *":$BIN_DIR:"* ]] && return 0

  local shell_name="${SHELL:-}"
  shell_name="${shell_name##*/}"
  local rc_file=""
  local line=""

  case "$shell_name" in
    zsh)
      rc_file="$HOME/.zshrc"
      line="export PATH=\"\$HOME/.local/bin:\$PATH\" $PATH_MARKER"
      ;;
    bash)
      rc_file="$HOME/.bashrc"
      line="export PATH=\"\$HOME/.local/bin:\$PATH\" $PATH_MARKER"
      ;;
    fish)
      rc_file="$HOME/.config/fish/config.fish"
      line="fish_add_path \"\$HOME/.local/bin\" $PATH_MARKER"
      ;;
    *)
      rc_file="$HOME/.profile"
      line="export PATH=\"\$HOME/.local/bin:\$PATH\" $PATH_MARKER"
      ;;
  esac

  if [[ -f "$rc_file" ]] && grep -qF "$PATH_MARKER" "$rc_file"; then
    return 0
  fi

  log "Adding $BIN_DIR to $rc_file..."
  if (( DRY_RUN )); then
    printf '\033[0;36m[DRY-RUN]\033[0m append to %s: %s\n' "$rc_file" "$line"
  else
    mkdir -p "$(dirname "$rc_file")"
    printf '\n%s\n' "$line" >> "$rc_file"
    log "Updated $rc_file — restart your terminal or run 'source $rc_file' to use CLI helpers."
  fi
}

# --- Step 5.2: Write clean shell helpers ---
do_scripts() {
  run_cmd mkdir -p "$BIN_DIR"

  # 1) captureage launcher
  log "Installing $BIN_DIR/captureage..."
  if (( ! DRY_RUN )); then
    cat >"$BIN_DIR/captureage" <<EOF
#!/usr/bin/env bash
set -euo pipefail

STEAM_ROOT="$STEAM_ROOT"
COMPAT_DATA="$COMPAT_DATA"
WINEPREFIX="$WINEPREFIX"
DEFAULT_VDESK=$USE_VIRTUAL_DESKTOP
VDESK_RES="$VDESK_RES"

USE_VDESK="\$DEFAULT_VDESK"
ARGS=()

while (( \$# > 0 )); do
  case "\$1" in
    --desktop|--explorer) USE_VDESK=1 ;;
    --no-desktop)         USE_VDESK=0 ;;
    --res)                VDESK_RES="\${2:-1920x1080}"; shift ;;
    --log)                export PROTON_LOG=1 ;;
    --obs)                export OBS_VKCAPTURE=1 ;;
    -h|--help)
      echo "Usage: captureage [--desktop|--no-desktop] [--res WxH] [--log] [--obs] [args...]"
      exit 0 ;;
    *)                    ARGS+=("\$1") ;;
  esac
  shift
done

# Dynamically resolve active Proton from config_info so Steam Proton updates never break this script
hint="\$(sed -n '2p' "\$COMPAT_DATA/config_info")"
dir="\$hint"
PROTON_EXEC=""
while [[ "\$dir" != "/" && -n "\$dir" ]]; do
  if [[ -x "\$dir/proton" ]]; then PROTON_EXEC="\$dir/proton"; break; fi
  dir="\$(dirname "\$dir")"
done

if [[ -f "\$WINEPREFIX/drive_c/users/steamuser/AppData/Local/Programs/CADE/CaptureAge.exe" ]]; then
  CA_EXE='C:\users\steamuser\AppData\Local\Programs\CADE\CaptureAge.exe'
else
  CA_EXE='C:\users\steamuser\AppData\Local\Programs\CaptureAge\CaptureAge.exe'
fi

export STEAM_COMPAT_CLIENT_INSTALL_PATH="\$STEAM_ROOT"
export STEAM_COMPAT_DATA_PATH="\$COMPAT_DATA"
export WINEPREFIX="\$WINEPREFIX"

if (( USE_VDESK )); then
  exec "\$PROTON_EXEC" run explorer "/desktop=CaptureAge,\$VDESK_RES" "\$CA_EXE" "\${ARGS[@]}"
else
  exec "\$PROTON_EXEC" run "\$CA_EXE" "\${ARGS[@]}"
fi
EOF
    chmod +x "$BIN_DIR/captureage"
  fi

  # 2) aoe2-explorer (safe built-in Windows file manager inside the prefix)
  log "Installing $BIN_DIR/aoe2-explorer..."
  if (( ! DRY_RUN )); then
    cat >"$BIN_DIR/aoe2-explorer" <<EOF
#!/usr/bin/env bash
set -euo pipefail
STEAM_ROOT="$STEAM_ROOT"
COMPAT_DATA="$COMPAT_DATA"
WINEPREFIX="$WINEPREFIX"

hint="\$(sed -n '2p' "\$COMPAT_DATA/config_info")"
dir="\$hint"
PROTON_EXEC=""
while [[ "\$dir" != "/" && -n "\$dir" ]]; do
  if [[ -x "\$dir/proton" ]]; then PROTON_EXEC="\$dir/proton"; break; fi
  dir="\$(dirname "\$dir")"
done

export STEAM_COMPAT_CLIENT_INSTALL_PATH="\$STEAM_ROOT"
export STEAM_COMPAT_DATA_PATH="\$COMPAT_DATA"
export WINEPREFIX="\$WINEPREFIX"

if [[ "\${1:-}" == "--classic" ]]; then
  shift
  exec "\$PROTON_EXEC" run winefile "\$@"
else
  exec "\$PROTON_EXEC" run explorer.exe "\${@:-C:\\users\\steamuser\\AppData\\Local\\Programs}"
fi
EOF
    chmod +x "$BIN_DIR/aoe2-explorer"
  fi

  # 3) aoe2-shell (run any Windows tool: cmd, regedit, winecfg, taskmgr, etc.)
  log "Installing $BIN_DIR/aoe2-shell..."
  if (( ! DRY_RUN )); then
    cat >"$BIN_DIR/aoe2-shell" <<EOF
#!/usr/bin/env bash
set -euo pipefail
STEAM_ROOT="$STEAM_ROOT"
COMPAT_DATA="$COMPAT_DATA"
WINEPREFIX="$WINEPREFIX"

hint="\$(sed -n '2p' "\$COMPAT_DATA/config_info")"
dir="\$hint"
PROTON_EXEC=""
while [[ "\$dir" != "/" && -n "\$dir" ]]; do
  if [[ -x "\$dir/proton" ]]; then PROTON_EXEC="\$dir/proton"; break; fi
  dir="\$(dirname "\$dir")"
done

export STEAM_COMPAT_CLIENT_INSTALL_PATH="\$STEAM_ROOT"
export STEAM_COMPAT_DATA_PATH="\$COMPAT_DATA"
export WINEPREFIX="\$WINEPREFIX"

exec "\$PROTON_EXEC" run "\${@:-cmd}"
EOF
    chmod +x "$BIN_DIR/aoe2-shell"
  fi

  ensure_path_configured
}

# --- Step 6: Optional Linux aoe2de:// URL Handler ---
do_url_handler() {
  run_cmd mkdir -p "$BIN_DIR" "$APP_DIR"
  log "Installing $BIN_DIR/aoe2url and $APP_DIR/AoE2UrlHelper.desktop..."

  if (( ! DRY_RUN )); then
    cat >"$BIN_DIR/aoe2url" <<EOF
#!/usr/bin/env bash
set -euo pipefail
STEAM_ROOT="$STEAM_ROOT"
STEAMAPPS="$STEAMAPPS"
COMPAT_DATA="$COMPAT_DATA"
WINEPREFIX="$WINEPREFIX"

hint="\$(sed -n '2p' "\$COMPAT_DATA/config_info")"
dir="\$hint"
PROTON_EXEC=""
while [[ "\$dir" != "/" && -n "\$dir" ]]; do
  if [[ -x "\$dir/proton" ]]; then PROTON_EXEC="\$dir/proton"; break; fi
  dir="\$(dirname "\$dir")"
done

export STEAM_COMPAT_CLIENT_INSTALL_PATH="\$STEAM_ROOT"
export STEAM_COMPAT_DATA_PATH="\$COMPAT_DATA"
export WINEPREFIX="\$WINEPREFIX"

exec "\$PROTON_EXEC" run "\$STEAMAPPS/common/AoE2DE/Tools_Builds/AOEURLHelper.exe" "\$@"
EOF
    chmod +x "$BIN_DIR/aoe2url"

    cat >"$APP_DIR/AoE2UrlHelper.desktop" <<EOF
[Desktop Entry]
Name=AoE2 URL Opener
Comment=Open AoE2:DE URLs via Proton
Exec=$BIN_DIR/aoe2url %u
Icon=steam_icon_813780
Terminal=false
Type=Application
MimeType=x-scheme-handler/aoe2de;
Categories=Game;
EOF
  fi

  if command -v update-desktop-database >/dev/null 2>&1; then
    run_cmd update-desktop-database "$APP_DIR"
  fi
  if command -v xdg-mime >/dev/null 2>&1; then
    run_cmd xdg-mime default AoE2UrlHelper.desktop x-scheme-handler/aoe2de
  fi
  log "Linux aoe2de:// handler registered."
}

# --- Main Execution ---
detect_steam_env

(( DO_CLEAN ))       && do_clean
(( DO_UPGRADE ))     && do_upgrade_prefix
(( DO_INSTALL ))     && do_install
(( DO_REGISTER ))    && do_register
(( DO_SCRIPTS ))     && do_scripts
(( DO_URL_HANDLER )) && do_url_handler

# Shut down only the 813780 prefix wineserver if we touched the prefix while AoE2:DE is closed
if (( DO_CLEAN || DO_UPGRADE || DO_INSTALL || DO_REGISTER )) && ! pgrep -fi 'AoE2DE_s\.exe' >/dev/null 2>&1; then
  proton_dir="$(dirname "$PROTON_EXEC")"
  for ws in "$proton_dir/files/bin/wineserver" "$proton_dir/dist/bin/wineserver"; do
    if [[ -x "$ws" ]]; then
      log "Stopping 813780 prefix wineserver so Steam can launch AoE2:DE cleanly..."
      run_cmd env WINEPREFIX="$WINEPREFIX" "$ws" -k || true
      break
    fi
  done
  run_cmd rm -f "$COMPAT_DATA/pfx.lock"
fi

log "All requested operations finished."
