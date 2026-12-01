#!/usr/bin/env bash
# OneDrive: keeps your school OneDrive in a folder on this laptop, using "OneDrive Client for Linux"
# (https://github.com/abraunegg/onedrive). Just for this user, no root:
#   - uses an installed client if it's new enough, otherwise builds one with the LDC D compiler in
#     ~/.cache (both downloads checked against fixed checksums) and puts it in ~/.local/bin
#   - you pick where the OneDrive folder goes; sign-in happens in your browser
#   - it then syncs in the background and starts again when you log in
# It never touches a OneDrive setup it didn't make, and removing it never deletes your files.
set -u

GUI="${TOOL_GUI:-0}"
ACTION="${TOOL_ACTION:-install}"
PARENT="${TOOL_FOLDER:-$HOME}"

OD_VERSION="2.5.12"
OD_URL="https://github.com/abraunegg/onedrive/archive/refs/tags/v$OD_VERSION.tar.gz"
OD_SHA256="7d23679f244b44ab4ff015e940795ec8bfd24de97bea469d6a31f110ca12d61d"
OD_MIN="2.5.11"          # first version that signs in through the browser by itself
LDC_VERSION="1.39.0"
declare -A LDC_SHA256=(
  [x86_64]="f50cdacd11c923b96e57edab15cacff6a30c7ebff4b7e495fc684eed0a27ae17"
  [aarch64]="bafba183432dc8c277d07880d6dd17b4b1b3050808bef0be07875a41cda6dfcf"
)

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF_DIR="$CONFIG_HOME/onedrive"
CONF="$CONF_DIR/config"
BIN="$HOME/.local/bin/onedrive"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/school-tools/onedrive"
STATE="$DATA_HOME/school-tools/onedrive.state"           # what this tool set up, so Remove undoes only that
UNIT_NAME="onedrive-school-tools.service"
UNIT="$CONFIG_HOME/systemd/user/$UNIT_NAME"
AUTOSTART="$CONFIG_HOME/autostart/onedrive-school-tools.desktop"
BOOKMARKS="$CONFIG_HOME/gtk-3.0/bookmarks"
MARK="# Made by School Tools"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
have()   { command -v "$1" >/dev/null 2>&1; }

version_of() { "$1" --version 2>/dev/null | sed -n 's/^onedrive v\([0-9][0-9.]*\).*/\1/p' | head -1; }
version_ge() {   # is version $1 at least $2? (Python: works the same everywhere, unlike sort -V)
  [ -n "$1" ] && python3 -I -c 'import sys; v = lambda s: [int(x) for x in s.split(".") if x.isdigit()]; sys.exit(0 if v(sys.argv[1]) >= v(sys.argv[2]) else 1)' "$1" "$2"
}
sha256_of() {    # (sha256sum differs or is missing on BSD-style systems)
  python3 -I -c 'import hashlib, sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for block in iter(lambda: f.read(1 << 20), b""):
        h.update(block)
print(h.hexdigest())' "$1"
}
state_get()  { [ -f "$STATE" ] && sed -n "s/^$1=//p" "$STATE" | head -1; }
ours()       { [ -f "$CONF" ] && grep -qF "$MARK" "$CONF"; }
systemd_user() { have systemctl && systemctl --user show-environment >/dev/null 2>&1; }

# A client that's new enough: ours in ~/.local/bin first, then one installed by the distro
find_client() {
  local c v
  for c in "$BIN" "$(command -v onedrive 2>/dev/null)"; do
    [ -n "$c" ] && [ -x "$c" ] || continue
    v="$(version_of "$c")"
    version_ge "$v" "$OD_MIN" && { echo "$c"; return 0; }
  done
  return 1
}

# Can this laptop download from $1? 0 = yes, 1 = the school's web filter is in the way, 2 = can't reach it
check_reach() {
  have curl || return 0
  curl -sSI -L -o /dev/null --connect-timeout 15 -m 30 "$1" 2>/dev/null && return 0
  if curl -skv -I -m 15 -o /dev/null "$1" 2>&1 | grep -i -E '^\*[[:space:]]+issuer:' \
       | grep -q -i -E 'School Internet Gateway|Department of Education'; then
    return 1
  fi
  return 2
}

# download URL FILE SHA256 LABEL: uses a copy in ~/Downloads if it has the right checksum
download() {
  local url="$1" out="$2" sum="$3" label="$4" local_copy total got pid start
  local_copy="$HOME/Downloads/$(basename "$out")"
  if [ -f "$local_copy" ] && [ "$(sha256_of "$local_copy")" = "$sum" ]; then
    say "Using $local_copy"; cp -f "$local_copy" "$out"; return 0
  fi
  total=$(curl -sSIL -m 20 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {n=$2} END {print n}')
  rm -f "$out.part"
  curl -sSfL --connect-timeout 20 --speed-limit 10240 --speed-time 60 --retry 2 --retry-delay 3 -o "$out.part" "$url" &
  pid=$!; start=$(date +%s)
  while kill -0 "$pid" 2>/dev/null; do
    sleep 2
    got=$(wc -c < "$out.part" 2>/dev/null | tr -d ' '); got=${got:-0}
    if [ "$got" -gt 0 ] && [ -n "$total" ] && [ "$total" -gt 0 ]; then
      status "Downloading $label... $((got * 100 / total))% ($((got / 1048576)) of $((total / 1048576)) MB)"
    else
      status "Downloading $label... ($(( $(date +%s) - start ))s)"
    fi
  done
  wait "$pid" || { rm -f "$out.part"; return 1; }
  [ "$(sha256_of "$out.part")" = "$sum" ] || { rm -f "$out.part"; say "The download of $label was damaged (wrong checksum)."; return 1; }
  mv -f "$out.part" "$out"
}

build_hint() {
  local distro=""; [ -r /etc/os-release ] && distro=$(. /etc/os-release; printf '%s %s' "${ID:-}" "${ID_LIKE:-}")
  case " $distro " in
    *" ubuntu "*|*" debian "*) echo "sudo apt install build-essential pkg-config libcurl4-openssl-dev libsqlite3-dev libdbus-1-dev" ;;
    *" fedora "*|*" rhel "*)   echo "sudo dnf install gcc make pkgconf-pkg-config libcurl-devel sqlite-devel dbus-devel" ;;
    *" arch "*)                echo "sudo pacman -S --needed base-devel curl sqlite dbus" ;;
    *" opensuse"*|*" suse "*)  echo "sudo zypper install gcc make pkg-config libcurl-devel sqlite3-devel dbus-1-devel" ;;
    *" gentoo "*)              echo "sudo emerge --ask --noreplace net-misc/curl dev-db/sqlite sys-apps/dbus dev-build/make" ;;
    *" void "*)                echo "sudo xbps-install base-devel pkg-config libcurl-devel sqlite-devel dbus-devel" ;;
    *" slackware "*)           echo "Slackware's full install has them; otherwise: slackpkg install gcc make pkg-config curl sqlite dbus" ;;
    *)                         echo "Install: a C compiler (gcc), make, pkg-config, and the development files for curl, sqlite3 and dbus." ;;
  esac
}

build_client() {
  local arch src ldc_dir ldc_tar od_tar missing=() start pid
  case "$(uname -m)" in x86_64|amd64) arch=x86_64 ;; aarch64|arm64) arch=aarch64 ;;
    *) fail "This laptop's processor ($(uname -m)) isn't supported for building the OneDrive client." ;; esac

  local distro=""; [ -r /etc/os-release ] && distro=$(. /etc/os-release; printf '%s %s' "${ID:-}" "${ID_LIKE:-}")
  case " $distro " in
    *" nixos "*)  fail "On NixOS, install the client the NixOS way, then run this again:" \
                    "  add  pkgs.onedrive  to environment.systemPackages in /etc/nixos/configuration.nix" \
                    "  and run:  sudo nixos-rebuild switch" ;;
    *" alpine "*) fail "On Alpine, install the client with:  doas apk add onedrive   then run this again." ;;
  esac
  # The D compiler download only runs on glibc systems. musl ones (Void musl, Chimera...) need their own package.
  if ls /lib/ld-musl-*.so.1 >/dev/null 2>&1 || ldd --version 2>&1 | grep -qi musl; then
    case " $distro " in
      *" void "*) fail "On Void (musl), install the client with:  sudo xbps-install onedrive   then run this again." ;;
      *)          fail "This system uses musl, which the OneDrive build here can't handle." \
                    "If your distro has a package called onedrive (OneDrive Client for Linux), install it and run this again." ;;
    esac
  fi

  # What the build needs (the D compiler comes with it, the rest is from your distro)
  have cc || have gcc || have clang || missing+=("a C compiler")
  have make || missing+=("make")
  local pc=""; have pkg-config && pc=pkg-config; [ -z "$pc" ] && have pkgconf && pc=pkgconf
  if [ -z "$pc" ]; then missing+=("pkg-config")
  else
    for lib in libcurl sqlite3 dbus-1; do "$pc" --exists "$lib" 2>/dev/null || missing+=("$lib development files"); done
  fi
  if [ "${#missing[@]}" -gt 0 ]; then
    fail "A few build tools are missing. Install them once, then click Apply again." \
      "Missing: ${missing[*]}" "Open a terminal and type:" "  $(build_hint)"
  fi
  have curl || fail "This needs curl to download, and it isn't installed."
  have python3 && have tar && have xz || fail "This needs python3, tar and xz, which are missing."

  mkdir -p "$CACHE" || fail "Couldn't create $CACHE"
  local free_kb; free_kb=$(df -Pk "$CACHE" | awk 'NR==2 {print $4}')
  [ -z "$free_kb" ] || [ "$free_kb" -ge 1500000 ] || fail "Not enough free space to build it: needs about 1.5 GB in your home folder."

  status "Checking the connection to GitHub..."
  check_reach "$OD_URL"
  case $? in
    1) fail "School Wi-Fi blocks this download. Do the setup at home or on a phone hotspot instead." \
         "Once it's set up, OneDrive syncs fine on school Wi-Fi." ;;
    2) fail "Can't reach GitHub, where the OneDrive client downloads from." "Check the internet works (try the Internet check tool) and try again." ;;
  esac

  ldc_tar="$CACHE/ldc2-$LDC_VERSION-linux-$arch.tar.xz"
  download "https://github.com/ldc-developers/ldc/releases/download/v$LDC_VERSION/ldc2-$LDC_VERSION-linux-$arch.tar.xz" \
    "$ldc_tar" "${LDC_SHA256[$arch]}" "the D compiler (about 80 MB)" \
    || fail "The download failed or got stuck." "On school Wi-Fi, try at home or on a phone hotspot instead."
  od_tar="$CACHE/onedrive-$OD_VERSION.tar.gz"
  download "$OD_URL" "$od_tar" "$OD_SHA256" "the OneDrive client" \
    || fail "The download failed or got stuck." "On school Wi-Fi, try at home or on a phone hotspot instead."

  status "Unpacking..."
  rm -rf "$CACHE/build"; mkdir -p "$CACHE/build"
  tar -xJf "$ldc_tar" -C "$CACHE/build" && tar -xzf "$od_tar" -C "$CACHE/build" || fail "Couldn't unpack the downloads."
  ldc_dir="$CACHE/build/ldc2-$LDC_VERSION-linux-$arch"
  src="$CACHE/build/onedrive-$OD_VERSION"

  local log="$CACHE/build.log"
  (
    cd "$src" || exit 1
    ./configure DC="$ldc_dir/bin/ldc2" --prefix="$HOME/.local" && make
  ) > "$log" 2>&1 < /dev/null &
  pid=$!; start=$(date +%s)
  while kill -0 "$pid" 2>/dev/null; do
    sleep 3
    status "Building the OneDrive client... $(( $(date +%s) - start ))s (usually 2 to 5 minutes)"
  done
  if ! wait "$pid" || [ ! -x "$src/onedrive" ]; then
    tail -20 "$log"
    fail "Building the OneDrive client failed. See the details below."
  fi
  # Copy next to it, then rename: works while the old client is running, and on any system
  mkdir -p "$(dirname "$BIN")" && cp -f "$src/onedrive" "$BIN.new" && chmod 755 "$BIN.new" && mv -f "$BIN.new" "$BIN" \
    || { rm -f "$BIN.new"; fail "Couldn't put the client in $BIN"; }
  rm -rf "$CACHE"
  say "Built and installed $("$BIN" --version 2>/dev/null | head -1) to $BIN"
}

stop_sync() {
  if [ -f "$UNIT" ] && systemd_user; then
    systemctl --user disable --now "$UNIT_NAME" >/dev/null 2>&1
  fi
  local c pid
  for c in "$BIN" "$(state_get client)"; do
    [ -n "$c" ] || continue
    for pid in $(pgrep -u "$(id -u)" -x -f "$c --monitor --confdir $CONF_DIR" 2>/dev/null); do kill "$pid" 2>/dev/null; done
  done
}

start_sync() {
  local client="$1"
  if systemd_user; then
    mkdir -p "$(dirname "$UNIT")"
    cat > "$UNIT" <<EOF
$MARK
[Unit]
Description=OneDrive sync (School Tools)

[Service]
ExecStart="${client//%/%%}" --monitor --confdir "${CONF_DIR//%/%%}"
Restart=on-failure
RestartSec=30

[Install]
WantedBy=default.target
EOF
    systemctl --user daemon-reload && systemctl --user enable --now "$UNIT_NAME" >/dev/null 2>&1 \
      && { say "Syncing runs as a background service ($UNIT_NAME) and starts when you log in."; return 0; }
    rm -f "$UNIT"; say "Couldn't set up the background service, starting it at login instead."
  fi
  # No systemd: start it when the desktop starts, and right now
  mkdir -p "$(dirname "$AUTOSTART")"
  local q_client q_conf
  q_client=$(printf '%s' "$client" | sed 's/[\\"`$]/\\&/g'); q_conf=$(printf '%s' "$CONF_DIR" | sed 's/[\\"`$]/\\&/g')
  cat > "$AUTOSTART" <<EOF
[Desktop Entry]
Type=Application
Name=OneDrive sync
Comment=Keeps your OneDrive folder in sync (set up by School Tools)
Exec="$q_client" --monitor --confdir "$q_conf"
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
X-School-Tools=true
EOF
  # Fully detached, so it doesn't keep School Tools waiting
  if have setsid; then
    setsid -f "$client" --monitor --confdir "$CONF_DIR" < /dev/null > /dev/null 2>&1
  else
    nohup "$client" --monitor --confdir "$CONF_DIR" < /dev/null > /dev/null 2>&1 &
  fi
  say "Syncing runs in the background and starts again when you log in."
  say "(On window managers like i3, Sway or Hyprland, add this to your config's autostart instead:"
  say "  \"$client\" --monitor --confdir \"$CONF_DIR\" )"
}

# Sign in through the browser (the client opens it and catches the reply on 127.0.0.1)
sign_in() {
  local client="$1" extra="${2:-}" log pid start
  log="$(mktemp)"
  status "Sign in with your school account in the browser window that opens (the one you use for Outlook/Teams)..."
  "$client" --confdir "$CONF_DIR" $extra < /dev/null > "$log" 2>&1 &
  pid=$!; start=$(date +%s)
  while kill -0 "$pid" 2>/dev/null; do
    sleep 3
    status "Waiting for you to sign in, in the browser... $(( $(date +%s) - start ))s (up to 10 minutes)"
  done
  wait "$pid"
  if [ -s "$CONF_DIR/refresh_token" ]; then rm -f "$log"; say "Signed in."; return 0; fi
  grep -v -E '^\s*$' "$log" | tail -12
  if grep -q -i -E 'admin consent|AADSTS65001|AADSTS90094|needs permission|approval' "$log"; then
    rm -f "$log"
    fail "Your school's Microsoft account isn't allowed to use this app yet (it needs approval from the school's IT)."
  fi
  if grep -q -i -E 'paste|redirect URI|response uri' "$log"; then
    rm -f "$log"
    fail "Couldn't sign in through the browser automatically." \
      "Open a terminal and type:  \"$client\" --confdir \"$CONF_DIR\"" \
      "It shows a link: open it, sign in, then copy the address of the blank page you end up on and paste it" \
      "into the terminal. Then click Apply here again."
  fi
  rm -f "$log"
  fail "Signing in didn't finish (closed, timed out or declined). Click Apply to try again."
}

add_bookmark() {
  have python3 || return 0
  local uri; uri="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$1")"
  mkdir -p "$(dirname "$BOOKMARKS")"; touch "$BOOKMARKS"
  grep -qxF "$uri OneDrive" "$BOOKMARKS" || printf '%s OneDrive\n' "$uri" >> "$BOOKMARKS"
}
remove_bookmark() {
  [ -f "$BOOKMARKS" ] && [ -n "$1" ] || return 0
  local uri; uri="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$1" 2>/dev/null)"
  { grep -vxF "$uri OneDrive" "$BOOKMARKS" || true; } > "$BOOKMARKS.tmp" && mv -f "$BOOKMARKS.tmp" "$BOOKMARKS"
}

# ------------------------------------------------------------------------------------------------
if [ "$ACTION" = remove ]; then
  if [ ! -f "$STATE" ] && ! ours; then
    status "OneDrive wasn't set up by School Tools, so there's nothing to remove."
    [ -f "$CONF" ] && say "(There is a OneDrive setup on this laptop, but it was made some other way, so it's left alone.)"
    exit 0
  fi
  status "Removing OneDrive..."
  sync_dir="$(state_get sync_dir)"; client="$(state_get client)"
  stop_sync
  rm -f "$UNIT" "$AUTOSTART"; systemd_user && systemctl --user daemon-reload >/dev/null 2>&1
  if ours; then
    [ -n "$client" ] && [ -x "$client" ] && "$client" --confdir "$CONF_DIR" --logout < /dev/null > /dev/null 2>&1
    rm -rf "$CONF_DIR"
  fi
  [ "$(state_get built)" = 1 ] && rm -f "$BIN"
  remove_bookmark "$sync_dir"
  rm -f "$STATE"
  status "Removed. Your files are still in ${sync_dir:-your OneDrive folder} (and online), delete that folder yourself if you don't need it."
  exit 0
fi

if [ "$ACTION" = update ]; then
  [ -f "$STATE" ] || ours || fail "OneDrive isn't set up by School Tools yet. Choose \"Set up OneDrive\" first."
  if [ "$(state_get built)" != 1 ]; then
    c="$(state_get client)"
    status "Your OneDrive client came with your system${c:+ ($c, version $(version_of "$c"))}, so it updates with your normal system updates."
    exit 0
  fi
  have_v="$(version_of "$BIN")"
  if version_ge "$have_v" "$OD_VERSION"; then
    status "The OneDrive client is up to date ($have_v)."
    say "Newer clients come with School Tools updates: try \"Update School Tools\" first, then this again."
    exit 0
  fi
  say "Updating the OneDrive client from ${have_v:-an unknown version} to $OD_VERSION."
  build_client                       # replaces ~/.local/bin/onedrive; syncing keeps going meanwhile
  stop_sync; start_sync "$BIN"
  status "Updated the OneDrive client to $OD_VERSION. It's syncing again."
  exit 0
fi

if [ "$ACTION" = signin ]; then
  ours || { [ -f "$CONF" ] && fail "OneDrive on this laptop was set up some other way, so sign in with that." ; fail "OneDrive isn't set up yet. Choose \"Set up OneDrive\" first."; }
  client="$(find_client)" || fail "The OneDrive client is missing. Choose \"Set up OneDrive\" to put it back."
  stop_sync
  sign_in "$client" --reauth
  start_sync "$client"
  status "Signed in again. OneDrive is syncing."
  exit 0
fi

# --- Set up ---
if [ -f "$CONF" ] && ! ours; then
  current=$(sed -n 's/^[[:space:]]*sync_dir[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "$CONF" | head -1)
  status "OneDrive is already set up on this laptop${current:+ (syncing to $current)}, so nothing was changed."
  say "It was set up some other way, so School Tools leaves it alone."
  exit 0
fi

PARENT="${PARENT/#\~/$HOME}"; PARENT="${PARENT%/}"; [ -n "$PARENT" ] || PARENT="/"
[ -d "$PARENT" ] || fail "The folder $PARENT doesn't exist. Pick another one."
[ -w "$PARENT" ] || fail "You can't create folders in $PARENT. Pick a folder in your home folder."
case "$PARENT" in *'"'*|*$'\n'*) fail "That folder's name has a quote or line break in it. Pick another one." ;; esac
SYNC_DIR="$PARENT/OneDrive"
[ "$PARENT" = "/" ] && SYNC_DIR="/OneDrive"

if ours; then
  current=$(sed -n 's/^[[:space:]]*sync_dir[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "$CONF" | head -1)
  if [ -s "$CONF_DIR/refresh_token" ]; then
    client="$(find_client)" || client=""
    if [ -n "$client" ]; then
      [ "$current" = "$SYNC_DIR" ] || say "(It stays in $current. To move it: Remove, move the folder, then set up again.)"
      if [ "$(state_get built)" = 1 ] && ! version_ge "$(version_of "$BIN")" "$OD_VERSION"; then
        say "A newer OneDrive client ($OD_VERSION) is available: choose \"Update the OneDrive client\"."
      fi
      stop_sync; start_sync "$client"
      status "OneDrive is already set up, syncing to $current."
      exit 0
    fi
  fi
fi

if [ -d "$SYNC_DIR" ] && [ -n "$(ls -A "$SYNC_DIR" 2>/dev/null)" ] && ! ours; then
  fail "There's already a folder called OneDrive with files in it, in $PARENT." \
    "Pick a different place, or move those files somewhere else first (otherwise they'd all be uploaded)."
fi
free_kb=$(df -Pk "$PARENT" | awk 'NR==2 {print $4}')
say "OneDrive folder: $SYNC_DIR ($((free_kb / 1048576)) GB free there)"

if client="$(find_client)"; then
  say "Using the OneDrive client at $client ($(version_of "$client"))"
  built=0
else
  build_client
  client="$BIN"; built=1
fi

# Settings: just where the folder is (everything else stays on the client's defaults)
mkdir -p "$CONF_DIR" "$SYNC_DIR" || fail "Couldn't create $SYNC_DIR"
printf '%s\nsync_dir = "%s"\n' "$MARK" "$SYNC_DIR" > "$CONF" || fail "Couldn't write $CONF"
mkdir -p "$(dirname "$STATE")"
printf 'sync_dir=%s\nclient=%s\nbuilt=%s\n' "$SYNC_DIR" "$client" "$built" > "$STATE"

sign_in "$client"
start_sync "$client"
add_bookmark "$SYNC_DIR"

status "Done. Your OneDrive is syncing into $SYNC_DIR (the first time, everything downloads, which can take a while)."
say ""
say "- Anything you put in that folder uploads to OneDrive, and deleting a file there deletes it online too."
say "- It checks for changes every few minutes, and keeps some disk space free instead of filling the disk."
say "- It's in your file manager's sidebar as \"OneDrive\" (GNOME Files, Thunar, Nemo...)."
say "- If it ever stops syncing (e.g. after you change your school password): choose \"Sign in again\"."
