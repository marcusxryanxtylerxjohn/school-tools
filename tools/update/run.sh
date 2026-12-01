#!/usr/bin/env bash
# Update School Tools: checks GitHub for a newer release and replaces this School Tools folder with it.
# What the tools set up lives in your home folder, not in here, so it isn't affected. Tool folders that
# aren't built in (see tools/SHIPPED) are carried over. A git checkout is left alone (use git pull).
set -u

GUI="${TOOL_GUI:-0}"
HERE="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(cd "$HERE/../.." && pwd)"
OWNER="marcusxryanxtylerxjohn"
REPO="school-tools"
LATEST_URL="https://github.com/$OWNER/$REPO/releases/latest"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
have()   { command -v "$1" >/dev/null 2>&1; }
version_ge() {   # is version $1 at least $2?
  [ -n "$1" ] && python3 -I -c 'import sys; v = lambda s: [int(x) for x in s.split(".") if x.isdigit()]; sys.exit(0 if v(sys.argv[1]) >= v(sys.argv[2]) else 1)' "$1" "$2"
}

# Can this laptop download from $1? 0 = yes, 1 = the school's web filter is in the way, 2 = can't reach it
check_reach() {
  curl -sSI -L -o /dev/null --connect-timeout 15 -m 30 "$1" 2>/dev/null && return 0
  if curl -skv -I -m 15 -o /dev/null "$1" 2>&1 | grep -i -E '^\*[[:space:]]+issuer:' \
       | grep -q -i -E 'School Internet Gateway|Department of Education'; then
    return 1
  fi
  return 2
}

current="$(tr -d '[:space:]' < "$APP_DIR/VERSION" 2>/dev/null)"
packaged="$(tr -d '[:space:]' < "$APP_DIR/PACKAGED" 2>/dev/null)"     # deb, rpm, appimage, or empty (the zip)
case "$packaged" in
  deb|rpm)  say "This copy: School Tools ${current:-?}, installed as a .$packaged package" ;;
  appimage) say "This copy: School Tools ${current:-?}, the AppImage ${APPIMAGE:-}" ;;
  *)        say "This copy: School Tools ${current:-?} in $APP_DIR" ;;
esac

if [ -z "$packaged" ]; then
  [ -d "$APP_DIR/.git" ] && fail "This copy of School Tools is a git checkout, so it isn't replaced. Update it with git instead:" \
    "  git -C \"$APP_DIR\" pull"
  [ -w "$APP_DIR" ] && [ -w "$(dirname "$APP_DIR")" ] || fail "Can't update: you don't have permission to change $APP_DIR."
fi
if [ "$packaged" = appimage ]; then
  [ -n "${APPIMAGE:-}" ] && [ -f "$APPIMAGE" ] || fail "Can't find the AppImage file to update. Download the newest one from:" "  $LATEST_URL"
  [ -w "$(dirname "$APPIMAGE")" ] || fail "Can't update: no permission to change $(dirname "$APPIMAGE"). Download the newest AppImage from:" "  $LATEST_URL"
fi
have curl || fail "This needs curl to check for updates, and it isn't installed."
have python3 || fail "This needs python3, which is missing."

status "Checking for a newer version..."
check_reach "$LATEST_URL"
case $? in
  1) fail "School Wi-Fi blocks this. Check for updates at home or on a phone hotspot instead." ;;
  2) fail "Can't reach GitHub to check for updates." "Check the internet works (try the Internet check tool) and try again." ;;
esac
# The "latest" page redirects to .../releases/tag/vX.Y (no GitHub API, so no rate limits on shared school internet)
tag="$(curl -sS -o /dev/null -m 20 -w '%{redirect_url}' "$LATEST_URL" | sed -n 's#.*/releases/tag/##p')"
latest="${tag#v}"
[ -n "$latest" ] || fail "Couldn't find the newest version on GitHub. Try again later."

if version_ge "$current" "$latest"; then
  status "You have the newest version ($current)."
  exit 0
fi

get() {   # get ASSET OUTFILE
  curl -sSfL --connect-timeout 20 --speed-limit 10240 --speed-time 60 --retry 2 --retry-delay 3 \
    -o "$2" "https://github.com/$OWNER/$REPO/releases/download/$tag/$1"
}

# --- .deb / .rpm: download the new package and open it in the software installer ---
if [ "$packaged" = deb ] || [ "$packaged" = rpm ]; then
  dl="$HOME/Downloads"; mkdir -p "$dl"
  file="$dl/school-tools-$latest.$packaged"
  status "Downloading School Tools $latest..."
  get "school-tools.$packaged" "$file.part" || { rm -f "$file.part"; fail "The download failed or got stuck. Try again (on school Wi-Fi, use a hotspot instead)."; }
  mv -f "$file.part" "$file"
  if [ "$packaged" = deb ]; then cmd="sudo apt install \"$file\""; else cmd="sudo dnf install \"$file\"   (openSUSE: sudo zypper install \"$file\")"; fi
  if have xdg-open && xdg-open "$file" >/dev/null 2>&1; then
    status "Downloaded School Tools $latest and opened it: click Install (it asks for your password), then reopen School Tools."
  else
    status "Downloaded School Tools $latest to your Downloads folder. Open it to install, or in a terminal type the command below."
  fi
  say "To install it from a terminal instead:"
  say "  $cmd"
  say "What's new: https://github.com/$OWNER/$REPO/releases/tag/$tag"
  exit 0
fi

# --- AppImage: download the new one and put it in place of this one ---
if [ "$packaged" = appimage ]; then
  case "$(uname -m)" in x86_64|amd64) arch=x86_64 ;; aarch64|arm64) arch=aarch64 ;; *) arch="$(uname -m)" ;; esac
  status "Downloading School Tools $latest..."
  new_file="$APPIMAGE.new-$$"
  get "school-tools-$arch.AppImage" "$new_file" || { rm -f "$new_file"; fail "The download failed or got stuck. Try again (on school Wi-Fi, use a hotspot instead)."; }
  # Must be a real program, not an error page
  [ "$(head -c 4 "$new_file" | od -An -c | tr -d ' ')" = '177ELF' ] || { rm -f "$new_file"; fail "The download was damaged. Try again."; }
  chmod +x "$new_file" && mv -f "$new_file" "$APPIMAGE" || { rm -f "$new_file"; fail "Couldn't replace $APPIMAGE."; }
  status "Updated to School Tools $latest. Close School Tools and open it again to use the new version."
  say "What's new: https://github.com/$OWNER/$REPO/releases/tag/$tag"
  exit 0
fi

# --- The zip: replace this folder ---
status "Downloading School Tools $latest..."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
get school-tools.zip "$tmp/school-tools.zip" \
  || fail "The download failed or got stuck. Try again (on school Wi-Fi, use a hotspot instead)."

# Unpack (keeping the scripts runnable) and make sure it really is School Tools
python3 -I - "$tmp/school-tools.zip" "$tmp/new" <<'EOF' || fail "The download was damaged. Try again."
import os, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
names = z.namelist()
if z.testzip() is not None or "school-tools/school-tools.py" not in names or not any(n.startswith("school-tools/tools/") for n in names):
    sys.exit(1)
for info in z.infolist():
    if info.filename.startswith("/") or ".." in info.filename.split("/"):
        sys.exit(1)
    path = z.extract(info, sys.argv[2])
    mode = info.external_attr >> 16
    if mode and not info.is_dir():
        os.chmod(path, mode & 0o777)
EOF
new="$tmp/new/school-tools"

# Carry over tools people added themselves (anything in tools/ that isn't built in)
shipped="$(grep -v -E '^\s*(#|$)' "$APP_DIR/tools/SHIPPED" 2>/dev/null)"
for d in "$APP_DIR"/tools/*/; do
  [ -d "$d" ] || continue
  n="$(basename "$d")"
  printf '%s\n' "$shipped" | grep -qxF "$n" && continue
  [ -e "$new/tools/$n" ] && continue
  cp -Rp "$d" "$new/tools/$n" && say "Kept your own tool: $n"
done

# Swap: copy the new version next to the old folder, then switch them (same disk, so it's instant)
staged="$APP_DIR.new-$$"; old="$APP_DIR.old-$$"
rm -rf "$staged"
cp -Rp "$new" "$staged" || { rm -rf "$staged"; fail "Couldn't copy the new version into place (disk full?)."; }
if mv "$APP_DIR" "$old"; then
  if ! mv "$staged" "$APP_DIR"; then
    mv "$old" "$APP_DIR"; rm -rf "$staged"
    fail "Couldn't switch to the new version, so the old one was put back."
  fi
else
  rm -rf "$staged"; fail "Couldn't replace $APP_DIR."
fi
rm -rf "$old"

status "Updated to School Tools $latest. Close School Tools and open it again to use the new version."
say "What's new: https://github.com/$OWNER/$REPO/releases/tag/$tag"
say "If you use OneDrive: in OneDrive, \"Update the OneDrive client\" gets a newer client when there is one."
