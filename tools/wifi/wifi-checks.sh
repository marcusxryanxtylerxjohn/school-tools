# Shared Wi-Fi checks for "School Wi-Fi" (tools/wifi/run.sh) and "Internet check" (tools/netcheck/run.sh).
# This file is sourced, not run. It only looks at things, it never changes any settings.
# The script that sources it must define say() and have().

SCHOOL_RE='WIRELESS-5|WIRELESS-2\.4|School WIRELESS'
SCHOOL_PROFILES=("School WIRELESS-5" "School WIRELESS-2.4")

# TEST_SYSTEMD_DIR is only for testing
has_systemd() { have systemctl && [ -d "${TEST_SYSTEMD_DIR:-/run/systemd/system}" ]; }

nm_running() { have nmcli && nmcli -t -f RUNNING general 2>/dev/null | grep -qx running; }

nm_binary() {
  local p
  p=$(command -v NetworkManager 2>/dev/null) && { echo "$p"; return; }
  for p in /usr/sbin/NetworkManager /usr/bin/NetworkManager /sbin/NetworkManager; do [ -x "$p" ] && { echo "$p"; return; }; done
}

nm_conf_files() {
  local f
  for f in /etc/NetworkManager/NetworkManager.conf /usr/lib/NetworkManager/conf.d/*.conf \
           /run/NetworkManager/conf.d/*.conf /etc/NetworkManager/conf.d/*.conf; do
    [ -r "$f" ] && printf '%s\n' "$f"
  done
}

# What NetworkManager uses to talk to the Wi-Fi card: wpa_supplicant (the usual one) or iwd
nm_wifi_backend() {
  local nm b=""
  nm=$(nm_binary)
  # --print-config shows the active value, or the built-in default as a "# wifi.backend=..." comment
  [ -n "$nm" ] && b=$("$nm" --print-config 2>/dev/null | awk '
      /^[[:space:]]*wifi\.backend[[:space:]]*=/ { v = $0 }
      /^#[[:space:]]*wifi\.backend[[:space:]]*=/ { d = $0 }
      END { s = (v != "") ? v : d; sub(/^[^=]*=[[:space:]]*/, "", s); gsub(/[[:space:]]/, "", s); print s }')
  if [ -z "$b" ]; then
    b=$(nm_conf_files | while read -r f; do cat "$f"; done | awk '
      /^[[:space:]]*wifi\.backend[[:space:]]*=/ { v = $0 } END { sub(/^[^=]*=[[:space:]]*/, "", v); gsub(/[[:space:]]/, "", v); print v }')
  fi
  echo "${b:-wpa_supplicant}"
}

# The config file(s) that switch NetworkManager to iwd
nm_iwd_conf_files() {
  nm_conf_files | while read -r f; do
    grep -q -E '^[[:space:]]*wifi\.backend[[:space:]]*=[[:space:]]*iwd' "$f" 2>/dev/null && printf '%s\n' "$f"
  done
}

# Does systemd-networkd look after the Wi-Fi card too?
networkd_manages_wifi() {
  have networkctl || return 1
  networkctl list --no-legend --no-pager 2>/dev/null | awk '$3 == "wlan" && $5 != "unmanaged" && $5 != "" { f = 1 } END { exit !f }'
}

# Other programs that control Wi-Fi or get addresses besides NetworkManager. Two of them at once
# make Wi-Fi drop out or fail to log in (common on Arch, where the installer's iwd stays switched on).
# Prints "service|plain description" lines. $1 = NetworkManager's backend, $2 = 1 if NetworkManager runs.
WIFI_SERVICE_PATTERNS=(iwd.service dhcpcd.service 'dhcpcd@*.service' 'wpa_supplicant@*.service'
  'wpa_supplicant-nl80211@*.service' connman.service 'netctl-auto@*.service' systemd-networkd.service)
wifi_conflicts() {
  local backend="${1:-wpa_supplicant}" nm_on="${2:-1}" u name
  if has_systemd; then
    for u in $( { systemctl list-units --type=service --state=active --no-legend --plain "${WIFI_SERVICE_PATTERNS[@]}" 2>/dev/null
                  systemctl list-unit-files --type=service --state=enabled --no-legend --plain "${WIFI_SERVICE_PATTERNS[@]}" 2>/dev/null
                } | awk '$1 !~ /@\.service$/ {print $1}' | sort -u ); do
      case "$u" in
        iwd.service)       [ "$backend" = iwd ] && [ "$nm_on" = 1 ] && continue
                           say "$u|iwd, a second Wi-Fi program (often left on by the Arch installer)" ;;
        systemd-networkd.service)
                           [ "$nm_on" = 1 ] && ! networkd_manages_wifi && continue
                           say "$u|systemd-networkd, a second network manager" ;;
        dhcpcd*)           say "$u|dhcpcd, which gets addresses separately from NetworkManager" ;;
        wpa_supplicant*)   say "$u|a second copy of wpa_supplicant set up by hand" ;;
        connman*)          say "$u|ConnMan, a second network manager" ;;
        netctl*)           say "$u|netctl, a second network manager" ;;
      esac
    done
  else
    # No systemd (OpenRC, runit, ...): look for the same programs started as services
    for name in iwd dhcpcd wpa_supplicant connmand; do
      [ "$name" = iwd ] && [ "$backend" = iwd ] && [ "$nm_on" = 1 ] && continue
      if [ -e "/run/openrc/started/$name" ] || [ -e "/run/openrc/started/${name%d}" ] \
         || [ -e "/var/service/$name" ] || [ -e "/run/runit/service/$name" ]; then
        say "$name|$name, started as a separate service"
      fi
    done
  fi
}

# The command that turns those services off ($@ = service names)
conflict_fix_cmd() {
  [ $# -gt 0 ] || return 0
  if has_systemd; then
    printf 'sudo systemctl disable --now %s\n' "$*"
  elif have rc-service; then
    local s out=""
    for s in "$@"; do out="${out:+$out; }sudo rc-service $s stop; sudo rc-update del $s"; done
    printf '%s\n' "$out"
  else
    printf 'Turn off these services: %s\n' "$*"
  fi
}

# The Wi-Fi interface (first one found)
wifi_iface() {
  local n
  for n in /sys/class/net/*; do
    { [ -d "$n/wireless" ] || [ -e "$n/phy80211" ]; } && { basename "$n"; return 0; }
  done
  return 1
}

# "Intel Corporation Wi-Fi 6 AX201 [8086:a0f0], driver iwlwifi (pci)" for interface $1
wifi_card() {
  local d="/sys/class/net/$1/device" drv bus ids="" name=""
  [ -e "$d" ] || { echo "unknown"; return; }
  drv=$(basename "$(readlink -f "$d/driver" 2>/dev/null)" 2>/dev/null)
  bus=$(basename "$(readlink -f "$d/subsystem" 2>/dev/null)" 2>/dev/null)
  case "$bus" in
    pci) ids="$(sed 's/^0x//' "$d/vendor" 2>/dev/null):$(sed 's/^0x//' "$d/device" 2>/dev/null)"
         have lspci && name=$(lspci -s "$(basename "$(readlink -f "$d")")" 2>/dev/null | sed 's/^[^:]*:[^:]*: //') ;;
    usb) ids="$(cat "$d/../idVendor" 2>/dev/null):$(cat "$d/../idProduct" 2>/dev/null)"
         name="$(cat "$d/../manufacturer" 2>/dev/null) $(cat "$d/../product" 2>/dev/null)" ;;
  esac
  echo "${name:-unknown card} [${ids:-?}], driver ${drv:-none} (${bus:-?})"
}

# Hides the school usernames ($@, any upper/lower case), this laptop's hardware addresses and
# its home folder in log text.
scrub() {
  local macs
  macs=$(cat /sys/class/net/*/address 2>/dev/null | grep -v -x '00:00:00:00:00:00' | sort -u | tr '\n' ' ')
  awk -v ids="$*" -v macs="$macs" -v home="${HOME:-}" '
    function hide(line, word, repl,   lw, out, i) {
      lw = tolower(word); out = ""
      if (lw == "") return line
      while ((i = index(tolower(line), lw)) > 0) { out = out substr(line, 1, i - 1) repl; line = substr(line, i + length(word)) }
      return out line
    }
    BEGIN { n = split(ids, id, " "); m = split(macs, mac, " ") }
    { for (k = 1; k <= n; k++) $0 = hide($0, id[k], "<school username>")
      for (k = 1; k <= m; k++) $0 = hide($0, mac[k], "<this laptop>")
      if (home != "" && home != "/") $0 = hide($0, home, "~")
      print }'
}

school_usernames() {
  local p
  for p in "${SCHOOL_PROFILES[@]}"; do nmcli -g 802-1x.identity connection show "$p" 2>/dev/null; done | sort -u
}

# Can this user read the system log? (root, or the groups that may)
can_read_journal() {
  have journalctl || return 1
  [ "$(id -u)" = 0 ] && return 0
  id -Gn 2>/dev/null | tr ' ' '\n' | grep -q -x -E 'wheel|adm|systemd-journal'
}

JOURNAL_MATCH=(_SYSTEMD_UNIT=NetworkManager.service _SYSTEMD_UNIT=wpa_supplicant.service _SYSTEMD_UNIT=iwd.service)
WIFI_KERNEL_RE='wlan|wlp|wlx|iwlwifi|ath[0-9]|rtw|rtl8|mt76|mt79|brcm|mwifiex|cfg80211|firmware|deauth|disassoc|authenticat|associat'

# Log lines (NetworkManager, wpa_supplicant, iwd, Wi-Fi driver) from $1 (journalctl time) up to now
wifi_log_since() {
  journalctl -q --no-pager -o short-iso --since "$1" "${JOURNAL_MATCH[@]}" + _TRANSPORT=kernel 2>/dev/null \
    | sed -E 's/^([^ ]+) [^ ]+ /\1 /' \
    | awk -v kre="$WIFI_KERNEL_RE" '/^[^ ]+ kernel: / { if (tolower($0) !~ kre) next } { print }'
}

# Log lines from the last few times school Wi-Fi was used (last $1 days), newest last
school_wifi_log() {
  local days="${1:-14}" a b
  can_read_journal || return 1
  local windows
  windows=$(journalctl -q --no-pager -o short-unix --since "-${days}d" "${JOURNAL_MATCH[@]}" 2>/dev/null \
    | SCHOOL_RE="$SCHOOL_RE" awk '$0 ~ ENVIRON["SCHOOL_RE"] { t = int($1); if (n && t - e <= 300) e = t; else { if (n) print s, e; s = t; e = t; n = 1 } }
                              END { if (n) print s, e }' | tail -n 4)
  [ -n "$windows" ] || return 1
  while read -r a b; do
    printf '== %s ==\n' "$(date -d "@$a" '+%a %d %b %H:%M' 2>/dev/null || echo "@$a")"
    journalctl -q --no-pager -o short-iso --since "@$((a - 30))" --until "@$((b + 120))" \
        "${JOURNAL_MATCH[@]}" + _TRANSPORT=kernel 2>/dev/null \
      | sed -E 's/^([^ ]+) [^ ]+ /\1 /' \
      | awk -v kre="$WIFI_KERNEL_RE" '/^[^ ]+ kernel: / { if (tolower($0) !~ kre) next } { print }' | tail -n 60
  done <<< "$windows"
}

# Reads Wi-Fi log lines on stdin and works out, in plain words, what went wrong.
# Sets WHY (one sentence, empty if nothing stood out), WHY_KIND (iwd/cert-file/date/cert/expired/
# disabled/login/stuck/noreply/address/notfound/tls/drops) and DROPS (number of disconnects).
explain_wifi_log() {
  local log
  log=$(cat)
  WHY=""; WHY_KIND=""
  DROPS=$(printf '%s\n' "$log" | grep -c 'CTRL-EVENT-DISCONNECTED')
  _has() { printf '%s\n' "$log" | grep -q -i -E "$1"; }
  if _has 'must have IWD provisioning|not supported by IWD'; then
    WHY_KIND=iwd;  WHY="This laptop's Wi-Fi is run by iwd, which can't log into school Wi-Fi the way it's set up."
  elif _has 'Failed to load root certificates|tls_connection_ca_cert|Failed to set TLS connection parameters|Failed to load CA|ca_cert.*(No such file|Permission denied)'; then
    WHY_KIND=cert-file; WHY="The Wi-Fi program couldn't read the school certificate file."
  elif _has 'TLS-CERT-ERROR.*(expired|not yet valid)|certificate (has expired|is not yet valid)'; then
    WHY_KIND=date; WHY="The secure login failed because of the date: check this laptop's date and time are right."
  elif _has 'TLS-CERT-ERROR|Domain suffix mismatch|certificate verify failed|unable to get local issuer|did not match'; then
    WHY_KIND=cert; WHY="The school network's certificate didn't pass the safety check."
  elif _has 'legacy renegotiation|unsupported protocol|no protocols available|SSL3 alert|handshake failure'; then
    WHY_KIND=tls; WHY="The school's login server uses an older kind of secure connection that this laptop refuses."
  elif _has 'E=648'; then
    WHY_KIND=expired; WHY="Your school password has expired."
  elif _has 'E=647'; then
    WHY_KIND=disabled; WHY="Your school account is disabled."
  elif _has 'E=691|CTRL-EVENT-EAP-FAILURE|reason=AUTH_FAILED|no-secrets|Secrets were required'; then
    WHY_KIND=login; WHY="The school rejected the login: wrong username or password, or the password has expired."
  elif _has 'supplicant-timeout|took too long to authenticate'; then
    if _has 'EAP-STARTED|EAP-PEER-CERT'; then
      WHY_KIND=stuck; WHY="Logging in started but never finished (weak signal, or the Wi-Fi card struggling)."
    else
      WHY_KIND=noreply; WHY="The school network never answered (weak signal, or a Wi-Fi card/driver problem)."
    fi
  elif _has 'ip-config-unavailable|dhcp[46]? .*(timeout|timed out|fail)'; then
    WHY_KIND=address; WHY="It logged in, but the network didn't give this laptop an address."
  elif _has 'ssid-not-found|No network with SSID|could not be found'; then
    WHY_KIND=notfound; WHY="School Wi-Fi wasn't found (out of range, or the Wi-Fi card can't see it)."
  elif [ "$DROPS" -ge 3 ]; then
    WHY_KIND=drops; WHY="It connects, but keeps dropping out ($DROPS times)."
  fi
  return 0
}

# The fix for an iwd problem: switch NetworkManager back to wpa_supplicant (what school Wi-Fi is tested with)
IWD_FIX="sudo sh -c 'printf \"[device]\\nwifi.backend=wpa_supplicant\\n\" > /etc/NetworkManager/conf.d/zz-school-wifi.conf; systemctl disable --now iwd; systemctl restart NetworkManager'"

# Technical details for whoever's helping. No passwords; the school username and hardware addresses are hidden.
wifi_report() {
  local backend nm_on=0 dev card p v ca users fp conflicts
  say ""
  say "--- For whoever's helping you (no passwords in here) ---"
  say "System: $( (. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}") ), kernel $(uname -r)"
  nm_running && nm_on=1
  backend=$(nm_wifi_backend)
  v=""
  case "$backend" in
    iwd) have iwctl && v=$(iwctl --version 2>/dev/null | head -1) ;;
    *)   for p in "$(command -v wpa_supplicant 2>/dev/null)" /usr/sbin/wpa_supplicant /usr/bin/wpa_supplicant /sbin/wpa_supplicant; do
           [ -n "$p" ] && [ -x "$p" ] && { v=$("$p" -v 2>/dev/null | awk '/^wpa_supplicant v/ {print $2; exit}'); break; }
         done ;;
  esac
  say "NetworkManager: $(have nmcli && nmcli --version 2>/dev/null | awk '{print $NF}' || echo 'not installed')$( [ "$nm_on" = 1 ] || echo ' (NOT running)'), Wi-Fi through $backend ${v}"
  [ "$backend" = iwd ] && say "  set in: $(nm_iwd_conf_files | tr '\n' ' ')"
  if dev=$(wifi_iface); then
    card=$(wifi_card "$dev")
    say "Wi-Fi card: $dev: $card"
    have iw && say "  Wi-Fi country setting: $(iw reg get 2>/dev/null | awk '/^country/ {sub(":", "", $2); print $2; exit}')"
    [ "$nm_on" = 1 ] && say "  state: $(nmcli -t -f DEVICE,STATE,CONNECTION device 2>/dev/null | awk -F: -v d="$dev" '$1 == d {print $2 ($3 != "" ? " (" $3 ")" : ""); exit}'), radio $(nmcli radio wifi 2>/dev/null)"
  else
    say "Wi-Fi card: none found"
  fi
  conflicts=$(wifi_conflicts "$backend" "$nm_on")
  if [ -n "$conflicts" ]; then say "Other network programs: $(printf '%s\n' "$conflicts" | cut -d'|' -f1 | tr '\n' ' ')"
  else say "Other network programs: none"; fi
  if has_systemd; then
    say "  ProtectHome: $(for u in NetworkManager wpa_supplicant iwd; do printf '%s=%s ' "$u" "$(systemctl show -p ProtectHome --value "$u.service" 2>/dev/null)"; done)"
    say "Clock: $(date '+%Y-%m-%d %H:%M %z'), synced: $(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo '?')"
  else
    say "Clock: $(date '+%Y-%m-%d %H:%M %z')"
  fi
  if [ "$nm_on" = 1 ]; then
    for p in "${SCHOOL_PROFILES[@]}"; do
      if ! nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$p"; then say "Profile \"$p\": not set up"; continue; fi
      ca=$(nmcli -g 802-1x.ca-cert connection show "$p" 2>/dev/null); ca="${ca#file://}"
      fp="missing"
      if [ -r "$ca" ]; then
        fp="readable"
        have openssl && fp="$fp, $(openssl x509 -in "$ca" -noout -subject 2>/dev/null | sed 's/^subject= *//')"
      fi
      say "Profile \"$p\": $(nmcli -g connection.autoconnect,802-1x.eap,802-1x.phase2-auth,802-1x.domain-suffix-match,802-1x.password-flags,802-11-wireless.powersave connection show "$p" 2>/dev/null \
        | awk 'BEGIN { split("autoconnect eap phase2 domain password-flags powersave", k, " ") } { printf "%s=%s ", k[NR], $0 }')"
      say "  certificate $(printf '%s' "$ca" | scrub) ($fp)"
    done
  fi
  users=$( [ "$nm_on" = 1 ] && school_usernames)
  if ! have journalctl; then
    say "School Wi-Fi log: no system log on this laptop (no journalctl)"
  elif ! can_read_journal; then
    say "School Wi-Fi log: this account can't read the system log. For it, run in a terminal:"
    say "  sudo bash \"$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/netcheck/run.sh\""
  else
    local log
    log=$(school_wifi_log 14 | scrub $users)
    if [ -z "$log" ]; then
      say "School Wi-Fi log: school Wi-Fi wasn't used in the last 14 days"
    else
      explain_wifi_log <<< "$log"
      say "Last times on school Wi-Fi: ${WHY:-nothing obviously wrong}$( [ "$DROPS" -gt 0 ] && echo " (dropped out $DROPS times)")"
      say "School Wi-Fi log (last 14 days, username hidden):"
      printf '%s\n' "$log"
    fi
  fi
}
