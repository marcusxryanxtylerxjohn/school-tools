#!/usr/bin/env bash
# Battery health: how worn out the battery is, how many charge cycles it has, and how it's doing right now.
# Read-only.
set -u

GUI="${TOOL_GUI:-0}"
say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
val()    { [ -r "$1/$2" ] && cat "$1/$2" 2>/dev/null; }

verdict_for() {
  if   [ "$1" -ge 80 ]; then echo "still good"
  elif [ "$1" -ge 60 ]; then echo "worn, but fine for now"
  elif [ "$1" -ge 40 ]; then echo "quite worn, it won't last as long as it used to"
  else                       echo "worn out, think about replacing it"; fi
}

# --- FreeBSD and OpenBSD: no /sys, the battery is read through ACPI tools ---
bsd_battery() {
  local design="" full="" cycles="" percent="" state="" rate="" model=""
  if [ "$(uname -s)" = FreeBSD ]; then
    local info
    info=$(acpiconf -i 0 2>/dev/null)
    if [ -z "$info" ]; then
      percent=$(sysctl -n hw.acpi.battery.life 2>/dev/null)
      if [ -z "$percent" ] || [ "$percent" -lt 0 ] 2>/dev/null; then
        status "No battery found. This looks like a desktop computer."; exit 0
      fi
      say "Charge now:      $percent%"
      status "Battery at $percent%. (FreeBSD didn't share the health details; try running acpiconf -i 0 as root.)"
      exit 0
    fi
    field() { printf '%s\n' "$info" | sed -n "s/^$1:[[:space:]]*//p" | head -1; }
    design=$(field "Design capacity" | awk '{print $1}'); full=$(field "Last full capacity" | awk '{print $1}')
    cycles=$(field "Cycle Count"); percent=$(field "Remaining capacity" | tr -d '%'); state=$(field "State")
    rate=$(field "Present rate" | awk '{print $1}'); model=$(field "Model number")
  else   # OpenBSD: sysctl hw.sensors.acpibat0 lists values with labels like "(design capacity)"
    local sensors
    sensors=$(sysctl hw.sensors.acpibat0 2>/dev/null)
    [ -n "$sensors" ] || { status "No battery found. This looks like a desktop computer."; exit 0; }
    sensor() { printf '%s\n' "$sensors" | grep -F "($1)" | sed 's/^[^=]*=//; s/ .*//' | head -1; }
    design=$(sensor "design capacity"); full=$(sensor "last full capacity"); local remaining; remaining=$(sensor "remaining capacity")
    rate=$(sensor "rate"); state=$(printf '%s\n' "$sensors" | sed -n 's/.*raw0=[0-9]* (battery \([a-z]*\)).*/\1/p' | head -1)
    percent=$(apm -l 2>/dev/null)
    # values are decimals here (e.g. 36.12 Wh): let awk do the maths
    [ -n "$percent" ] || percent=$(awk -v r="$remaining" -v f="$full" 'BEGIN { if (f > 0) printf "%d", r * 100 / f }')
  fi
  say "Battery${model:+ ($model)}"
  [ -n "$percent" ] && say "  Charge now:      $percent%${state:+ ($state)}"
  local health=""
  health=$(awk -v f="$full" -v d="$design" 'BEGIN { if (d > 0 && f > 0) printf "%d", f * 100 / d }')
  [ -n "$health" ] && say "  Health:          $health% of its original capacity"
  if [ -n "$cycles" ] && [ "$cycles" -gt 0 ] 2>/dev/null; then say "  Charge cycles:   $cycles"; else say "  Charge cycles:   not reported by this laptop"; fi
  if [ -n "$health" ]; then
    local verdict; verdict=$(verdict_for "$health")
    say "  Verdict:         $verdict"; say ""
    say "Tips: keeping it between about 20% and 80% and away from heat makes it last longer."
    status "Battery health: $health%, $verdict."
  else
    status "Battery found, but this laptop doesn't report its health."
  fi
  exit 0
}
case "$(uname -s)" in FreeBSD|OpenBSD) status "Reading the battery..."; bsd_battery ;; esac

status "Reading the battery..."
headline=""; count=0
for bat in /sys/class/power_supply/*; do
  [ "$(val "$bat" type)" = "Battery" ] || continue
  [ "$(val "$bat" scope)" = "Device" ] && continue      # skip mice, keyboards, controllers
  count=$((count + 1))
  name=$(basename "$bat")

  full=$(val "$bat" energy_full);   design=$(val "$bat" energy_full_design); now=$(val "$bat" energy_now)
  if [ -z "$full" ]; then
    full=$(val "$bat" charge_full); design=$(val "$bat" charge_full_design); now=$(val "$bat" charge_now)
  fi
  percent=$(val "$bat" capacity); state=$(val "$bat" status); cycles=$(val "$bat" cycle_count)
  power=$(val "$bat" power_now)
  if [ -z "$power" ] && [ -n "$(val "$bat" current_now)" ] && [ -n "$(val "$bat" voltage_now)" ]; then
    power=$(( $(val "$bat" current_now) / 1000 * $(val "$bat" voltage_now) / 1000 ))
  fi

  say "Battery $name ($(val "$bat" manufacturer) $(val "$bat" model_name), $(val "$bat" technology))"
  [ -n "$percent" ] && say "  Charge now:      $percent% (${state:-unknown})"

  health=""
  if [ -n "$full" ] && [ -n "$design" ] && [ "$design" -gt 0 ]; then
    health=$(( full * 100 / design ))
    say "  Health:          $health% of its original capacity"
  fi
  if [ -n "$cycles" ] && [ "$cycles" -gt 0 ]; then
    say "  Charge cycles:   $cycles"
  else
    say "  Charge cycles:   not reported by this laptop"
  fi

  if [ -n "$power" ] && [ "$power" -gt 0 ] && [ -n "$now" ] && [ -n "$full" ]; then
    watts=$(( (power + 500000) / 1000000 ))
    case "$state" in
      Discharging) mins=$(( now * 60 / power )); say "  Using power:     ${watts} W, about $((mins / 60))h $((mins % 60))m left" ;;
      Charging)    mins=$(( (full - now) * 60 / power )); say "  Charging at:     ${watts} W, full in about $((mins / 60))h $((mins % 60))m" ;;
    esac
  fi

  if [ -n "$health" ]; then
    verdict=$(verdict_for "$health")
    say "  Verdict:         $verdict"
    [ -z "$headline" ] && headline="Battery health: $health%, $verdict."
  fi
  say ""
done

if [ "$count" -eq 0 ]; then
  status "No battery found. This looks like a desktop computer."
  exit 0
fi
say "Tips: keeping it between about 20% and 80% and away from heat makes it last longer."
[ -n "$headline" ] || headline="Battery found, but this laptop doesn't report its health."
status "$headline"
