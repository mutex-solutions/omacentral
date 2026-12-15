#!/usr/bin/env bash
# Install (or remove) the root half of Power's GPU modes and fan presets:
#   GPU  a helper in /usr/local/libexec, its polkit action, and a boot service
#        that puts the chosen modes back after a reboot
#   fan  a helper, its polkit action, and a drop-in for lm_sensors'
#        fancontrol.service (which does the actual control) OmaCentral is a
# user plugin and cannot install these; the GPU mode buttons stay hidden until
# they exist. Power profiles and the charge limit need neither.
#
#   bash scripts/install-helper.sh            # install / update
#   bash scripts/install-helper.sh --remove   # uninstall (puts every GPU back
#                                             # to the driver's defaults first)
#   pkexec bash scripts/install-helper.sh     # what Power's "Install GPU helper"
#                                             # button runs: Omarchy asks for the
#                                             # password, and sudo is not needed
#
# Also retires what Battery 0.1.x installed (its own charge-limit helper),
# which nothing uses since Battery 0.2.0.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

# Already root (pkexec): run as is. Otherwise through sudo.
root() { if (( EUID == 0 )); then "$@"; else sudo "$@"; fi; }

helper=/usr/local/libexec/omarchy-power-gpu
policy=/usr/share/polkit-1/actions/com.mutex-solutions.power.gpu.policy
unit=/etc/systemd/system/omarchy-power-gpu.service
fan_helper=/usr/local/libexec/omarchy-power-fan
fan_policy=/usr/share/polkit-1/actions/com.mutex-solutions.power.fan.policy
fan_dropin=/etc/systemd/system/fancontrol.service.d/omarchy-power.conf
modes=/var/lib/omarchy-power/gpu-modes
old=(/usr/local/libexec/omarchy-battery-limit
     /usr/share/polkit-1/actions/com.mutex-solutions.battery.limit.policy)

retire=()
for f in "${old[@]}"; do [[ -e $f ]] && retire+=("$f"); done

if [[ ${1:-} == --remove ]]; then
  if [[ -x $helper && -r $modes ]]; then
    while read -r a _; do root "$helper" set "$a" balanced || true; done < "$modes"
  fi
  root systemctl disable omarchy-power-gpu.service >/dev/null 2>&1 || true
  # A OmaCentral fan preset is turned off first (full speed until a reboot gives
  # the fan back to the BIOS), and OmaCentral's /etc/fancontrol removed.
  if [[ -x $fan_helper && -r /var/lib/omarchy-power/fan ]]; then
    ch=$(sed -n 's/^channel=//p' /var/lib/omarchy-power/fan)
    [[ -n $ch ]] && root "$fan_helper" set "$ch" off || true
  fi
  if [[ -r /etc/fancontrol ]] && head -1 /etc/fancontrol | grep -q "omarchy-power-fan"; then root rm -f /etc/fancontrol; fi
  root rm -f -- "$helper" "$policy" "$unit" "$modes" "$fan_helper" "$fan_policy" "$fan_dropin" \
    /var/lib/omarchy-power/fan "${retire[@]}"
  root systemctl daemon-reload
  root rmdir /var/lib/omarchy-power 2>/dev/null || true
  echo "removed $helper, $policy and $unit"
  exit 0
fi

# root-owned and not writable by the user: pkexec runs it as root.
root install -Dm755 -o root -g root system/omarchy-power-gpu "$helper"
root install -Dm644 -o root -g root system/com.mutex-solutions.power.gpu.policy "$policy"
root install -Dm644 -o root -g root system/omarchy-power-gpu.service "$unit"
root install -Dm755 -o root -g root system/omarchy-power-fan "$fan_helper"
root install -Dm644 -o root -g root system/com.mutex-solutions.power.fan.policy "$fan_policy"
root install -Dm644 -o root -g root system/fancontrol-omarchy-power.conf "$fan_dropin"
root systemctl daemon-reload
root systemctl enable omarchy-power-gpu.service >/dev/null
echo "installed $helper, $policy and $unit (enabled)"
echo "installed $fan_helper, $fan_policy and $fan_dropin"
if (( ${#retire[@]} )); then
  root rm -f -- "${retire[@]}"
  echo "removed Battery 0.1.x's ${retire[*]}"
fi
