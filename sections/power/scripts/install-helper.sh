#!/usr/bin/env bash
# Install (or remove) the root half of Power's GPU modes: a helper in
# /usr/local/libexec, the polkit action that lets pkexec run it, and a boot
# service that puts the chosen modes back after a reboot. Deck is a
# user plugin and cannot install these; the GPU mode buttons stay hidden until
# they exist. Power profiles and the charge limit need neither.
#
#   bash scripts/install-helper.sh            # install / update
#   bash scripts/install-helper.sh --remove   # uninstall (puts every GPU back
#                                             # to the driver's defaults first)
#
# Also retires what Battery 0.1.x installed (its own charge-limit helper),
# which nothing uses since Battery 0.2.0.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

helper=/usr/local/libexec/omarchy-power-gpu
policy=/usr/share/polkit-1/actions/com.mutex-solutions.power.gpu.policy
unit=/etc/systemd/system/omarchy-power-gpu.service
modes=/var/lib/omarchy-power/gpu-modes
old=(/usr/local/libexec/omarchy-battery-limit
     /usr/share/polkit-1/actions/com.mutex-solutions.battery.limit.policy)

retire=()
for f in "${old[@]}"; do [[ -e $f ]] && retire+=("$f"); done

if [[ ${1:-} == --remove ]]; then
  if [[ -x $helper && -r $modes ]]; then
    while read -r a _; do sudo "$helper" set "$a" balanced || true; done < "$modes"
  fi
  sudo systemctl disable omarchy-power-gpu.service >/dev/null 2>&1 || true
  sudo rm -f -- "$helper" "$policy" "$unit" "$modes" "${retire[@]}"
  sudo systemctl daemon-reload
  sudo rmdir /var/lib/omarchy-power 2>/dev/null || true
  echo "removed $helper, $policy and $unit"
  exit 0
fi

# root-owned and not writable by the user: pkexec runs it as root.
sudo install -Dm755 -o root -g root system/omarchy-power-gpu "$helper"
sudo install -Dm644 -o root -g root system/com.mutex-solutions.power.gpu.policy "$policy"
sudo install -Dm644 -o root -g root system/omarchy-power-gpu.service "$unit"
sudo systemctl daemon-reload
sudo systemctl enable omarchy-power-gpu.service >/dev/null
echo "installed $helper, $policy and $unit (enabled)"
if (( ${#retire[@]} )); then
  sudo rm -f -- "${retire[@]}"
  echo "removed Battery 0.1.x's ${retire[*]}"
fi
