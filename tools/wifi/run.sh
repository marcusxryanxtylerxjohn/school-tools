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

[ "$GUI" = 1 ] || { say "=== School Wi-Fi setup ==="; say ""; }

# 1. Check NetworkManager is there
status "Checking this laptop..."
command -v nmcli >/dev/null 2>&1 || fail "This laptop doesn't use NetworkManager, so this can't set it up automatically." \
  "Set it up by hand in your Wi-Fi settings instead:" \
  "  Network: $SSID_5   Security: WPA2 Enterprise   Authentication: PEAP" \
  "  Inner authentication: MSCHAPv2   CA certificate: Education-CA   Domain: $SERVER_DOMAIN" \
  "  Username + password: your school login"
if [ "${DRY_RUN:-0}" != 1 ]; then
  nmcli -t -f RUNNING general 2>/dev/null | grep -q running || fail "NetworkManager isn't running."
  nmcli -t -f TYPE device 2>/dev/null | grep -qx wifi || fail "No Wi-Fi card found."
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

# 5. Try connecting if we're at school
if [ "${DRY_RUN:-0}" = 1 ]; then status "Dry run finished, nothing was changed."; exit 0; fi
status "Looking for the school network..."
visible=$(nmcli -t -f SSID device wifi list --rescan yes 2>/dev/null)
target=""
if printf '%s\n' "$visible" | grep -qxF "$SSID_5"; then target="$NAME_5"
elif printf '%s\n' "$visible" | grep -qxF "$SSID_24"; then target="$NAME_24"; fi

if [ -z "$target" ]; then
  status "Saved. School Wi-Fi isn't in range right now, it'll connect by itself when you're at school."
  exit 0
fi

status "Connecting to ${target#School } (up to 40 seconds)..."
if nmcli --wait 40 connection up "$target" >/dev/null 2>&1; then
  status "Connected to school Wi-Fi."
  say "If websites show security warnings, that's the school's web filter, not this setup."
else
  fail "Couldn't connect to school Wi-Fi." \
    "Most likely:" \
    " - Wrong username or password: fix it and $AGAIN." \
    " - Your school password EXPIRED: it can still work on Outlook/Teams but not on Wi-Fi." \
    "   Log into a school computer to change it (or ask IT), then $AGAIN." \
    " - Too many wrong tries can lock your account for a while. Wait 30 minutes before retrying."
fi
