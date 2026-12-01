#!/usr/bin/env bash
# Fix website warnings on school Wi-Fi.
# The school's web filter re-signs secure (HTTPS) websites with its own certificate.
# This adds (or removes) the school's certificate in your browsers so they accept it.
# Only your own browser profiles are changed; nothing system-wide, no root needed.
set -u

GUI="${TOOL_GUI:-0}"
HERE="$(cd "$(dirname "$0")" && pwd)"
CERT="$HERE/certs/schools-issuing-ca.pem"
CERT_SHA256="3B:AA:CE:2A:1A:87:1C:02:B8:6C:14:C8:3D:06:87:B6:31:49:C6:E8:66:3E:80:6A:7D:C4:AB:A0:11:66:C9:C6"
NICK="WA Education Schools-Issuing-CA (School Tools)"
EDU_APP="io.github.sircreativezhlm.EduLauncher"

say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
fail()   { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi; shift; for l in "$@"; do say "$l"; done; exit 1; }
run()    { if [ "${DRY_RUN:-0}" = 1 ]; then printf '[dry run] %s\n' "$*"; else "$@"; fi; }
have()   { command -v "$1" >/dev/null 2>&1; }

# --- What to do ---
ACTION="${TOOL_ACTION:-}"; CONSENT="${TOOL_CONSENT:-0}"
if [ "$GUI" != 1 ] && [ -z "$ACTION" ]; then
  read -r -p "Add or remove the school certificate? [add/remove]: " a
  case "$a" in add|a|install) ACTION=install ;; remove|r) ACTION=remove ;; esac
  if [ "$ACTION" = install ]; then
    say "This lets the school read your secure browsing while you're on school Wi-Fi."
    read -r -p "Continue? [y/N]: " c
    case "$c" in y|Y|yes) CONSENT=1 ;; esac
  fi
fi
[ "$ACTION" = install ] || [ "$ACTION" = remove ] || fail "Choose whether to add or remove the certificate."
[ "$ACTION" = remove ] || [ "$CONSENT" = 1 ] || fail "Tick the box to confirm you understand, then try again."

# --- Checks ---
have certutil || fail "This needs a small tool called certutil, which isn't installed." \
  "Install it, then try again:" \
  "  Ubuntu / Mint / Debian:  sudo apt install libnss3-tools" \
  "  Fedora:                  sudo dnf install nss-tools" \
  "  Arch / Manjaro:          sudo pacman -S nss" \
  "  openSUSE:                sudo zypper install mozilla-nss-tools" \
  "  Void:                    sudo xbps-install nss" \
  "  FreeBSD:                 sudo pkg install nss" \
  "  OpenBSD:                 doas pkg_add nss"
[ -f "$CERT" ] || fail "The certificate file is missing from School Tools. Get a fresh copy."
if have openssl; then
  fp=$(openssl x509 -in "$CERT" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2)
  [ "$fp" = "$CERT_SHA256" ] || fail "The certificate inside School Tools looks damaged or changed. Get a fresh copy."
fi

# --- Find browser certificate stores ---
# Firefox-type browsers keep one store per profile; Chrome, Chromium, Brave, Edge, Vivaldi share ~/.pki/nssdb
dbs=(); labels=()
add_db() { dbs+=("$1"); labels+=("$2"); }
for pattern in \
  "$HOME/.mozilla/firefox/*/" "$HOME/.config/mozilla/firefox/*/" \
  "$HOME/snap/firefox/common/.mozilla/firefox/*/" \
  "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox/*/" "$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox/*/" \
  "$HOME/.librewolf/*/" "$HOME/.var/app/io.gitlab.librewolf-community/.librewolf/*/" \
  "$HOME/.floorp/*/" "$HOME/.waterfox/*/"; do
  for d in $pattern; do
    [ -f "$d/cert9.db" ] && add_db "${d%/}" "Firefox-type browser (${d#"$HOME"/})"
  done
done

chromium_found=0
for b in google-chrome google-chrome-stable chromium chromium-browser brave brave-browser vivaldi vivaldi-stable microsoft-edge microsoft-edge-stable opera chrome iridium; do
  have "$b" && chromium_found=1
done
for d in google-chrome chromium BraveSoftware vivaldi microsoft-edge opera; do
  [ -d "$HOME/.config/$d" ] && chromium_found=1
done
if [ "$chromium_found" = 1 ] || [ -f "$HOME/.pki/nssdb/cert9.db" ]; then
  if [ ! -f "$HOME/.pki/nssdb/cert9.db" ] && [ "$ACTION" = install ]; then
    run mkdir -p "$HOME/.pki/nssdb" && run certutil -N -d "sql:$HOME/.pki/nssdb" --empty-password
  fi
  add_db "$HOME/.pki/nssdb" "Chrome / Chromium / Brave / Edge"
fi
[ -d "$HOME/snap/chromium" ] && { [ -f "$HOME/snap/chromium/current/.pki/nssdb/cert9.db" ] || [ "$ACTION" = install ]; } && {
  if [ ! -f "$HOME/snap/chromium/current/.pki/nssdb/cert9.db" ]; then
    run mkdir -p "$HOME/snap/chromium/current/.pki/nssdb" && run certutil -N -d "sql:$HOME/snap/chromium/current/.pki/nssdb" --empty-password
  fi
  add_db "$HOME/snap/chromium/current/.pki/nssdb" "Chromium (Snap)"
}
for app in com.google.Chrome org.chromium.Chromium com.brave.Browser com.microsoft.Edge com.vivaldi.Vivaldi; do
  [ -f "$HOME/.var/app/$app/.pki/nssdb/cert9.db" ] && add_db "$HOME/.var/app/$app/.pki/nssdb" "$app (Flatpak)"
done

# Find the school certificate in a store by its fingerprint, whatever it's called.
# Prints "nickname<TAB>trust" if found.
find_cert() {
  local db="$1" line nick trust
  while IFS= read -r line; do
    line="${line%"${line##*[![:space:]]}"}"          # certutil pads lines with spaces at the end
    [ -n "$line" ] || continue
    trust="${line##*[[:space:]]}"                      # last column: trust flags like C,,
    nick="${line%"$trust"}"; nick="${nick%"${nick##*[![:space:]]}"}"
    case "$nick" in ""|"Certificate Nickname"*) continue ;; esac
    if certutil -L -d "sql:$db" -n "$nick" -a 2>/dev/null </dev/null \
        | openssl x509 -noout -fingerprint -sha256 2>/dev/null | grep -q "=$CERT_SHA256\$"; then
      printf '%s\t%s\n' "$nick" "$trust"; return 0
    fi
  done < <(certutil -L -d "sql:$db" 2>/dev/null </dev/null | tail -n +4)
  return 1
}

# --- Do it ---
changed=0; already=0; failed=0
if [ "$ACTION" = install ]; then status "Adding the school certificate to your browsers..."; else status "Removing the school certificate from your browsers..."; fi
[ "${#dbs[@]}" -gt 0 ] || say "No supported browsers found (Firefox, Chrome, Chromium, Brave, Edge, Vivaldi)."

for i in "${!dbs[@]}"; do
  db="${dbs[$i]}"; label="${labels[$i]}"
  found="$(find_cert "$db")"; nick="${found%%$'\t'*}"; trust="${found#*$'\t'}"
  if [ "$ACTION" = install ]; then
    if [ -n "$found" ]; then
      case "${trust%%,*}" in
        *C*) say "Already added: $label"; already=$((already + 1)) ;;
        *)   if run certutil -M -d "sql:$db" -n "$nick" -t "C,," </dev/null; then
               say "Added: $label"; changed=$((changed + 1))
             else say "Couldn't change: $label"; failed=$((failed + 1)); fi ;;
      esac
    elif run certutil -A -d "sql:$db" -n "$NICK" -t "C,," -a -i "$CERT" </dev/null; then
      say "Added: $label"; changed=$((changed + 1))
    else
      say "Couldn't add: $label (if this browser has a primary password, add it by hand in its settings)"
      failed=$((failed + 1))
    fi
  else
    if [ -z "$found" ]; then
      say "Not there: $label"
    elif run certutil -D -d "sql:$db" -n "$nick" </dev/null; then
      say "Removed: $label"; changed=$((changed + 1))
    else
      say "Couldn't remove: $label"; failed=$((failed + 1))
    fi
  fi
done

# --- Minecraft Education (EduLauncher), if installed: same fix for its multiplayer ---
EDU_BUNDLE="$HOME/.var/app/$EDU_APP/config/school-ca-bundle.pem"
if have flatpak && flatpak info "$EDU_APP" >/dev/null 2>&1; then
  if [ "$ACTION" = install ]; then
    tmp="$(mktemp)"
    if flatpak run --command=cat "$EDU_APP" /etc/ssl/certs/ca-certificates.crt > "$tmp" 2>/dev/null && grep -q 'BEGIN CERTIFICATE' "$tmp"; then
      { cat "$tmp"; echo; for f in schools-issuing-ca education-subca2 education-ca; do cat "$HERE/certs/$f.pem"; done; } > "$tmp.new"
      run mkdir -p "$(dirname "$EDU_BUNDLE")"
      run mv -f "$tmp.new" "$EDU_BUNDLE"
      run flatpak override --user --env=SSL_CERT_FILE="$EDU_BUNDLE" "$EDU_APP"
      say "Added: Minecraft Education (EduLauncher), fixes multiplayer on school Wi-Fi"; changed=$((changed + 1))
    else
      say "Couldn't update Minecraft Education (EduLauncher)"; failed=$((failed + 1))
    fi
    command rm -f "$tmp" "$tmp.new"
  else
    run flatpak override --user --unset-env=SSL_CERT_FILE "$EDU_APP"
    run rm -f "$EDU_BUNDLE"
    say "Removed: Minecraft Education (EduLauncher)"; changed=$((changed + 1))
  fi
fi

# --- Result ---
say ""
say "Other apps (not browsers) may still show certificate errors on school Wi-Fi."
total=$((changed + already))
if [ "$failed" -gt 0 ] && [ "$total" -eq 0 ]; then
  fail "Couldn't change any browser. See the details below."
elif [ "$ACTION" = install ] && [ "$total" -eq 0 ]; then
  fail "No supported browsers found." "Supported: Firefox, Chrome, Chromium, Brave, Edge, Vivaldi (normal, Snap or Flatpak)."
elif [ "$ACTION" = install ]; then
  status "Done. Restart your browser, then secure websites should work on school Wi-Fi."
elif [ "$changed" -eq 0 ]; then
  status "The school certificate wasn't added anywhere, nothing to remove."
else
  status "Removed. Restart your browser for it to take effect."
fi
