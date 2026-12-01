#!/usr/bin/env bash
# Battery health: how worn out the battery is, how many charge cycles it has, and how it's doing right now.
# Read-only.
set -u

GUI="${TOOL_GUI:-0}"
say()    { printf '%s\n' "$*"; }
status() { if [ "$GUI" = 1 ]; then printf '@status %s\n' "$*"; else printf '>> %s\n' "$*"; fi; }
val()    { [ -r "$1/$2" ] && cat "$1/$2" 2>/dev/null; }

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
    if   [ "$health" -ge 80 ]; then verdict="still good"
    elif [ "$health" -ge 60 ]; then verdict="worn, but fine for now"
    elif [ "$health" -ge 40 ]; then verdict="quite worn, it won't last as long as it used to"
    else                            verdict="worn out, think about replacing it"; fi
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
