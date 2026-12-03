#!/usr/bin/env bash
# Internet check: works out why the internet isn't working and says it in plain words.
# Read-only: it doesn't change any settings.
set -u

GUI="${TOOL_GUI:-0}"
say()     { printf '%s\n' "$*"; }
status()  { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
have()    { command -v "$1" >/dev/null 2>&1; }
# problem "headline" ["explanation" ...]  -> stops with a red result
problem() {
  status "$1"; shift; for line in "$@"; do say "  $line"; done
  [ ${#LATER[@]} -gt 0 ] && { say ""; for line in "${LATER[@]}"; do say "  $line"; done; }
  exit 1
}

# Shared Wi-Fi checks (other programs fighting over Wi-Fi, iwd, the Wi-Fi log). At the end
# it adds technical details for whoever's helping, so "Copy" gives them everything.
HERE="$(cd "$(dirname "$0")" && pwd)"
CHECKS=0
if [ -r "$HERE/../wifi/wifi-checks.sh" ]; then . "$HERE/../wifi/wifi-checks.sh" && CHECKS=1; fi

# Numbers for whoever's helping (signal, lost messages, DNS and website timings), shown at the end
MEASURED=()
measured() { MEASURED+=("$*"); }
on_exit() {
  if [ ${#MEASURED[@]} -gt 0 ]; then
    say ""; say "--- Connection measurements (for whoever's helping you) ---"
    for line in "${MEASURED[@]}"; do say "$line"; done
  fi
  [ "$CHECKS" = 1 ] && wifi_report
}
trap on_exit EXIT
ms_now() { local t; t=$(date +%s%3N 2>/dev/null); case "$t" in *[!0-9]*|"") echo "$(( $(date +%s) * 1000 ))" ;; *) echo "$t" ;; esac; }

nm_ok=0
have nmcli && nmcli -t -f RUNNING general 2>/dev/null | grep -qx running && nm_ok=1

# 0. Problems that don't stop the internet right now but break school Wi-Fi or make it drop out
LATER=(); LATER_HEAD=""
# slow "headline" "explanation" ...  -> something that makes the internet slow or flaky, shown at the end
slow() { [ -n "$LATER_HEAD" ] || LATER_HEAD="$1"; shift; [ ${#LATER[@]} -gt 0 ] && LATER+=(""); LATER+=("$@"); }
if [ "$CHECKS" = 1 ] && [ "$nm_ok" = 1 ]; then
  backend=$(nm_wifi_backend)
  conflicts=$(wifi_conflicts "$backend" 1)
  if [ -n "$conflicts" ]; then
    LATER_HEAD="Internet works right now, but Wi-Fi may keep dropping out."
    LATER+=("Other programs are controlling Wi-Fi at the same time as NetworkManager:")
    while IFS='|' read -r _ what; do LATER+=("  - $what"); done <<< "$conflicts"
    # shellcheck disable=SC2046
    LATER+=("Turn the extra ones off once in a terminal:" "  $(conflict_fix_cmd $(printf '%s\n' "$conflicts" | cut -d'|' -f1))")
  fi
  if [ "$backend" = iwd ]; then
    [ -n "$LATER_HEAD" ] || LATER_HEAD="Internet works, but school Wi-Fi won't work on this laptop yet."
    LATER+=("This laptop's Wi-Fi runs through iwd, which can't log into school Wi-Fi through NetworkManager."
            "To fix it, run this once in a terminal (your other Wi-Fi networks keep working):" "  $IWD_FIX")
  fi
fi

if [ "$CHECKS" = 1 ] && [ "$nm_ok" = 0 ]; then
  LATER_HEAD="Internet works, but School Wi-Fi can't be set up on this laptop yet."
  LATER+=("School Wi-Fi needs NetworkManager, which isn't running here."
          "Open \"School Wi-Fi\" and click \"Set up Wi-Fi\": it shows the one command that fixes it.")
fi

# 1. Are we connected to anything?
status "Checking the connection..."
dev=""; conn=""
if [ "$nm_ok" = 0 ] && have nmcli; then
  say "(NetworkManager isn't running: something else runs the network here, skipping the network name check)"
elif have nmcli; then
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

# 2b. Is the Wi-Fi link itself good? A weak signal, or a card that loses data, makes pages crawl.
powersave_fix() {
  [ -n "$conn" ] || return 0
  printf '%s\n' "Try turning off Wi-Fi power saving for this network (in a terminal, no password needed):" \
    "  nmcli connection modify \"$conn\" 802-11-wireless.powersave 2 && nmcli connection up \"$conn\""
}
if [ -n "$dev" ] && { [ -d "/sys/class/net/$dev/wireless" ] || [ -e "/sys/class/net/$dev/phy80211" ]; }; then
  status "Checking the Wi-Fi signal..."
  sig=""; chan=""; freq=""; rate=""
  read -r sig chan freq rate < <(nmcli -t -f IN-USE,SIGNAL,CHAN,FREQ,RATE device wifi list ifname "$dev" --rescan no 2>/dev/null \
                                  | awk -F: '$1 == "*" {print $2, $3, $4 + 0, $5 + 0; exit}')
  [ -n "$sig" ] && measured "Wi-Fi signal: $sig% on channel $chan ($freq MHz), network top rate $rate Mbit/s"
  if have iw; then
    ps=$(iw dev "$dev" get power_save 2>/dev/null | awk '{print $NF}')
    [ -n "$ps" ] && measured "Wi-Fi power saving: $ps"
  fi
  loss=""; avg=""
  if have ping; then
    read -r loss avg < <(LC_ALL=C ping -n -c 20 -i 0.2 -W 1 "$gw" 2>/dev/null | awk '
      /packet loss/ { for (i = 1; i <= NF; i++) if ($i ~ /%$/) { sub(/%/, "", $i); l = int($i) } }
      /^rtt|^round-trip/ { split($4, a, "/"); v = int(a[2]) }
      END { print l, v }')
    [ -n "$loss" ] && measured "Ping to the router (20 tries): ${loss}% lost, average ${avg:-?} ms"
  fi
  if [ -n "$loss" ] && [ "$loss" -ge 10 ] && [ "$loss" -lt 100 ]; then
    if [ -n "$sig" ] && [ "$sig" -lt 35 ]; then
      slow "Internet works, but the Wi-Fi signal is weak, so it's slow." \
        "The signal is $sig% and $loss% of messages to the router get lost." \
        "Move closer to a Wi-Fi access point (or away from thick walls)."
    else
      mapfile -t fix < <(powersave_fix)
      slow "Internet works, but the Wi-Fi link keeps losing data, so it's slow." \
        "$loss% of messages to the router get lost, even though the signal is ${sig:-fine}${sig:+%}." \
        "That's usually the Wi-Fi card's power saving or its driver." "${fix[@]}"
    fi
  elif [ -n "$avg" ] && [ "$avg" -ge 200 ]; then
    mapfile -t fix < <(powersave_fix)
    slow "Internet works, but the Wi-Fi link is very slow to respond." \
      "Messages to the router take $avg ms on average (normally under 20)." "${fix[@]}"
  fi
fi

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

# 4b. Is looking up names slow? One dead DNS server makes every website wait a few seconds first.
times=""; worst=0
for name in www.google.com login.microsoftonline.com www.wikipedia.org; do
  a=$(ms_now); getent ahosts "$name" >/dev/null 2>&1; b=$(ms_now)
  times="$times ${name#www.} $((b - a)) ms,"; [ $((b - a)) -gt "$worst" ] && worst=$((b - a))
done
measured "Looking up names:${times%,}"
servers=""
if [ -n "$dev" ] && have nmcli; then
  servers=$(nmcli -g IP4.DNS,IP6.DNS device show "$dev" 2>/dev/null | tr '|' '\n' | tr -d ' ' | grep -v '^$')
fi
[ -n "$servers" ] || servers=$(awk '$1 == "nameserver" {print $2}' /etc/resolv.conf 2>/dev/null | grep -v -x -E '127\.0\.0\.53|::1|127\.0\.0\.1')
dead=""
if [ -n "$servers" ] && have python3; then
  while read -r srv result; do
    measured "DNS server $srv: $result"
    [ "$result" = "no answer" ] && dead="$dead $srv"
  done < <(python3 -I - $servers <<'PY'
import random, socket, struct, sys, time
q = struct.pack(">HHHHHH", random.randint(0, 65535), 0x0100, 1, 0, 0, 0)
q += b"".join(bytes([len(p)]) + p.encode() for p in "www.google.com".split(".")) + b"\0" + struct.pack(">HH", 1, 1)
for srv in sys.argv[1:]:
    s = socket.socket(socket.AF_INET6 if ":" in srv else socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(2)
    t = time.monotonic()
    try:
        s.sendto(q, (srv.split("%")[0], 53))
        s.recv(512)
        print(srv, "%d ms" % ((time.monotonic() - t) * 1000))
    except OSError:
        print(srv, "no answer")
    finally:
        s.close()
PY
)
fi
if [ -n "$dead" ]; then
  more=()
  case "$dead" in
    *:*) [ -n "$conn" ] && more=("It's an IPv6 one. To stop using it on this network (in a terminal, no password needed):"
                               "  nmcli connection modify \"$conn\" ipv6.ignore-auto-dns yes && nmcli connection up \"$conn\"") ;;
  esac
  slow "Internet works, but looking up websites is slow." \
    "One of this network's DNS servers doesn't answer:$dead" \
    "So websites often wait several seconds before they start loading, or fail now and then." "${more[@]}"
elif [ "$worst" -ge 1500 ]; then
  slow "Internet works, but looking up websites is slow." \
    "Finding a website's address takes up to $((worst / 1000)) seconds (normally well under 1)."
fi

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

# 7. How fast do websites respond? (only timings are kept, nothing is sent or saved)
status "Checking how fast websites respond..."
fails=0; slowest=0; why_slow=""
for site in https://www.google.com/generate_204 https://www.microsoft.com/ https://www.wikipedia.org/; do
  host=${site#https://}; host=${host%%/*}
  t=$(curl -k -s -o /dev/null -m 20 -w '%{time_namelookup} %{time_connect} %{time_appconnect} %{time_total}' "$site" 2>/dev/null); rc=$?
  read -r tl tc ta tt <<< "$t"
  if [ "$rc" != 0 ]; then
    fails=$((fails + 1)); measured "$host: failed (curl error $rc) after ${tt:-?} s"; continue
  fi
  measured "$host: name ${tl}s, connected ${tc}s, secure ${ta}s, done ${tt}s"
  ms=$(awk -v t="$tt" 'BEGIN {printf "%d", t * 1000}')
  if [ "$ms" -gt "$slowest" ]; then
    slowest=$ms
    why_slow=$(awk -v l="$tl" -v c="$tc" -v a="$ta" 'BEGIN {
      if (l > 1) print "most of the wait is looking up the website (DNS)";
      else if (c - l > 1) print "most of the wait is just connecting (the network or the Wi-Fi link)";
      else if (a - c > 2) print "most of the wait is the secure part; on school Wi-Fi that is usually the school web filter";
      else print "most of the wait is the website answering" }')
  fi
done
if [ "$fails" -gt 0 ]; then
  slow "Internet works, but some websites don't load ($fails of 3 failed)." \
    "Websites working only now and then usually means one of the problems above," \
    "or the network is overloaded. Send the Details to whoever's helping you."
elif [ "$slowest" -ge 4000 ]; then
  slow "Internet works, but websites are slow to start loading." \
    "The slowest took $((slowest / 1000)) seconds to answer: $why_slow."
fi

# 8. Is IPv6 broken? Browsers try it first, so a broken one makes pages slow or fail.
if ip -6 route show default 2>/dev/null | grep -q . && ip -6 addr show scope global 2>/dev/null | grep -q inet6; then
  c6=$(curl -6 -s -m 8 -o /dev/null -w '%{http_code}' http://connectivitycheck.gstatic.com/generate_204 2>/dev/null)
  measured "IPv6: in use, test page answered ${c6:-nothing}"
  if [ "${c6:-000}" = 000 ]; then
    more=()
    [ -n "$conn" ] && more=("Turn IPv6 off for this network (in a terminal, no password needed):"
                            "  nmcli connection modify \"$conn\" ipv6.method disabled && nmcli connection up \"$conn\"")
    slow "Internet works, but this network's IPv6 is broken, so some websites are slow or don't load." \
      "This laptop got an IPv6 address, but nothing gets through over IPv6." "${more[@]}"
  fi
else
  measured "IPv6: not in use on this network"
fi

# 9. Download speed (a 3 MB test file)
status "Checking download speed..."
sp=$(curl -k -s -o /dev/null -m 15 -w '%{speed_download}' 'https://speed.cloudflare.com/__down?bytes=3000000' 2>/dev/null)
mbit=$(awk -v b="${sp:-0}" 'BEGIN {printf "%.1f", b * 8 / 1000000}')
measured "Download speed: $mbit Mbit/s"
if [ "${sp%%.*}" -gt 0 ] 2>/dev/null && [ "$(awk -v m="$mbit" 'BEGIN {print (m < 1) ? 1 : 0}')" = 1 ]; then
  slow "Internet works, but downloads are very slow ($mbit Mbit/s)." \
    "If other laptops are fine on the same network, send the Details to whoever's helping you."
fi

[ ${#LATER[@]} -gt 0 ] && { status "$LATER_HEAD"; for line in "${LATER[@]}"; do say "  $line"; done; exit 1; }
status "Internet works."
