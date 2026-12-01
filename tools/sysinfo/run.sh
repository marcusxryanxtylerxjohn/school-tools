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

# Laptop model from vendor / product / version, without repeating the brand
model_name() {
  local vendor="$1" product="$2" version="$3" model="$1 $2"
  case "$version" in
    ""|"None"|"Not Specified"|"To be filled"*|"System Version"|"$product") ;;
    *) if [ "$(printf '%s' "${version%% *}" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$vendor" | tr '[:upper:]' '[:lower:]')" ]; then
         model="$version ($product)"
       else
         model="$vendor $version ($product)"
       fi ;;
  esac
  printf '%s' "${model# }"
}

# --- FreeBSD and OpenBSD ---
bsd_info() {
  local os; os=$(uname -s)
  local distro="$os $(uname -r)"
  [ -r /etc/os-release ] && distro=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-$NAME}")
  say "System:    $distro"
  say "Kernel:    $(uname -r) ($(uname -m))"
  say "Desktop:   ${XDG_CURRENT_DESKTOP:-unknown} (${XDG_SESSION_TYPE:-unknown})"
  if [ "$os" = FreeBSD ]; then
    say "Computer:  $(model_name "$(kenv -q smbios.system.maker)" "$(kenv -q smbios.system.product)" "$(kenv -q smbios.system.version)")"
  else
    say "Computer:  $(model_name "$(sysctl -n hw.vendor 2>/dev/null)" "$(sysctl -n hw.product 2>/dev/null)" "$(sysctl -n hw.version 2>/dev/null)")"
  fi
  say "CPU:       $(sysctl -n hw.model 2>/dev/null) ($(sysctl -n hw.ncpu 2>/dev/null) threads)"
  local mem; mem=$(sysctl -n hw.physmem 2>/dev/null)
  if [ "$os" = FreeBSD ]; then
    local freepages pagesize; freepages=$(sysctl -n vm.stats.vm.v_free_count 2>/dev/null); pagesize=$(sysctl -n hw.pagesize 2>/dev/null)
    say "Memory:    $(( (${mem:-0} + 536870912) / 1073741824 )) GB total, $(awk -v p="${freepages:-0}" -v s="${pagesize:-4096}" 'BEGIN { printf "%.1f", p * s / 1073741824 }') GB free right now"
  else
    say "Memory:    $(( (${mem:-0} + 536870912) / 1073741824 )) GB total"
  fi

  if [ "$os" = FreeBSD ]; then
    # pciconf -lv: "driver@pci..." then vendor / device / class lines; "none" means no driver for it
    pciconf -lv 2>/dev/null | awk '
      /^[a-z]/ { split($1, a, "@"); drv = a[1]; vendor = ""; device = ""; next }
      /vendor *=/ { sub(/.*= *\047/, ""); sub(/\047$/, ""); vendor = $0 }
      /device *=/ { sub(/.*= *\047/, ""); sub(/\047$/, ""); device = $0 }
      /class *= *display/ { printf "Graphics:  %s %s\n", vendor, device }
      /class *= *network/ { d = (drv ~ /^none/) ? "NO DRIVER on FreeBSD" : "driver " drv
                            printf "Network:   %s %s (%s)\n", vendor, device, d }'
    local wlan; wlan=$(sysctl -n net.wlan.devices 2>/dev/null)
    if [ -n "$wlan" ]; then say "Wi-Fi:     working card(s): $wlan"; else say "Wi-Fi:     no Wi-Fi card that FreeBSD can use"; fi
  else
    # OpenBSD lists attached drivers, and "not configured" for devices it has no driver for
    local boot="${DMESG_BOOT:-/var/run/dmesg.boot}"; [ -r "$boot" ] || boot=/dev/null
    grep -E '^(inteldrm|amdgpu|radeondrm|nouveau|vga)[0-9]+ at pci' "$boot" | sed -n 's/^\([a-z]*[0-9]*\) at [^"]*"\([^"]*\)".*/Graphics:  \2 (\1)/p' | sort -u
    grep -i -E 'not configured' "$boot" | grep -i -E 'wireless|wifi|wi-fi|802\.11|wlan|atheros|qca|intel.*(ac|ax)|realtek|broadcom|mediatek' \
      | sed -n 's/^"\([^"]*\)".*/Network:   \1 (NO DRIVER on OpenBSD)/p' | sort -u
    local wlan; wlan=$(ifconfig 2>/dev/null | awk '/^[a-z]+[0-9]+:/ { i = $1; sub(/:$/, "", i) } /groups:.*wlan/ { printf "%s ", i }')
    if [ -n "$wlan" ]; then say "Wi-Fi:     working card(s): $wlan"; else say "Wi-Fi:     no Wi-Fi card that OpenBSD can use"; fi
  fi

  df -h / "$HOME" 2>/dev/null | awk 'NR > 1 && !seen[$1]++ {printf "Disk:      %s of %s used (%s free) on %s\n", $3, $2, $4, $6}'
  local bat=""
  if [ "$os" = FreeBSD ]; then bat=$(sysctl -n hw.acpi.battery.life 2>/dev/null); else bat=$(apm -l 2>/dev/null); fi
  [ -n "$bat" ] && [ "$bat" -ge 0 ] 2>/dev/null && say "Battery:   $bat% (see Battery health for more)"
  say "Uptime:    $(uptime | sed 's/.*up *//; s/, *[0-9]* users*.*//')"
  status "Info collected. Click Copy and send it to whoever's helping you."
  exit 0
}
case "$(uname -s)" in FreeBSD|OpenBSD) bsd_info ;; esac

distro="unknown"
[ -r /etc/os-release ] && distro=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-$NAME}")
say "System:    $distro"
say "Kernel:    $(uname -r) ($(uname -m))"
say "Desktop:   ${XDG_CURRENT_DESKTOP:-unknown} (${XDG_SESSION_TYPE:-unknown})"

# Lenovo puts the real model name in product_version, often already starting with the brand
say "Computer:  $(model_name "$(dmi sys_vendor)" "$(dmi product_name)" "$(dmi product_version)")"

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

{ df -h -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs / "$HOME" 2>/dev/null || df -h / "$HOME" 2>/dev/null; } | awk 'NR > 1 && !seen[$1]++ {printf "Disk:      %s of %s used (%s free) on %s\n", $3, $2, $4, $6}'

for bat in /sys/class/power_supply/BAT*; do
  [ -r "$bat/capacity" ] || continue
  full=$(cat "$bat/energy_full" 2>/dev/null || cat "$bat/charge_full" 2>/dev/null)
  design=$(cat "$bat/energy_full_design" 2>/dev/null || cat "$bat/charge_full_design" 2>/dev/null)
  health=""; [ -n "$full" ] && [ -n "$design" ] && [ "$design" -gt 0 ] && health=", health $(( full * 100 / design ))%"
  say "Battery:   $(cat "$bat/capacity")% ($(cat "$bat/status" 2>/dev/null))$health"
done

up=$(uptime -p 2>/dev/null | sed 's/^up //'); [ -n "$up" ] || up=$(uptime | sed 's/.*up *//; s/, *[0-9]* users*.*//')
say "Uptime:    $up"
if have nmcli; then
  say "Internet:  $(nmcli networking connectivity 2>/dev/null || echo unknown)"
fi

status "Info collected. Click Copy and send it to whoever's helping you."
