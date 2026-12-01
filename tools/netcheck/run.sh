#!/usr/bin/env bash
# Internet check: works out why the internet isn't working and says it in plain words.
# Read-only: it doesn't change any settings.
set -u

GUI="${TOOL_GUI:-0}"
say()     { printf '%s\n' "$*"; }
status()  { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
have()    { command -v "$1" >/dev/null 2>&1; }
# problem "headline" ["explanation" ...]  -> stops with a red result
problem() { status "$1"; shift; for line in "$@"; do say "  $line"; done; exit 1; }

# 1. Are we connected to anything?
status "Checking the connection..."
dev=""; conn=""
if have nmcli; then
  while IFS=: read -r d type state name; do
    case "$type" in wifi|ethernet) ;; *) continue ;; esac
    case "$state" in connected*) dev="$d"; conn="$name"; break ;; esac
  done < <(nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null)

  if [ -z "$dev" ]; then
    wifi=$(nmcli -t -f TYPE,STATE,CONNECTION device 2>/dev/null | awk -F: '$1=="wifi" {print $2 ":" $3; exit}')
    case "$wifi" in
      connecting*)
        problem "Still trying to connect to ${wifi#*:}." \
          "If it stays stuck on this, the network is rejecting the login." \
          "For school Wi-Fi that usually means a wrong or EXPIRED password." \
          "Log into a school computer to check your password, then run School Wi-Fi again." ;;
    esac
    if [ "$(nmcli radio wifi 2>/dev/null)" = "disabled" ] || [ "${wifi%%:*}" = "unavailable" ]; then
      problem "Wi-Fi is turned off." "Turn it on from the network icon (or check for a Wi-Fi switch or Fn key on your laptop)."
    fi
    problem "Not connected to any network." "Click the network icon and pick a network."
  fi
  say "Network: $conn"
else
  say "(NetworkManager not found, skipping the network name check)"
fi

# 2. Did the network give us an address?
addr=$(ip -4 -o addr show ${dev:+dev "$dev"} scope global 2>/dev/null | awk '{print $4; exit}')
gw=$(ip -4 route show default 2>/dev/null | awk '{print $3; exit}')
if [ -z "$addr" ]; then
  problem "Connected to the network, but it didn't give this laptop an address." \
    "Try turning Wi-Fi off and on again." \
    "If it keeps happening, the network may be full or blocking new devices."
fi
say "Address: ${addr%/*}   Router: ${gw:-none}"
[ -n "$gw" ] || problem "Connected, but there's no way out to the internet from this network." \
  "Try reconnecting. If it keeps happening, the network itself has a problem."

# 3. Is the clock right? (a wrong date breaks every secure website)
year=$(date +%Y)
if [ "$year" -lt 2025 ]; then
  problem "Your laptop's date is wrong ($(date '+%d %b %Y'))." \
    "Secure websites refuse to work when the date is wrong." \
    "Fix it in your date and time settings (turn on automatic time)."
fi

# 4. Can we look up website names?
status "Checking websites can be found..."
if have getent && ! getent ahosts example.com >/dev/null 2>&1; then
  problem "Connected, but website names can't be looked up (DNS isn't working)." \
    "Try reconnecting to the network." \
    "If you set a custom DNS server in your network settings, try removing it."
fi
say "Looking up websites: OK"

# 5. Does a plain web page load, or is there a sign-in page in the way?
status "Checking a simple web page..."
if have curl; then
  read -r code redirect < <(curl -s -m 8 -o /dev/null -w '%{http_code} %{redirect_url}\n' \
    http://connectivitycheck.gstatic.com/generate_204 2>/dev/null; echo "000 ")
  case "$code" in
    204) say "Plain web pages: OK" ;;
    000) problem "Connected, but nothing gets through to the internet." \
           "The network may be down, or it's blocking this laptop." \
           "Try another network (like a phone hotspot) to compare." ;;
    *)   problem "This network wants you to sign in first." \
           "Open your browser and visit any website; a sign-in page should appear." \
           ${redirect:+"(It points to: $redirect)"} ;;
  esac
else
  say "(curl not installed, skipping the web page checks)"
  status "The connection looks fine (couldn't test web pages without curl)."
  exit 0
fi

# 6. Do secure (HTTPS) websites work, or is the school's filter in the way?
status "Checking secure websites..."
issuer=""
if have openssl; then
  issuer=$(echo | timeout 10 openssl s_client -connect www.google.com:443 -servername www.google.com 2>/dev/null \
           | openssl x509 -noout -issuer 2>/dev/null)
fi
filtered=0
case "$issuer" in *"School Internet Gateway"*|*"Department of Education"*) filtered=1 ;; esac

curl -s -m 10 -o /dev/null https://www.google.com 2>/dev/null; rc=$?
if [ "$filtered" = 1 ]; then
  say "The school's web filter is checking secure websites on this network."
  if [ "$rc" = 60 ]; then
    problem "Internet works, but secure websites will show security warnings here." \
      "That's the school's web filter, which this laptop doesn't trust yet." \
      "Use the \"Fix website warnings\" tool to make your browsers accept it."
  fi
elif [ "$rc" = 60 ]; then
  problem "Secure websites fail their security check." \
    "Check your laptop's date and time are correct." \
    "If you're on a school or work network, its web filter may need a certificate."
elif [ "$rc" != 0 ]; then
  problem "Plain web pages work, but secure websites don't load." \
    "The network might be blocking them. Try another network to compare."
fi
say "Secure websites: OK"

status "Internet works."
