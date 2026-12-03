#!/usr/bin/env bash
# School Wi-Fi setup for Linux (WIRELESS-5 / WIRELESS-2.4)
# Works on any distro that uses NetworkManager (Ubuntu, Mint, Fedora, Arch, Debian, Gentoo, ...).
#
# Two ways to use it:
#   - From the School Tools app (it passes TOOL_USERNAME / TOOL_PASSWORD)
#   - In a terminal:  bash run.sh   (it asks for your username and password)
#
# It saves two Wi-Fi profiles. Your password is only stored in NetworkManager on this laptop.

set -u

SSID_5="WIRELESS-5"
SSID_24="WIRELESS-2.4"
NAME_5="School WIRELESS-5"
NAME_24="School WIRELESS-2.4"
SERVER_DOMAIN="schools.internal"   # the school's login server must have a name ending in this
CA_SHA256="CE:2E:CB:C0:9D:60:75:5D:9B:84:A3:4D:00:B6:B7:C7:48:AA:C5:B6:7E:E4:13:3B:2A:F5:68:9A:65:ED:66:98"

# The school's Wi-Fi certificate (Education-CA). It's public, not a secret: it lets your
# laptop check it's talking to the real school network before sending your password.
CA_PEM='-----BEGIN CERTIFICATE-----
MIIFCTCCAvGgAwIBAgIQUTybwF5A6ZtMMMzKnJYDaTANBgkqhkiG9w0BAQ0FADAX
MRUwEwYDVQQDEwxFZHVjYXRpb24tQ0EwHhcNMTYxMDEzMDM0MDM5WhcNMzYxMDEz
MDM1MDM4WjAXMRUwEwYDVQQDEwxFZHVjYXRpb24tQ0EwggIiMA0GCSqGSIb3DQEB
AQUAA4ICDwAwggIKAoICAQDGowkYeiKOlShesgEQPZ00rA8EBGJOpEEAoX/kKykZ
IpvVS2/ft9nutydt3HT7aZvftq6O065XXIsfyueZi7cUFCsT6J5rqtCNXfhPqOT5
mdFFGUIi+GbvOrVOE8n8d5rTkEwzeMWaZ8ViM+1NgBqja9k6p6vC3Z70I7Vkkan5
5JJXfbOBxTEZS0hCV6V9QML1vB/X1ziclHTti2SJrP3TR3Hjfekq5RlfLUonnGNl
vfCfAQOgUu6gfs6ePVD/EVCucwefuAJ9QlICDqNGimtnwUte3poRRc1zHynxOfL3
9zh9g64PxXHrzuIjXzK2WlZ74zc1MGtY4/loFiSnC/Fb66L2MMoYTi/TGMUNvp/I
31BY6ajrktQrDj5XhanyppKcztjS50p2Fj2WOwbXRW3HxKbdD8s+wmdXoc8LxCtN
fVWYnbEvGIiYYgEFokK65DmxLBpHphehteL7gDhoYVfXfKkhyYgIzknWNOjB3Zhu
oxTDIlZD6CeBckNTyoHFv57mH0OnhxrkwsrEtNp9jFp/dqbjuLTKDB3XaIqwLECD
v8olnDYYgJjfjL1lJg5Wt9ZZXJ8VF2xyUa16T8QLeask4yoAwcz/CU8h6elQ2M+v
xPGPQp/tw1gQdTOADTaRlxDsy6XmSz6BqrgE8DdIZBnxV7Cmf/3eIaFH7WwWrps9
tQIDAQABo1EwTzALBgNVHQ8EBAMCAYYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4E
FgQUG89pjI9+CE9Y7mpcrKmEb7+LPk8wEAYJKwYBBAGCNxUBBAMCAQAwDQYJKoZI
hvcNAQENBQADggIBAAntRecLh1YR8MTKy649truhMqqT/xQQNA439HQ1ET5Y+XR7
abPCmjCQ3FQtJuKEAIs3ZLdpbJ2JJe75Gk0PxFktf92cY5ow2VMBKi7bud4Xh57R
j2SBVWfAvhjt7L6uPWr8u7/TxRQEYv8RtWvSSmIgfOIdYCvqVWvXnp3XX4FzWl5r
ethPqpXsaPhazEMGND11CVGulBbC68JReusark+ct9D32bFei524w+AbJywy5GiA
r3BwGC5nxQ/5TzXNtcR8K7R6l4uSdETx43+Yt5OJxj17YXa6/Hw6naVJPbpbK/9a
zmGeyPjbhXnpU1QwmEUiNonL7p/s46R0rfFkhLXk2HOX2v41dz3d+Q5uSsevW+LW
rDgRzMEhB3pyn3mOwUaMmaMGEXaUnM9rAdEI21NQvt8a5GmMrN+1fDnJruguLhi6
g7rZSKHauDFaQKKZmijH7XVjRt3WigzCTDxCnZwytKg2QK8Hstzz/dYKtIXGOFZr
TAiabODIakagzLDBrOK2EjxVL6RPi24htIL0xWVVwzABAPVwNITy3IZIuscJcxEP
BtrB19Hr+KdeiOqu11KD+pQKs9C/K5oNCwqzOuYGyB/Y2WpGm3JvQpw82Gy+eFrA
BVBthuKNCtoe5fwdZ7K1HLd7cPY6LOtCudXkTvAOo0wsu5XcxKiKkhrGbKW2
-----END CERTIFICATE-----'

GUI="${TOOL_GUI:-0}"
if [ "$GUI" = 1 ]; then AGAIN="click \"Set up Wi-Fi\" again"; else AGAIN="run this script again"; fi

say()    { printf '%s\n' "$*"; }
# status: the one-line progress message (the app shows it as the headline)
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '%s\n' "$*"; fi; }
# fail "headline" ["more detail" ...]
fail() {
  if [ "$GUI" = 1 ]; then printf '@status %s\n' "$1"; else printf '\nERROR: %s\n' "$1" >&2; fi
  shift; for line in "$@"; do say "$line"; done
  exit 1
}
run()  { if [ "${DRY_RUN:-0}" = 1 ]; then printf '[dry run] %s\n' "$*"; else "$@"; fi; }
have() { command -v "$1" >/dev/null 2>&1; }

# Extra checks (other Wi-Fi programs, iwd, reading the Wi-Fi log). Optional, so a copy of
# this script on its own still works.
HERE="$(cd "$(dirname "$0")" && pwd)"
CHECKS=0
if [ -r "$HERE/wifi-checks.sh" ]; then . "$HERE/wifi-checks.sh" && CHECKS=1; fi

[ "$GUI" = 1 ] || { say "=== School Wi-Fi setup ==="; say ""; }

# Command that switches this laptop over to NetworkManager, turning off what runs instead ($@)
switch_to_nm_cmd() {
  local off=""
  [ $# -gt 0 ] && off="$(conflict_fix_cmd "$@") && "
  if has_systemd; then printf '%ssudo systemctl enable --now NetworkManager\n' "$off"
  elif have rc-service; then printf '%ssudo rc-update add NetworkManager default; sudo rc-service NetworkManager start\n' "$off"
  else printf '%sTurn on the NetworkManager service\n' "$off"; fi
}

# 1. Check NetworkManager is there
status "Checking this laptop..."
if ! have nmcli; then
  how=""
  if [ "$CHECKS" = 1 ]; then
    if have pacman; then how="sudo pacman -S --needed networkmanager"
    elif have apt; then how="sudo apt install network-manager"
    elif have dnf; then how="sudo dnf install NetworkManager-wifi"
    elif have zypper; then how="sudo zypper install NetworkManager"
    elif have xbps-install; then how="sudo xbps-install -S NetworkManager"
    fi
    others=$(wifi_conflicts wpa_supplicant 0 | cut -d'|' -f1)
    # shellcheck disable=SC2086
    [ -n "$how" ] && how="$how && $(switch_to_nm_cmd $others)"
  fi
  fail "This laptop doesn't use NetworkManager, so this can't set it up automatically." \
    ${how:+"Easiest: install NetworkManager by running this in a terminal, then $AGAIN:" "  $how" \
            "(Afterwards pick your home Wi-Fi again from the network icon.)" "Or:"} \
    "Set it up by hand in your Wi-Fi settings instead:" \
    "  Network: $SSID_5   Security: WPA2 Enterprise   Authentication: PEAP" \
    "  Inner authentication: MSCHAPv2   CA certificate: Education-CA   Domain: $SERVER_DOMAIN" \
    "  Username + password: your school login"
fi
BACKEND=wpa_supplicant; CONFLICTS=""
if [ "${DRY_RUN:-0}" != 1 ]; then
  if ! nmcli -t -f RUNNING general 2>/dev/null | grep -q running; then
    if [ "$CHECKS" = 1 ]; then
      others=$(wifi_conflicts "$(nm_wifi_backend)" 0 | cut -d'|' -f1)
      # shellcheck disable=SC2086
      fail "NetworkManager isn't running, and School Wi-Fi needs it." \
        ${others:+"This laptop runs its network with $(printf '%s\n' "$others" | sed 's/\.service$//' | paste -sd, - | sed 's/,/, /g') instead."} \
        "To switch to NetworkManager, run this once in a terminal, then $AGAIN:" \
        "  $(switch_to_nm_cmd $others)" \
        "(Afterwards pick your home Wi-Fi again from the network icon.)"
    fi
    fail "NetworkManager isn't running."
  fi
  nmcli -t -f TYPE device 2>/dev/null | grep -qx wifi || fail "No Wi-Fi card found."
  if [ "$CHECKS" = 1 ]; then
    BACKEND=$(nm_wifi_backend)
    CONFLICTS=$(wifi_conflicts "$BACKEND" 1)
  fi
fi

# 2. Save the certificate somewhere NetworkManager can read it
if [ "$(id -u)" = 0 ]; then
  CA_DIR="/usr/local/share/school-wifi"
else
  CA_DIR="$HOME/.cert/school-wifi"   # ~/.cert is the folder Fedora/SELinux lets NetworkManager read
fi
CA_FILE="$CA_DIR/Education-CA.pem"
if [ "${DRY_RUN:-0}" != 1 ]; then
  mkdir -p "$CA_DIR" || fail "Couldn't create $CA_DIR"
  printf '%s\n' "$CA_PEM" > "$CA_FILE" || fail "Couldn't write $CA_FILE"
  chmod 644 "$CA_FILE"
  command -v restorecon >/dev/null 2>&1 && restorecon -R "$CA_DIR" 2>/dev/null
  if command -v openssl >/dev/null 2>&1; then
    fp=$(openssl x509 -in "$CA_FILE" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2)
    [ "$fp" = "$CA_SHA256" ] || fail "The school certificate inside this tool looks damaged or changed." "Get a fresh copy of School Tools."
  fi
fi

# 3. Get the login: from the app, or by asking in the terminal
if [ "$GUI" = 1 ] || [ -n "${TOOL_USERNAME:-}${TOOL_PASSWORD:-}" ]; then
  USERNAME="${TOOL_USERNAME:-}"; PASS1="${TOOL_PASSWORD:-}"
  unset TOOL_PASSWORD
  USERNAME="${USERNAME//[[:space:]]/}"
  [ -n "$USERNAME" ] || fail "Enter your school username."
  [ -n "$PASS1" ] || fail "Enter your school password."
else
  say "Use your normal school login (the one for school computers)."
  while :; do
    read -r -p "School username (like firstname.lastname): " USERNAME
    USERNAME="${USERNAME//[[:space:]]/}"
    [ -n "$USERNAME" ] && break
    say "Username can't be empty."
  done
  while :; do
    read -r -s -p "School password (hidden while you type): " PASS1; echo
    read -r -s -p "Type it again: " PASS2; echo
    if [ -z "$PASS1" ]; then say "Password can't be empty."; continue; fi
    [ "$PASS1" = "$PASS2" ] && break
    say "They didn't match, try again."
  done
  unset PASS2
fi

# 4. Create (or replace) the two profiles
make_profile() {
  local name="$1" ssid="$2" prio="$3"
  if nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$name"; then
    run nmcli connection delete "$name" >/dev/null
  fi
  run nmcli connection add type wifi con-name "$name" ssid "$ssid" \
    wifi-sec.key-mgmt wpa-eap \
    802-1x.eap peap \
    802-1x.phase2-auth mschapv2 \
    802-1x.identity "$USERNAME" \
    802-1x.ca-cert "$CA_FILE" \
    802-1x.domain-suffix-match "$SERVER_DOMAIN" \
    802-1x.password-flags 0 \
    connection.autoconnect yes \
    connection.autoconnect-priority "$prio" >/dev/null \
    || fail "This account isn't allowed to change Wi-Fi settings." \
            "Ask whoever set up the laptop, or run it in a terminal with: sudo bash $0"
  if [ "${DRY_RUN:-0}" = 1 ]; then
    printf '[dry run] nmcli connection modify %q 802-1x.password <hidden, %d chars>\n' "$name" "${#PASS1}"
  else
    nmcli connection modify "$name" 802-1x.password "$PASS1" || fail "Couldn't save the password."
  fi
}
status "Saving Wi-Fi profiles..."
make_profile "$NAME_5" "$SSID_5" 10
make_profile "$NAME_24" "$SSID_24" 5
unset PASS1
say "Saved \"$NAME_5\" and \"$NAME_24\" (username: $USERNAME)."

# 5. Things on this laptop that stop school Wi-Fi working (seen on Arch especially)
if [ "$BACKEND" = iwd ]; then
  fix="$IWD_FIX"
  if ! have wpa_supplicant && [ ! -x /usr/bin/wpa_supplicant ] && [ ! -x /usr/sbin/wpa_supplicant ]; then
    if have pacman; then fix="sudo pacman -S --needed wpa_supplicant && $fix"
    else fix="(install the wpa_supplicant package first) $fix"; fi
  fi
  fail "Saved, but one more step is needed: this laptop's Wi-Fi runs through iwd." \
    "NetworkManager can't log into school Wi-Fi through iwd. Switch it to the standard wpa_supplicant" \
    "by running this once in a terminal (your other Wi-Fi networks keep working):" \
    "  $fix" \
    "After that, school Wi-Fi connects by itself when you're at school."
fi
if [ -n "$CONFLICTS" ]; then
  say ""
  say "Other programs are controlling Wi-Fi at the same time as NetworkManager:"
  printf '%s\n' "$CONFLICTS" | while IFS='|' read -r _ what; do say "  - $what"; done
  say "Two of them at once makes Wi-Fi drop out or fail to log in. Turn the extra ones off once in a terminal:"
  # shellcheck disable=SC2046
  say "  $(conflict_fix_cmd $(printf '%s\n' "$CONFLICTS" | cut -d'|' -f1))"
  say ""
fi
conflict_status() {
  [ -n "$CONFLICTS" ] || exit 0
  fail "$1 But first turn off the other Wi-Fi programs (the command is in Details)."
}

# 6. Try connecting if we're at school
if [ "${DRY_RUN:-0}" = 1 ]; then status "Dry run finished, nothing was changed."; exit 0; fi
status "Looking for the school network..."
visible=$(nmcli -t -f SSID device wifi list --rescan yes 2>/dev/null)
target=""
if printf '%s\n' "$visible" | grep -qxF "$SSID_5"; then target="$NAME_5"
elif printf '%s\n' "$visible" | grep -qxF "$SSID_24"; then target="$NAME_24"; fi

if [ -z "$target" ]; then
  status "Saved. School Wi-Fi isn't in range right now, it'll connect by itself when you're at school."
  conflict_status "Saved, it'll connect by itself at school."
  exit 0
fi

status "Connecting to ${target#School } (up to 40 seconds)..."
started=$(date +%s)
if out=$(nmcli --wait 40 connection up "$target" 2>&1); then
  status "Connected to school Wi-Fi."
  say "If websites show security warnings, that's the school's web filter, not this setup."
  conflict_status "Connected to school Wi-Fi for now."
  exit 0
fi

# It failed: find out why from the Wi-Fi log, if this account can read it
WHY=""; WHY_KIND=""; log=""
if [ "$CHECKS" = 1 ] && can_read_journal; then
  sleep 1
  log=$(wifi_log_since "@$((started - 5))" | scrub "$USERNAME")
fi
if [ "$CHECKS" = 1 ]; then
  explain_wifi_log <<< "$log
$out"
fi
password_help=(" - Wrong username or password: fix it and $AGAIN."
  " - Your school password EXPIRED: it can still work on Outlook/Teams but not on Wi-Fi."
  "   Log into a school computer to change it (or ask IT), then $AGAIN."
  " - Too many wrong tries can lock your account for a while. Wait 30 minutes before retrying.")
case "$WHY_KIND" in
  login)    lines=("Most likely:" "${password_help[@]}") ;;
  expired)  lines=("Log into a school computer to change it (or ask IT), then $AGAIN.") ;;
  disabled) lines=("Ask the school's IT people about it.") ;;
  date)     lines=("Turn on automatic date and time in your settings, then $AGAIN.") ;;
  cert)     lines=("The school may have changed its Wi-Fi certificate. Use \"Update School Tools\", then $AGAIN."
                   "If it still happens, send the Details to whoever's helping you.") ;;
  cert-file) lines=("Send the Details to whoever's helping you.") ;;
  iwd)      lines=("Run this once in a terminal, then $AGAIN:" "  $IWD_FIX") ;;
  stuck|noreply)
            lines=("Try again closer to a Wi-Fi access point."
                   "If it keeps happening on this laptop only, it's probably its Wi-Fi card or driver:"
                   "send the Details to whoever's helping you.") ;;
  address)  lines=("Turn Wi-Fi off and on again. If other laptops are fine, send the Details to whoever's helping you.") ;;
  notfound) lines=("Move closer to a Wi-Fi access point and $AGAIN.") ;;
  tls)      lines=("Send the Details to whoever's helping you.") ;;
  *)        lines=("Most likely:" "${password_help[@]}") ;;
esac
[ -n "$CONFLICTS" ] && lines+=("" "Also turn off the other Wi-Fi programs listed above first, they get in the way.")
[ -n "$out" ] && lines+=("" "NetworkManager said: $(printf '%s' "$out" | scrub "$USERNAME" 2>/dev/null || printf '%s' "$out")")
if [ -n "$log" ]; then
  lines+=("" "Wi-Fi log from this attempt (for whoever's helping you, username hidden):")
  while IFS= read -r l; do lines+=("  $l"); done < <(printf '%s\n' "$log" | tail -n 40)
elif [ "$CHECKS" = 1 ] && have journalctl && ! can_read_journal; then
  lines+=("" "For more detail for whoever's helping you, run \"Internet check\" in a terminal with: sudo bash \"$HERE/../netcheck/run.sh\"")
fi
fail "Couldn't connect to school Wi-Fi.${WHY:+ $WHY}" "${lines[@]}"
