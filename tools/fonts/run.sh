#!/usr/bin/env bash
# School document fonts: installs free fonts with exactly the same letter sizes as the Microsoft
# fonts teachers use, so Word/PowerPoint files keep their layout in LibreOffice.
#   Calibri -> Carlito   Cambria -> Caladea   Georgia -> Gelasio
#   Arial -> Liberation Sans   Times New Roman -> Liberation Serif   Courier New -> Liberation Mono
# Installs just for this user (no root). All fonts are free (SIL Open Font License).
set -u

GUI="${TOOL_GUI:-0}"
HERE="$(cd "$(dirname "$0")" && pwd)"
FONT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/school-tools"
ALIAS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/fontconfig/conf.d/60-school-tools-metric-aliases.conf"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
have()   { command -v "$1" >/dev/null 2>&1; }

ACTION="${TOOL_ACTION:-install}"
have fc-list || fail "This laptop doesn't have fontconfig (fc-list), so fonts can't be checked." "Most desktops have it; install the 'fontconfig' package."

refresh() { have fc-cache && fc-cache -f "${XDG_DATA_HOME:-$HOME/.local/share}/fonts" >/dev/null 2>&1; }

if [ "$ACTION" = remove ]; then
  if [ -d "$FONT_DIR" ] || [ -f "$ALIAS_FILE" ]; then
    rm -rf "$FONT_DIR"; rm -f "$ALIAS_FILE"; refresh
    status "Removed the school fonts. Restart LibreOffice for it to take effect."
  else
    status "The school fonts weren't installed, nothing to remove."
  fi
  exit 0
fi

# --- Check the bundled files are intact ---
if have python3; then
  python3 -I - "$HERE/files" "$HERE/SHA256SUMS" <<'EOF' || fail "Some font files in School Tools are damaged or missing. Get a fresh copy."
import hashlib, os, sys
base, sums = sys.argv[1], sys.argv[2]
for line in open(sums):
    want, name = line.split(None, 1)
    name = name.strip().lstrip("*")
    with open(os.path.join(base, name), "rb") as f:
        if hashlib.sha256(f.read()).hexdigest() != want:
            sys.exit(1)
EOF
fi

# --- Install the families this laptop is missing ---
status "Installing fonts..."
# group|family to check|what it stands in for
groups=(
  "carlito|Carlito|Calibri (Word's usual font)"
  "caladea|Caladea|Cambria"
  "gelasio|Gelasio|Georgia"
  "liberation|Liberation Sans|Arial, Times New Roman and Courier New"
)
added=0
for g in "${groups[@]}"; do
  IFS='|' read -r dir family standin <<< "$g"
  # Already on the system (not from us)? Then leave it alone.
  if fc-list ":family=$family" file 2>/dev/null | grep -v -F "$FONT_DIR" | grep -q .; then
    say "Already have $family (for $standin)"
    continue
  fi
  if [ -d "$FONT_DIR/$dir" ] && fc-list ":family=$family" file 2>/dev/null | grep -q -F "$FONT_DIR"; then
    say "Already installed $family (for $standin)"
    continue
  fi
  mkdir -p "$FONT_DIR/$dir" || fail "Couldn't create $FONT_DIR"
  cp -f "$HERE/files/$dir/"* "$FONT_DIR/$dir/" || fail "Couldn't copy the $family fonts."
  say "Installed $family (for $standin)"
  added=$((added + 1))
done

# Tell fontconfig to use them in place of the Microsoft fonts (most systems already do this,
# this just makes sure)
mkdir -p "$(dirname "$ALIAS_FILE")"
{
  echo '<?xml version="1.0"?>'
  echo '<!DOCTYPE fontconfig SYSTEM "fonts.dtd">'
  echo '<!-- Added by School Tools: free fonts with the same letter sizes as the Microsoft ones -->'
  echo '<fontconfig>'
  for pair in "Calibri:Carlito" "Cambria:Caladea" "Georgia:Gelasio" "Arial:Liberation Sans" \
              "Times New Roman:Liberation Serif" "Courier New:Liberation Mono"; do
    echo "  <alias binding=\"same\"><family>${pair%%:*}</family><accept><family>${pair#*:}</family></accept></alias>"
  done
  echo '</fontconfig>'
} > "$ALIAS_FILE" || fail "Couldn't write $ALIAS_FILE"
refresh

# --- Check it worked ---
say ""
say "When a document uses...        it now shows as:"
ok=1
for pair in "Calibri:Carlito" "Cambria:Caladea" "Georgia:Gelasio" "Arial:Liberation Sans" \
            "Times New Roman:Liberation Serif" "Courier New:Liberation Mono"; do
  want="${pair#*:}"; got="$(fc-match "${pair%%:*}" family 2>/dev/null | cut -d, -f1)"
  mark="OK"; [ "$got" = "$want" ] || { mark="not matched"; ok=0; }
  printf '  %-30s %s (%s)\n' "${pair%%:*}" "$got" "$mark"
done
say ""
say "Newer Word files may use Aptos, which has no free look-alike yet; those will use a similar font."

if [ "$ok" = 1 ]; then
  if [ "$added" -gt 0 ]; then status "Done. Restart LibreOffice, and school documents keep their layout."
  else status "All the school fonts were already set up."; fi
else
  fail "Installed, but some fonts aren't being used yet. Log out and back in, then run this again to check."
fi
