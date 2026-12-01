#!/usr/bin/env bash
# Install (or remove) Minecraft Education for Linux, using EduLauncher as a Flatpak.
# Works on any distro with Flatpak. No root needed: it installs just for this user.
# The download is only the launcher; the game itself comes from Google Play on first start,
# and you sign in with your own school account.
set -u

GUI="${TOOL_GUI:-0}"
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="io.github.sircreativezhlm.EduLauncher"
GITHUB_OWNER="marcusxryanxtylerxjohn"
RELEASE_URL="https://github.com/$GITHUB_OWNER/EduLauncher/releases/download/flatpak-latest"
CERTS="$HERE/../schoolcert/certs"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
have()   { command -v "$1" >/dev/null 2>&1; }

# The runtime EduLauncher needs from Flathub (keep in sync with the EduLauncher manifest)
RUNTIME="org.kde.Platform//6.10"
FLATHUB_URL="https://dl.flathub.org/repo/flathub.flatpakrepo"

# Can this laptop download from $1? 0 = yes, 1 = the school's web filter is in the way, 2 = can't reach it.
# School Wi-Fi's filter re-signs secure connections with its own certificate, which downloads (and Flatpak)
# don't trust, so they fail or sit at 0 MB forever. Only asks for the headers, so it's quick.
check_reach() {
  have curl || return 0
  curl -sSI -L -o /dev/null --connect-timeout 15 -m 30 "$1" 2>/dev/null && return 0
  # -k only to read who signed the connection, nothing is downloaded or trusted
  if curl -skv -I -m 15 -o /dev/null "$1" 2>&1 | grep -i -E '^\*[[:space:]]+issuer:' \
       | grep -q -i -E 'School Internet Gateway|Department of Education'; then
    return 1
  fi
  return 2
}
school_wifi_fail() {
  fail "School Wi-Fi blocks this download. Install it at home or on a phone hotspot instead." \
    "The school's web filter checks secure connections in a way that downloads from $1 don't accept." \
    "Once it's installed, Minecraft itself works on school Wi-Fi." \
    "Or: get edulauncher-$arch.flatpak from a friend (e.g. on a USB stick), put it in your Downloads folder" \
    "and run this again. It still needs the shared parts from Flathub once, so that part has to be at home."
}

ACTION="${TOOL_ACTION:-install}"
CHOICE="${TOOL_ARCH:-auto}"
SCHOOL_FIX="${TOOL_SCHOOLFIX:-1}"

# --- Flatpak present? ---
if ! have flatpak; then
  distro=""; [ -r /etc/os-release ] && distro=$(. /etc/os-release; printf '%s %s' "${ID:-}" "${ID_LIKE:-}")
  case " $distro " in
    *" nixos "*)                 how="Add  services.flatpak.enable = true;  to /etc/nixos/configuration.nix, then run: sudo nixos-rebuild switch" ;;
    *" ubuntu "*|*" debian "*)   how="sudo apt install flatpak" ;;
    *" fedora "*|*" rhel "*)     how="sudo dnf install flatpak" ;;
    *" arch "*)                  how="sudo pacman -S flatpak" ;;
    *" gentoo "*)                how="sudo emerge sys-apps/flatpak" ;;
    *" opensuse"*|*" suse "*)    how="sudo zypper install flatpak" ;;
    *" void "*)                  how="sudo xbps-install -S flatpak" ;;
    *" alpine "*)                how="sudo apk add flatpak" ;;
    *" solus "*)                 how="sudo eopkg install flatpak" ;;
    *" chimera "*)               how="doas apk add flatpak" ;;
    *" slackware "*)             how="Flatpak isn't part of Slackware: install it from SlackBuilds.org (e.g. with sbopkg)" ;;
    *)                           how="Install the 'flatpak' package with your distro's package manager." ;;
  esac
  fail "This needs Flatpak, which isn't installed yet." \
    "Install it once:" "  $how" \
    "Then log out and back in, and run this again."
fi

if [ "$ACTION" = remove ]; then
  if ! flatpak info --user "$APP" >/dev/null 2>&1; then
    status "Minecraft Education (EduLauncher) isn't installed for this user, nothing to remove."; exit 0
  fi
  status "Removing Minecraft Education..."
  flatpak uninstall --user --noninteractive -y "$APP" || fail "Couldn't remove it. See the details below."
  flatpak override --user --reset "$APP" 2>/dev/null
  status "Removed. Your worlds and settings are kept in ~/.var/app/$APP in case you reinstall."
  exit 0
fi

# --- Which build? ---
case "$(uname -m)" in
  x86_64|amd64)  machine="x86_64" ;;
  aarch64|arm64) machine="aarch64" ;;
  *)             machine="$(uname -m)" ;;
esac
case "$CHOICE" in
  auto) arch="$machine" ;;
  *)    arch="$CHOICE" ;;
esac
pretty() { case "$1" in x86_64) echo "Intel/AMD (x86_64)" ;; aarch64) echo "ARM (aarch64)" ;; *) echo "$1" ;; esac; }
case "$arch" in
  x86_64|aarch64) ;;
  *) fail "This laptop's processor ($(uname -m)) isn't supported." \
       "Minecraft Education for Linux needs an Intel/AMD (x86_64) or ARM64 laptop." \
       "On a Chromebook, install Minecraft Education from the Play Store instead." ;;
esac
if [ "$arch" != "$machine" ]; then
  fail "You picked $(pretty "$arch"), but this laptop is $(pretty "$machine")." \
    "Choose \"Detect automatically\" (or the right one) and try again."
fi
say "Laptop: $(pretty "$arch")"
[ "$arch" = aarch64 ] && say "Note: the ARM version is new and less tested. Tell whoever gave you this how it goes."

# --- Enough space? (launcher + runtime + game is about 3 GB) ---
mkdir -p "$HOME/.local/share/flatpak"
free_kb=$(df -Pk "$HOME/.local/share/flatpak" 2>/dev/null | awk 'NR==2 {print $4}')
if [ -n "$free_kb" ] && [ "$free_kb" -lt 3500000 ]; then
  fail "Not enough free space: you need about 3.5 GB, there's $((free_kb / 1048576)) GB free." \
    "Delete some files (or empty the trash) and try again."
fi

# --- Get the bundle (a copy in Downloads wins, e.g. when it was shared on a USB stick) ---
file_name="edulauncher-$arch.flatpak"
bundle=""
for candidate in "$HOME/Downloads/$file_name" "$HERE/$file_name"; do
  [ -s "$candidate" ] && { bundle="$candidate"; say "Using $candidate"; break; }
done

# --- Check the downloads can get through before starting (school Wi-Fi can't) ---
if ! flatpak info "$RUNTIME" >/dev/null 2>&1; then
  status "Checking the connection to Flathub..."
  check_reach "$FLATHUB_URL"
  case $? in
    1) school_wifi_fail "Flathub" ;;
    2) fail "Can't reach Flathub (where the shared parts come from)." \
         "Check the internet works (try the Internet check tool) and try again." ;;
  esac
fi

if [ -z "$bundle" ]; then
  [ "$GITHUB_OWNER" != "__GITHUB_OWNER__" ] || fail "This copy of School Tools doesn't know where to download from yet." \
    "Put $file_name in your Downloads folder and try again."
  cache="$HOME/.cache/school-tools"; mkdir -p "$cache"
  bundle="$cache/$file_name"; url="$RELEASE_URL/$file_name"
  have curl || have wget || fail "This needs curl or wget to download, and neither is installed."
  status "Checking the connection to GitHub..."
  check_reach "$url"
  case $? in
    1) school_wifi_fail "GitHub" ;;
    2) fail "Can't reach GitHub, where the launcher downloads from." \
         "Check the internet works (try the Internet check tool) and try again." "Download link: $url" ;;
  esac
  total=""
  have curl && total=$(curl -sSIL -m 20 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {n=$2} END {print n}')
  status "Downloading the launcher..."
  rm -f "$bundle.part"
  # Give up if it stalls (under 10 KB/s for a minute) instead of waiting forever
  if have curl; then
    curl -sSfL --connect-timeout 20 --speed-limit 10240 --speed-time 60 --retry 2 --retry-delay 3 -o "$bundle.part" "$url" &
  else
    wget -q --timeout=60 --tries=3 -O "$bundle.part" "$url" &
  fi
  dl=$!; dl_start=$(date +%s)
  while kill -0 "$dl" 2>/dev/null; do
    sleep 2
    got=$(wc -c < "$bundle.part" 2>/dev/null | tr -d ' '); got=${got:-0}
    if [ "$got" -eq 0 ]; then
      status "Downloading the launcher... waiting for GitHub to start sending ($(( $(date +%s) - dl_start ))s)"
    elif [ -n "$total" ] && [ "$total" -gt 0 ]; then
      status "Downloading the launcher... $((got * 100 / total))% ($((got / 1048576)) of $((total / 1048576)) MB)"
    elif [ "$got" -lt 1048576 ]; then
      status "Downloading the launcher... $((got / 1024)) KB"
    else
      status "Downloading the launcher... $((got / 1048576)) MB"
    fi
  done
  if ! wait "$dl"; then
    rm -f "$bundle.part"
    fail "The download failed or got stuck." \
      "On school Wi-Fi, try at home or on a phone hotspot instead." \
      "Otherwise check the internet works (try the Internet check tool) and try again." \
      "Or get edulauncher-$arch.flatpak from a friend, put it in your Downloads folder and run this again." \
      "Download link: $url"
  fi
  mv -f "$bundle.part" "$bundle"
fi

# --- Install ---
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo \
  || fail "Couldn't add Flathub (where the shared parts come from)."
log="$(mktemp)"
flatpak install --user --noninteractive -y --reinstall --bundle "$bundle" > "$log" 2>&1 &
inst=$!; start=$(date +%s)
while kill -0 "$inst" 2>/dev/null; do
  sleep 3
  status "Installing... $(( $(date +%s) - start ))s (the first time also downloads about 1 GB of shared parts)"
done
if ! wait "$inst"; then
  tr '\r' '\n' < "$log" | grep -v -E '^\s*$' | tail -15
  rm -f "$log"
  fail "Installing failed. See the details below." \
    "If it mentions certificates, SSL or TLS and you're on school Wi-Fi: install it at home or on a hotspot."
fi
rm -f "$log"
say "Installed $APP."

# --- Multiplayer on school Wi-Fi: trust the school's web filter, for Minecraft only ---
if [ "$SCHOOL_FIX" = 1 ] && [ -d "$CERTS" ]; then
  status "Setting up multiplayer for school Wi-Fi..."
  bundle_ca="$HOME/.var/app/$APP/config/school-ca-bundle.pem"
  tmp="$(mktemp)"
  if flatpak run --command=cat "$APP" /etc/ssl/certs/ca-certificates.crt > "$tmp" 2>/dev/null && grep -q 'BEGIN CERTIFICATE' "$tmp"; then
    mkdir -p "$(dirname "$bundle_ca")"
    { cat "$tmp"; echo; for f in schools-issuing-ca education-subca2 education-ca; do cat "$CERTS/$f.pem"; done; } > "$bundle_ca"
    flatpak override --user --env=SSL_CERT_FILE="$bundle_ca" "$APP" && say "Multiplayer on school Wi-Fi: set up."
  else
    say "Couldn't set up multiplayer for school Wi-Fi (the game still works)."
  fi
  rm -f "$tmp"
fi

status "Done. Open \"Minecraft Education\" from your app menu."
say ""
say "First start: it downloads the game (about 1 GB), then asks you to sign in with your school account."
say "If it isn't in your app menu yet, log out and back in."
say "If it ever won't close: in a terminal, run  flatpak kill $APP"
