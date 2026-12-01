#!/usr/bin/env bash
# System info: the details someone needs to help you with your laptop.
# Read-only. Leaves out personal things (your name, the laptop's name, serial numbers, network names).
set -u

GUI="${TOOL_GUI:-0}"
say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
have()   { command -v "$1" >/dev/null 2>&1; }
dmi()    { tr -d '\n' < "/sys/class/dmi/id/$1" 2>/dev/null; }

status "Collecting info..."

distro="unknown"
[ -r /etc/os-release ] && distro=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-$NAME}")
say "System:    $distro"
say "Kernel:    $(uname -r) ($(uname -m))"
say "Desktop:   ${XDG_CURRENT_DESKTOP:-unknown} (${XDG_SESSION_TYPE:-unknown})"

vendor=$(dmi sys_vendor); product=$(dmi product_name); version=$(dmi product_version)
model="$vendor $product"
case "$version" in
  ""|"None"|"Not Specified"|"To be filled"*|"System Version"|"$product") ;;
  *) # Lenovo puts the real model name here, often already starting with the brand
     if [ "$(printf '%s' "${version%% *}" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$vendor" | tr '[:upper:]' '[:lower:]')" ]; then
       model="$version ($product)"
     else
       model="$vendor $version ($product)"
     fi ;;
esac
say "Computer:  ${model# }"

cpu=$(LC_ALL=C lscpu 2>/dev/null | sed -n 's/^Model name:[[:space:]]*//p' | head -1)
[ -n "$cpu" ] || cpu=$(sed -n 's/^model name[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo | head -1)
say "CPU:       ${cpu:-unknown} ($(nproc 2>/dev/null || echo ?) threads)"

mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo); avail_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
say "Memory:    $(( (mem_kb + 524288) / 1048576 )) GB total, $(( avail_kb / 1048576 )).$(( avail_kb % 1048576 * 10 / 1048576 )) GB free right now"

if have lspci; then
  lspci 2>/dev/null | grep -E 'VGA|3D controller|Display controller' | sed 's/^[^ ]* [^:]*: /Graphics:  /'
  lspci 2>/dev/null | grep -i -E 'network controller|wireless' | sed 's/^[^ ]* [^:]*: /Wireless:  /'
else
  say "Graphics:  (lspci not installed)"
fi
for dev in /sys/class/net/*; do
  [ -d "$dev/wireless" ] || [ -e "$dev/phy80211" ] || continue
  drv=$(basename "$(readlink -f "$dev/device/driver" 2>/dev/null)" 2>/dev/null)
  state=$(cat "$dev/operstate" 2>/dev/null)
  say "Wi-Fi:     $(basename "$dev"), driver ${drv:-unknown}, ${state:-unknown}"
done

df -h -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs / "$HOME" 2>/dev/null | awk 'NR > 1 && !seen[$1]++ {printf "Disk:      %s of %s used (%s free) on %s\n", $3, $2, $4, $6}'

for bat in /sys/class/power_supply/BAT*; do
  [ -r "$bat/capacity" ] || continue
  full=$(cat "$bat/energy_full" 2>/dev/null || cat "$bat/charge_full" 2>/dev/null)
  design=$(cat "$bat/energy_full_design" 2>/dev/null || cat "$bat/charge_full_design" 2>/dev/null)
  health=""; [ -n "$full" ] && [ -n "$design" ] && [ "$design" -gt 0 ] && health=", health $(( full * 100 / design ))%"
  say "Battery:   $(cat "$bat/capacity")% ($(cat "$bat/status" 2>/dev/null))$health"
done

say "Uptime:    $(uptime -p 2>/dev/null | sed 's/^up //')"
if have nmcli; then
  say "Internet:  $(nmcli networking connectivity 2>/dev/null || echo unknown)"
fi

status "Info collected. Click Copy and send it to whoever's helping you."
