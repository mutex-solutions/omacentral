#!/usr/bin/env bash
#
# Verify the Omarchy surfaces OmaCentral sections reference at runtime.
#
# A failure here means an upstream helper or service file moved or changed
# shape. Fix the reference (or fall back); do not copy the feature.
# See docs/UPSTREAM.md.

set -uo pipefail
fail=0

need() {
  command -v "$1" >/dev/null 2>&1 || { echo "missing helper: $1"; fail=1; }
}

for h in \
  omarchy-bluetooth-device \
  omarchy-bluetooth-power \
  omarchy-audio-output-set-default \
  omarchy-brightness-display \
  omarchy-hyprland-monitor-scaling \
  omarchy-hyprland-monitor-resolution \
  omarchy-hyprland-monitor-layout \
  omarchy-hyprland-monitor-persist \
  omarchy-hyprland-monitor-internal-mirror \
  omarchy-display-text-size \
  omarchy-network-status \
  omarchy-network-band \
  omarchy-network-wifi \
  omarchy-audio-sink-availability \
  omarchy-battery-status \
  omarchy-battery-limit \
  omarchy-powerprofiles-list \
  omarchy-powerprofiles-set \
  hyprctl
do
  need "$h"
done

svc=/usr/share/omarchy/shell/plugins/panels/tailscale/Service.qml
if [ ! -f "$svc" ]; then
  echo "missing upstream service: $svc"
  fail=1
else
  for m in toggleTailscale loginOrUp down refresh statusText active peers exitNodes accounts; do
    grep -q "$m" "$svc" || { echo "tailscale Service.qml no longer exposes $m"; fail=1; }
  done
fi

# Every member a section reads from a stock Model.js it imports by path
# (`import "/usr/share/omarchy/.../Model.js" as NetModel`, then
# `NetModel.wifiRow(...)`) must still be a top-level function or var there.
# Omarchy 4.6 dropped network's `enterpriseConnectScript` and nothing noticed
# until the call ran: this is that check.
repo="$(cd "$(dirname "$0")/.." && pwd)"
while IFS= read -r file; do
  while IFS=$'\t' read -r model alias; do
    [ -r "$model" ] || { echo "$file: imports missing $model"; fail=1; continue; }
    for m in $(grep -oE "\b$alias\.[A-Za-z_][A-Za-z0-9_]*" "$file" | sed "s/^$alias\.//" | sort -u); do
      grep -qE "^(function $m\(|var $m( |=))" "$model" \
        || { echo "${file#$repo/}: $alias.$m is not in $model"; fail=1; }
    done
  done < <(sed -nE 's#^import "(/usr/share/omarchy/[^"]+\.js)" as ([A-Za-z_][A-Za-z0-9_]*).*#\1\t\2#p' "$file")
done < <(grep -rlE '^import "/usr/share/omarchy/[^"]+\.js" as ' "$repo" --include='*.qml' --include='*.js')

for p in network bluetooth tailscale monitor; do
  [ -d "/usr/share/omarchy/shell/plugins/panels/$p" ] || echo "warning: stock panel '$p' moved"
done

# Power reads omarchy-battery-status --shell and drives omarchy-battery-limit.
bstat=$(command -v omarchy-battery-status 2>/dev/null)
if [ -n "$bstat" ]; then
  for k in limit_supported limit_state limit_mode limit_end health cycles; do
    grep -q "'$k" "$bstat" || grep -q "$k\\t" "$bstat" || { echo "omarchy-battery-status no longer prints $k"; fail=1; }
  done
fi
blim=$(command -v omarchy-battery-limit 2>/dev/null)
if [ -n "$blim" ]; then
  for a in on off once; do
    grep -qE "^  $a\)" "$blim" || { echo "omarchy-battery-limit no longer takes '$a'"; fail=1; }
  done
fi

# Power reads omarchy-powerprofiles-list --active-state ("name<TAB>0|1") and saves
# a choice per source with omarchy-powerprofiles-set ac|battery <profile>, which
# keeps it under ~/.local/state/omarchy/powerprofiles/<source>.
pset=$(command -v omarchy-powerprofiles-set 2>/dev/null)
if [ -n "$pset" ]; then
  grep -q 'ac | battery)' "$pset" || { echo "omarchy-powerprofiles-set no longer takes ac|battery"; fail=1; }
  grep -q 'omarchy/powerprofiles' "$pset" || { echo "omarchy-powerprofiles-set no longer saves under omarchy/powerprofiles"; fail=1; }
fi
plist=$(command -v omarchy-powerprofiles-list 2>/dev/null)
if [ -n "$plist" ]; then
  grep -q -- '--active-state' "$plist" || { echo "omarchy-powerprofiles-list no longer takes --active-state"; fail=1; }
fi

# Display hands what is kept to Omarchy: its saved monitor settings must still
# be re-applied on load and on hotplug, and the stock panel id must exist for
# the "Omarchy monitor settings" button.
ms=/usr/share/omarchy/default/hypr/monitor-settings.lua
if [ ! -f "$ms" ] || ! grep -q 'monitor.added' "$ms" || ! grep -q 'monitors/settings' "$ms"; then
  echo "Omarchy no longer re-applies saved monitor settings from $ms"
  fail=1
fi
grep -q '"id": "omarchy.monitor"' /usr/share/omarchy/shell/plugins/panels/monitor/manifest.json 2>/dev/null \
  || { echo "stock monitor panel is no longer omarchy.monitor"; fail=1; }
grep -q '"id": "omarchy.power"' /usr/share/omarchy/shell/plugins/panels/power/manifest.json 2>/dev/null \
  || { echo "stock power panel is no longer omarchy.power"; fail=1; }
lay=$(command -v omarchy-hyprland-monitor-layout 2>/dev/null)
[ -z "$lay" ] || grep -q 'NAME=XxY' "$lay" || { echo "omarchy-hyprland-monitor-layout no longer takes NAME=XxY"; fail=1; }

bar=/usr/share/omarchy/shell/plugins/bar/Bar.qml
if [ ! -f "$bar" ] || ! grep -q 'function focusedScreenName' "$bar"; then
  echo "stock Bar.qml no longer routes summoned panels through the focused monitor"
  fail=1
fi

[ "$fail" -eq 0 ] && echo "upstream references ok"
exit "$fail"
