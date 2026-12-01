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
if [ -z "$bundle" ]; then
  [ "$GITHUB_OWNER" != "__GITHUB_OWNER__" ] || fail "This copy of School Tools doesn't know where to download from yet." \
    "Put $file_name in your Downloads folder and try again."
  cache="$HOME/.cache/school-tools"; mkdir -p "$cache"
  bundle="$cache/$file_name"; url="$RELEASE_URL/$file_name"
  have curl || have wget || fail "This needs curl or wget to download, and neither is installed."
  total=""
  have curl && total=$(curl -sSIL -m 20 "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:" {n=$2} END {print n}')
  status "Downloading the launcher..."
  if have curl; then curl -sSfL -o "$bundle.part" "$url" & else wget -q -O "$bundle.part" "$url" & fi
  dl=$!
  while kill -0 "$dl" 2>/dev/null; do
    sleep 2
    got=$(stat -c %s "$bundle.part" 2>/dev/null || echo 0)
    if [ -n "$total" ] && [ "$total" -gt 0 ]; then
      status "Downloading the launcher... $((got * 100 / total))% of $((total / 1048576)) MB"
    else
      status "Downloading the launcher... $((got / 1048576)) MB"
    fi
  done
  wait "$dl" || { rm -f "$bundle.part"; fail "The download failed." "Check the internet works (try the Internet check tool) and try again." "Download link: $url"; }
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
  fail "Installing failed. See the details below."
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
