#!/usr/bin/env bash
# School apps: puts school websites (Outlook, Teams, Compass, Connect, ...) in the app menu.
# With Chrome / Chromium / Brave / Edge / Vivaldi each one opens in its own window like an app;
# with only Firefox they open in a new Firefox window. No root needed.
set -u

GUI="${TOOL_GUI:-0}"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
PREFIX="school-app-"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
have()   { command -v "$1" >/dev/null 2>&1; }
yes()    { [ "${1:-0}" = 1 ]; }

ACTION="${TOOL_ACTION:-add}"

remove_ours() {
  local n=0 f
  for f in "$APPS_DIR/$PREFIX"*.desktop; do
    [ -f "$f" ] && grep -q '^X-School-Tools=true' "$f" && rm -f "$f" && n=$((n + 1))
  done
  echo "$n"
}

if [ "$ACTION" = remove ]; then
  n=$(remove_ours)
  have update-desktop-database && update-desktop-database "$APPS_DIR" >/dev/null 2>&1
  if [ "$n" -gt 0 ]; then status "Removed $n school apps from the menu."; else status "There were no school apps in the menu."; fi
  exit 0
fi

# --- Which apps? (terminal: ask; app: the tick boxes) ---
if [ "$GUI" != 1 ] && [ -z "${TOOL_OUTLOOK:-}" ]; then
  say "Adding all the school apps. For Compass, type your school's Compass address"
  read -r -p "(like yourschool.compass.education, or leave empty to skip): " TOOL_COMPASS_ADDRESS
  TOOL_OUTLOOK=1 TOOL_TEAMS=1 TOOL_ONENOTE=1 TOOL_ONEDRIVE=1 TOOL_OFFICE=1 TOOL_CONNECT=1
  [ -n "$TOOL_COMPASS_ADDRESS" ] && TOOL_COMPASS=1 || TOOL_COMPASS=0
fi

# id|name|comment|url|icon|categories  (Compass is added below, its address is per school)
apps=()
yes "${TOOL_OUTLOOK:-0}"  && apps+=("outlook|Outlook|School email|https://outlook.office.com/mail/|internet-mail|Office;Email;")
yes "${TOOL_TEAMS:-0}"    && apps+=("teams|Teams|Classes, chats and meetings|https://teams.microsoft.com/|internet-group-chat|Office;")
yes "${TOOL_ONENOTE:-0}"  && apps+=("onenote|OneNote|Class notebooks|https://www.onenote.com/notebooks|accessories-text-editor|Office;")
yes "${TOOL_ONEDRIVE:-0}" && apps+=("onedrive|OneDrive|Your school files|https://www.office.com/launch/onedrive|folder-remote|Office;")
if yes "${TOOL_OFFICE:-0}"; then
  apps+=("word|Word (online)|Microsoft Word in the browser|https://www.office.com/launch/word|x-office-document|Office;WordProcessor;")
  apps+=("powerpoint|PowerPoint (online)|Microsoft PowerPoint in the browser|https://www.office.com/launch/powerpoint|x-office-presentation|Office;Presentation;")
  apps+=("excel|Excel (online)|Microsoft Excel in the browser|https://www.office.com/launch/excel|x-office-spreadsheet|Office;Spreadsheet;")
fi
yes "${TOOL_CONNECT:-0}"  && apps+=("connect|Connect|WA Department of Education Connect|https://connect.det.wa.edu.au/|applications-internet|Education;")
if yes "${TOOL_COMPASS:-0}"; then
  addr="${TOOL_COMPASS_ADDRESS:-}"
  addr="${addr#*://}"; addr="${addr%%/*}"; addr="$(printf '%s' "$addr" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
  [ -n "$addr" ] || fail "Type your school's Compass address (like yourschool.compass.education), or untick Compass."
  case "$addr" in *.compass.education) ;; *) addr="$addr.compass.education" ;; esac
  printf '%s' "$addr" | grep -qE '^[a-z0-9-]+(\.[a-z0-9-]+)*\.compass\.education$' \
    || fail "That doesn't look like a Compass address. It should look like yourschool.compass.education."
  apps+=("compass|Compass|Timetable, tasks and school news|https://$addr/|x-office-calendar|Education;")
fi
[ "${#apps[@]}" -gt 0 ] || fail "Tick at least one app."

# --- How to open them: an app window if possible ---
browser=""; kind=""
for b in google-chrome-stable google-chrome chromium chromium-browser brave-browser brave microsoft-edge-stable microsoft-edge vivaldi-stable vivaldi chrome iridium; do
  if have "$b"; then browser="$b"; kind=app; break; fi
done
if [ -z "$browser" ] && [ -x /snap/bin/chromium ]; then browser=/snap/bin/chromium; kind=app; fi
if [ -z "$browser" ] && have flatpak; then
  for id in com.google.Chrome org.chromium.Chromium com.brave.Browser com.microsoft.Edge com.vivaldi.Vivaldi; do
    if flatpak info "$id" >/dev/null 2>&1; then browser="flatpak run $id"; kind=app; break; fi
  done
fi
if [ -z "$browser" ]; then
  for b in firefox firefox-bin firefox-esr librewolf; do have "$b" && { browser="$b"; kind=firefox; break; }; done
  [ -z "$browser" ] && [ -x /snap/bin/firefox ] && { browser=/snap/bin/firefox; kind=firefox; }
  if [ -z "$browser" ] && have flatpak && flatpak info org.mozilla.firefox >/dev/null 2>&1; then browser="flatpak run org.mozilla.firefox"; kind=firefox; fi
fi
[ -n "$browser" ] || { browser="xdg-open"; kind=default; }

case "$kind" in
  app)     say "Opening them as app windows with: $browser" ;;
  firefox) say "Opening them in Firefox. (Install Chrome, Chromium or Brave if you want each one in its own app window.)" ;;
  *)       say "No browser found, using your default one." ;;
esac

# --- Write the menu entries ---
status "Adding school apps to the menu..."
mkdir -p "$APPS_DIR" || fail "Couldn't create $APPS_DIR"
for entry in "${apps[@]}"; do
  IFS='|' read -r id name comment url icon cats <<< "$entry"
  case "$kind" in
    app)     exec_line="$browser --app=$url --class=SchoolApp-$id"; wmclass="StartupWMClass=SchoolApp-$id" ;;
    firefox) exec_line="$browser --new-window $url"; wmclass="" ;;
    *)       exec_line="xdg-open $url"; wmclass="" ;;
  esac
  file="$APPS_DIR/$PREFIX$id.desktop"
  {
    echo "[Desktop Entry]"
    echo "Type=Application"
    echo "Name=$name"
    echo "Comment=$comment"
    echo "Exec=$exec_line"
    echo "Icon=$icon"
    echo "Terminal=false"
    echo "Categories=$cats"
    echo "Keywords=school;"
    [ -n "$wmclass" ] && echo "$wmclass"
    echo "X-School-Tools=true"
  } > "$file" || fail "Couldn't write $file"
  say "Added: $name"
done
have update-desktop-database && update-desktop-database "$APPS_DIR" >/dev/null 2>&1

if [ "${#apps[@]}" = 1 ]; then what="1 school app"; else what="${#apps[@]} school apps"; fi
status "Added $what. Find them in your app menu (under Office and Education)."
say "The first time, sign in with your school account; it stays signed in after that."
